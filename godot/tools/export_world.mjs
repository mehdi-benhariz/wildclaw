// Runs the web game's own Environment builder in Node and dumps the result for Godot.
// Usage (from the repo root): node godot/tools/export_world.mjs
import { createServer } from 'vite'
import { NodeIO } from '@gltf-transform/core'
import { ALL_EXTENSIONS } from '@gltf-transform/extensions'
import { dequantize, weld, simplify, prune } from '@gltf-transform/functions'
import { MeshoptDecoder, MeshoptSimplifier } from 'meshoptimizer'
import { cpSync, mkdirSync, writeFileSync, existsSync } from 'node:fs'
import path from 'node:path'

const ROOT = path.resolve(import.meta.dirname, '../..')
const OUT = path.join(ROOT, 'godot')
const SRC = path.join(ROOT, 'public/assets')
await MeshoptDecoder.ready
await MeshoptSimplifier.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder })

// The builder only touches the DOM for a mist sprite we do not export.
const ctx = new Proxy({}, { get: (_, k) => (k === 'createRadialGradient' ? () => ({ addColorStop() {} }) : () => {}), set: () => true })
globalThis.document = { createElement: () => ({ getContext: () => ctx, width: 0, height: 0 }) }
globalThis.innerHeight = 720
globalThis.innerWidth = 1280

const server = await createServer({ root: ROOT, configFile: false, server: { middlewareMode: true, watch: null }, appType: 'custom', logLevel: 'error', optimizeDeps: { noDiscovery: true } })
const load = p => server.ssrLoadModule(p)
const THREE = await load('/node_modules/three/build/three.module.js').catch(() => import('three'))
const three = await import('three')
const T = THREE.Mesh ? THREE : three
const { Environment } = await load('/src/game/environment.ts')
const { setEnvSource, bakedGeometry } = await load('/src/game/envAssets.ts')
const terrain = await load('/src/game/terrain.ts')

// ── models as three scenes ────────────────────────────────────────────────
async function threeScene(file, ratio = 1) {
  const doc = await io.read(path.join(SRC, 'models', file))
  await doc.transform(dequantize())
  if (ratio < 1) await doc.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio, error: 0.05 }))
  const scene = new three.Group()
  for (const node of doc.getRoot().listNodes()) {
    const mesh = node.getMesh()
    if (!mesh) continue
    for (const prim of mesh.listPrimitives()) {
      const g = new three.BufferGeometry()
      for (const [from, to] of [['POSITION', 'position'], ['NORMAL', 'normal'], ['TEXCOORD_0', 'uv']]) {
        const a = prim.getAttribute(from)
        if (a) g.setAttribute(to, new three.BufferAttribute(Float32Array.from(a.getArray()), a.getElementSize()))
      }
      if (prim.getIndices()) g.setIndex(Array.from(prim.getIndices().getArray()))
      const m = new three.Mesh(g)
      m.applyMatrix4(new three.Matrix4().fromArray(node.getWorldMatrix()))
      scene.add(m)
    }
  }
  return { scene }
}
const gltfs = new Map()
for (const n of ['rockmoss_0', 'rockmoss_1', 'rockmoss_2', 'rockmoss_3', 'rockmoss_4', 'rockmoss_5', 'rockface1_0', 'rockface2_0', 'stump_0', 'log_0']) gltfs.set(`model.${n}`, await threeScene(`${n}.glb`))
const BEASTS = { mossback: 0.2, ashwing: 0.2, tidehorn: 0.2, boss: 0.7 }
for (const [k, detail] of Object.entries(BEASTS)) gltfs.set(`model.${k}`, await threeScene(`monsters/${k === 'boss' ? 'mossback' : k}.glb`, detail))
const lowRocks = []
for (let i = 0; i < 6; i += 1) gltfs.set(`low.${i}`, await threeScene(`rockmoss_${i}.glb`, 0.09))
const textures = new Map()
setEnvSource({
  texture: k => { if (!textures.has(k)) { const t = new three.Texture(); t.name = k; textures.set(k, t) } return textures.get(k) },
  gltf: k => gltfs.get(k),
})
for (let i = 0; i < 6; i += 1) lowRocks.push(bakedGeometry(`low.${i}`))

