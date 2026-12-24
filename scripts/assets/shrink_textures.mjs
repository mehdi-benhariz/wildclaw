// Resize + re-encode the embedded textures of a built (meshopt) GLB, in place or to a new file.
// Usage: node scripts/assets/shrink_textures.mjs <in.glb> <out.glb> [maxSize=1024] [quality=80] [baseMax=maxSize]
// `baseMax` lets the base-colour map keep more resolution than normal/ORM maps.
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { NodeIO } from '@gltf-transform/core'
import { ALL_EXTENSIONS, EXTMeshoptCompression } from '@gltf-transform/extensions'
import { MeshoptDecoder, MeshoptEncoder } from 'meshoptimizer'

await MeshoptEncoder.ready
await MeshoptDecoder.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder })
const [src, dst, maxArg, qArg, baseArg] = process.argv.slice(2)
const max = Number(maxArg ?? 1024)
const quality = Number(qArg ?? 80)
const baseMax = Number(baseArg ?? max)
const doc = await io.read(src)
const root = doc.getRoot()
const baseTextures = new Set(root.listMaterials().map(m => m.getBaseColorTexture()).filter(Boolean))
const dir = mkdtempSync(join(tmpdir(), 'shrink-'))
const py = `
import sys
from PIL import Image
im = Image.open(sys.argv[1]); m = int(sys.argv[3])
if max(im.size) > m: im = im.resize((m, m * im.size[1] // im.size[0]), Image.LANCZOS)
im.save(sys.argv[2], 'WEBP', quality=int(sys.argv[4]), method=6)
`
let before = 0
let after = 0
root.listTextures().forEach((tex, i) => {
  const img = tex.getImage()
  if (!img) return
  before += img.byteLength
  const inP = join(dir, `in${i}`)
  const outP = join(dir, `out${i}.webp`)
  writeFileSync(inP, img)
  const limit = baseTextures.has(tex) ? baseMax : max
  execFileSync('python3', ['-c', py, inP, outP, String(limit), String(quality)])
  const out = readFileSync(outP)
  after += out.byteLength
  tex.setImage(new Uint8Array(out)).setMimeType('image/webp')
})
doc.createExtension(EXTMeshoptCompression).setRequired(true).setEncoderOptions({ method: EXTMeshoptCompression.EncoderMethod.FILTER })
await io.write(dst, doc)
console.log(`${dst}: textures ${(before / 1024) | 0} KB -> ${(after / 1024) | 0} KB`)
