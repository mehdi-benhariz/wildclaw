// Build web GLBs: prune the animation library to the clips the hunter uses, resample and
// meshopt-compress everything. Usage: node scripts/assets/build_models.mjs
import { NodeIO } from '@gltf-transform/core'
import { EXTMeshoptCompression, ALL_EXTENSIONS } from '@gltf-transform/extensions'
import { dedup, prune, quantize, reorder, resample } from '@gltf-transform/functions'
import { MeshoptDecoder, MeshoptEncoder } from 'meshoptimizer'
import fs from 'node:fs'
import path from 'node:path'

const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), '../..')
const OUT = path.join(ROOT, 'public/assets/models')
fs.mkdirSync(OUT, { recursive: true })
await MeshoptEncoder.ready
await MeshoptDecoder.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder })

const KEEP = new Set([
  'Idle_Loop', 'Walk_Loop', 'Jog_Fwd_Loop', 'Sprint_Loop', 'Roll', 'Hit_Chest', 'Hit_Head', 'Death01', 'Jump_Start', 'Jump_Loop',
  'Jump_Land', 'Crouch_Idle_Loop', 'Driving_Loop', 'Sword_Idle', 'Interact', 'Spell_Simple_Shoot', 'Push_Loop', 'Crouch_Fwd_Loop',
])

async function build(src, dst, { clips } = {}) {
  const doc = await io.read(src)
  const root = doc.getRoot()
  if (clips) for (const a of root.listAnimations()) if (!clips.has(a.getName())) a.dispose()
  // Mannequin clips key translation + scale on every bone, but outside root/pelvis those tracks
  // only restate the rest pose. Drop any track that never leaves the rest value (rotation stays).
  let dropped = 0
  for (const a of root.listAnimations()) {
    for (const ch of a.listChannels()) {
      const node = ch.getTargetNode()
      const p = ch.getTargetPath()
      if (!node || (p !== 'translation' && p !== 'scale')) continue
      if (p === 'translation' && /^(root|pelvis)$/i.test(node.getName())) continue
      const rest = p === 'scale' ? node.getScale() : node.getTranslation()
      const out = ch.getSampler()?.getOutput()?.getArray()
      if (!out) continue
      const tol = p === 'scale' ? 1e-3 : Math.max(1e-4, Math.hypot(...rest) * 0.004)
      let still = true
      for (let i = 0; i < out.length && still; i += 3) {
        if (Math.abs(out[i] - rest[0]) > tol || Math.abs(out[i + 1] - rest[1]) > tol || Math.abs(out[i + 2] - rest[2]) > tol) still = false
      }
      if (still) {
        const sampler = ch.getSampler()
        const accs = [sampler?.getInput(), sampler?.getOutput()]
        sampler?.dispose()
        ch.dispose()
        // Only the Root still lists an orphaned accessor; drop it so the JSON chunk shrinks too.
        for (const acc of accs) if (acc && acc.listParents().filter(p => p.propertyType !== 'Root').length === 0) acc.dispose()
        dropped += 1
      }
    }
  }
  if (dropped) console.log(`dropped ${dropped} rest-pose translation/scale tracks`)
  // Drop authored textures: the game supplies its own materials.
  for (const t of root.listTextures()) t.dispose()
  await doc.transform(dedup(), prune(), resample({ tolerance: 5e-4 }), prune(), reorder({ encoder: MeshoptEncoder }), quantize())
  // Rotation tracks as normalized int16 (core glTF allows it); meshopt's quaternion filter packs them tightly.
  const quantized = new Set()
  for (const a of root.listAnimations()) {
    for (const ch of a.listChannels()) {
      if (ch.getTargetPath() !== 'rotation') continue
      const acc = ch.getSampler()?.getOutput()
      if (!acc || quantized.has(acc) || !(acc.getArray() instanceof Float32Array)) continue
      const src = acc.getArray()
      const q = new Int16Array(src.length)
      for (let i = 0; i < src.length; i += 1) q[i] = Math.round(Math.max(-1, Math.min(1, src[i])) * 32767)
      acc.setArray(q).setNormalized(true)
      quantized.add(acc)
    }
  }
  await doc.transform(prune())
  doc.createExtension(EXTMeshoptCompression).setRequired(true).setEncoderOptions({ method: EXTMeshoptCompression.EncoderMethod.FILTER })
  await io.write(dst, doc)
  // Repack: the meshopt writer can leave superseded animation accessors in the JSON chunk.
  // A read-back + prune + re-write drops them (hunter.glb: 1.29 MB -> ~0.47 MB).
  const packed = await io.read(dst)
  await packed.transform(prune())
  packed.createExtension(EXTMeshoptCompression).setRequired(true).setEncoderOptions({ method: EXTMeshoptCompression.EncoderMethod.FILTER })
  await io.write(dst, packed)
  const kb = (fs.statSync(dst).size / 1024).toFixed(1)
  console.log(`${kb.padStart(8)} KB  ${path.relative(ROOT, dst)}  clips=${root.listAnimations().map(a => a.getName()).join(',')}`)
}

await build(path.join(ROOT, 'assets/catalog/ual/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb'), path.join(OUT, 'hunter.glb'), { clips: KEEP })
if (!process.env.ONLY_HUNTER) {
  for (const f of fs.readdirSync(path.join(ROOT, 'assets/src_models'))) {
    if (f.endsWith('.glb')) await build(path.join(ROOT, 'assets/src_models', f), path.join(OUT, f))
  }
}