// ── binary writer ─────────────────────────────────────────────────────────
const chunks = []
let bytes = 0
const put = arr => {
  const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength)
  const at = { offset: bytes, count: arr.length }
  chunks.push(b); bytes += b.length
  return at
}
const FLIP = /^tex\.(rock_moss|rock_face\d|stump|log)_/ // glTF-convention UVs, everything else is flipped by three
const flat = a => { const o = new Float32Array(a.count * a.itemSize); for (let i = 0; i < a.count; i += 1) for (let c = 0; c < a.itemSize; c += 1) o[i * a.itemSize + c] = a.getComponent(i, c); return o }
function geometry(g, flipV) {
  const out = { vertices: g.getAttribute('position').count, attrs: {} }
  for (const [name, a] of Object.entries(g.attributes)) {
    const arr = flat(a)
    if (name === 'uv' && flipV) for (let i = 1; i < arr.length; i += 2) arr[i] = 1 - arr[i]
    out.attrs[name] = { ...put(arr), size: a.itemSize }
  }
  const idx = g.index ? Uint32Array.from(g.index.array) : Uint32Array.from({ length: out.vertices }, (_, i) => i)
  // Godot front faces are clockwise.
  for (let i = 0; i < idx.length; i += 3) [idx[i + 1], idx[i + 2]] = [idx[i + 2], idx[i + 1]]
  out.index = put(idx)
  return out
}
function material(m) {
  const fake = { uniforms: {}, vertexShader: '', fragmentShader: '' }
  try { m.onBeforeCompile(fake, null) } catch { /* not patched */ }
  const val = v => (v?.isColor ? [v.r, v.g, v.b] : v?.isTexture ? v.name : v?.isVector4 ? v.toArray() : typeof v === 'number' ? v : undefined)
  const uniforms = {}
  for (const [k, u] of Object.entries({ ...(m.uniforms ?? {}), ...fake.uniforms })) if (val(u.value) !== undefined) uniforms[k] = val(u.value)
  return {
    type: m.type, key: m.customProgramCacheKey?.length === 0 ? String(m.customProgramCacheKey()).slice(0, 40) : '',
    color: val(m.color), map: m.map?.name, normalMap: m.normalMap?.name, roughness: m.roughness, metalness: m.metalness, normalScale: m.normalScale?.x,
    emissive: val(m.emissive), emissiveIntensity: m.emissiveIntensity, vertexColors: m.vertexColors, doubleSided: m.side === 2, flat: !!m.flatShading, additive: m.blending === 2, opacity: m.opacity, uniforms,
  }
}

// ── world ─────────────────────────────────────────────────────────────────
const scene = new three.Scene()
const env = new Environment(scene, 'medium')
scene.updateMatrixWorld(true)
const birds = new Set(env.birds.map(b => b.g))
const objects = []
const props = new Map()
const plain = m => ['MeshStandardMaterial', 'MeshBasicMaterial'].includes(m.type) && !m.map && !m.vertexColors && !/card|tri|splat/.test(m.customProgramCacheKey())
let small = 0
scene.traverse(o => {
  for (let p = o; p; p = p.parent) if (birds.has(p)) return
  if (!o.isMesh) return
  const mat = o.material
  if (mat.type === 'ShaderMaterial' && o === env.sky) return
  if (o.isInstancedMesh) {
    const flipV = !!mat.map && !FLIP.test(mat.map.name)
    const M = new three.Matrix4(); const p = new three.Vector3(); const q = new three.Quaternion(); const s = new three.Vector3()
    const isRock = mat.map?.name === 'tex.rock_moss_d'
    let groups = [{ geo: o.geometry, ids: [], tag: '' }]
    if (isRock) {
      const vi = objects.filter(x => x.tag === 'rock').length
      groups = [{ geo: o.geometry, ids: [], tag: 'rock' }, { geo: lowRocks[vi], ids: [], tag: 'pebble' }]
      o.geometry.computeBoundingBox()
      const b = o.geometry.boundingBox; const half = (b.max.x - b.min.x + b.max.z - b.min.z) / 4
      for (let i = 0; i < o.count; i += 1) { o.getMatrixAt(i, M); M.decompose(p, q, s); const big = half * s.x > 1.06; if (!big) small += 1; groups[big ? 0 : 1].ids.push(i) }
    } else for (let i = 0; i < o.count; i += 1) groups[0].ids.push(i)
    for (const g of groups) {
      const mats = new Float32Array(g.ids.length * 12); const cols = o.instanceColor ? new Float32Array(g.ids.length * 3) : null
      g.ids.forEach((id, k) => {
        o.getMatrixAt(id, M); const e = M.elements
        mats.set([e[0], e[4], e[8], e[12], e[1], e[5], e[9], e[13], e[2], e[6], e[10], e[14]], k * 12)
        if (cols) cols.set(o.instanceColor.array.slice(id * 3, id * 3 + 3), k * 3)
      })
      objects.push({ kind: 'instanced', tag: g.tag, cast: o.castShadow, material: material(mat), geometry: geometry(g.geo, flipV), count: g.ids.length, matrices: put(mats), colors: cols ? put(cols) : null })
    }
    return
  }
  if (plain(mat)) {
    let g = o.geometry.clone().applyMatrix4(o.matrixWorld)
    for (const n of Object.keys(g.attributes)) if (n !== 'position' && n !== 'normal') g.deleteAttribute(n)
    if (g.index) g = g.toNonIndexed()
    if (mat.flatShading || !g.getAttribute('normal')) g.computeVertexNormals()
    const key = JSON.stringify([mat.color.getHex(), mat.emissive?.getHex(), mat.type, mat.side])
    if (!props.has(key)) props.set(key, { mat, geos: [], cast: false })
    const e = props.get(key); e.geos.push(g); e.cast ||= o.castShadow
    return
  }
  const g = o.geometry.clone().applyMatrix4(o.matrixWorld)
  objects.push({ kind: 'mesh', tag: o.name, cast: o.castShadow, material: material(mat), geometry: geometry(g, false) })
})
const { mergeGeometries } = await import('three/examples/jsm/utils/BufferGeometryUtils.js')
for (const { mat, geos, cast } of props.values()) objects.push({ kind: 'mesh', tag: 'prop', cast, material: material(mat), geometry: geometry(mergeGeometries(geos), false) })

const beasts = {}
for (const k of Object.keys(BEASTS)) {
  const g = bakedGeometry(`model.${k}`)
  g.computeBoundingBox()
  beasts[k] = { geometry: geometry(g, true), height: g.boundingBox.max.y - g.boundingBox.min.y, minY: g.boundingBox.min.y }
}

// Gameplay height field: 0.5 m grid sampled bilinearly at run time.
const HALF = 110; const STEP = 0.5; const N = (HALF * 2) / STEP + 1
const grid = new Float32Array(N * N)
for (let j = 0; j < N; j += 1) for (let i = 0; i < N; i += 1) grid[j * N + i] = terrain.heightAt(-HALF + i * STEP, -HALF + j * STEP)
let worst = 0
for (let k = 0; k < 20000; k += 1) {
  const x = (Math.random() - 0.5) * 168; const z = (Math.random() - 0.5) * 168
  const fx = (x + HALF) / STEP; const fz = (z + HALF) / STEP; const i = Math.floor(fx); const j = Math.floor(fz); const u = fx - i; const v = fz - j
  const h = (grid[j * N + i] * (1 - u) + grid[j * N + i + 1] * u) * (1 - v) + (grid[(j + 1) * N + i] * (1 - u) + grid[(j + 1) * N + i + 1] * u) * v
  worst = Math.max(worst, Math.abs(h - terrain.heightAt(x, z)))
}
const world = { objects, beasts, height: { ...put(grid), half: HALF, step: STEP, n: N }, obstacles: terrain.OBSTACLES, campfire: env.campfire.toArray(), sun: env.sun.color.toArray() }
mkdirSync(path.join(OUT, 'tools/out'), { recursive: true })
writeFileSync(path.join(OUT, 'tools/out/world.bin'), Buffer.concat(chunks))
writeFileSync(path.join(OUT, 'tools/out/world.json'), JSON.stringify(world))

// ── files copied or converted for Godot's own importer ──────────────────────
for (const name of ['hunter', 'hunter_skin']) {
  const doc = await io.read(path.join(SRC, `models/${name}.glb`))
  await doc.transform(dequantize())
  for (const m of doc.getRoot().listMaterials()) {
    for (const [slot, t] of [['d', m.getBaseColorTexture()], ['n', m.getNormalTexture()], ['mr', m.getMetallicRoughnessTexture()]]) if (t) writeFileSync(path.join(OUT, `assets/tex/${name}_${slot}.webp`), t.getImage())
    m.setBaseColorTexture(null).setNormalTexture(null).setMetallicRoughnessTexture(null)
  }
  await doc.transform(prune({ keepLeaves: true, keepAttributes: true }))
  for (const e of doc.getRoot().listExtensionsUsed()) if (/meshopt|webp|quantization/.test(e.extensionName)) e.dispose()
  await io.write(path.join(OUT, `assets/models/${name}.glb`), doc)
}
const used = new Set(['tex.hide_moss', 'tex.hide_ash', 'tex.hide_tide'])
const collect = v => { if (typeof v === 'string' && /^(tex|foliage)\./.test(v)) used.add(v); else if (v && typeof v === 'object') Object.values(v).forEach(collect) }
objects.forEach(o => collect(o.material))
for (const k of used) {
  const [dir, name] = [k.startsWith('tex') ? 'tex' : 'foliage', k.split('.').pop()]
  cpSync(path.join(SRC, dir, `${name}.webp`), path.join(OUT, `assets/tex/${name}.webp`))
}
for (const t of ['dirt', 'flame', 'slash', 'smoke', 'splash']) cpSync(path.join(SRC, `fx/${t}.webp`), path.join(OUT, `assets/tex/fx_${t}.webp`))
for (const s of ['swing', 'swingHeavy', 'hit', 'trueSlash', 'hurt', 'dodge', 'charge', 'grapple', 'whoosh', 'break', 'banner', 'victory', 'fail', 'step', 'amb_wind', 'bite', 'blast', 'crumble', 'evade', 'gather', 'heartbeat', 'hitVital', 'hitWeak', 'metal1', 'potion', 'roar', 'slam', 'splash', 'stomp', 'ui', 'uiConfirm', 'volley', 'zip']) for (const x of ['mp3', 'wav']) if (existsSync(`${SRC}/audio/sfx/${s}.${x}`)) cpSync(`${SRC}/audio/sfx/${s}.${x}`, `${OUT}/assets/audio/sfx/${s}.${x}`)
for (const m of ['battle', 'enraged']) if (existsSync(`${SRC}/audio/music/${m}.mp3`)) cpSync(`${SRC}/audio/music/${m}.mp3`, `${OUT}/assets/audio/music/${m}.mp3`)
cpSync(path.join(SRC, '../fonts'), path.join(OUT, 'assets/fonts'), { recursive: true })

console.log('height grid max error (m):', worst.toFixed(3), ' small rocks:', small, ' bytes:', bytes)
for (const o of objects) console.log(o.kind, o.tag, o.material.type, o.material.key.slice(0, 14).replace(/\n/g, ' '), o.material.map ?? '', 'tris', o.geometry.index.count / 3, o.count ? `x${o.count}` : '', Object.keys(o.geometry.attrs).join())
await server.close()
process.exit(0)
