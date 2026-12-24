// Meshopt-compress normalised GLBs: node scripts/assets/meshopt_glb.mjs <in.glb> <out.glb>
import { NodeIO } from '@gltf-transform/core'
import { ALL_EXTENSIONS, EXTMeshoptCompression } from '@gltf-transform/extensions'
import { MeshoptEncoder, MeshoptDecoder } from 'meshoptimizer'
import { reorder, quantize, prune, dedup } from '@gltf-transform/functions'
await MeshoptEncoder.ready
await MeshoptDecoder.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.encoder': MeshoptEncoder, 'meshopt.decoder': MeshoptDecoder })
const [src, dst, flag] = process.argv.slice(2)
// --no-quantize keeps float attributes and the authored inverse bind matrices (skins we re-map by joint name).
const doc = await io.read(src)
const steps = [dedup(), prune(), reorder({ encoder: MeshoptEncoder })]
if (flag === '--attrs-only') {
  // Skins re-mapped in bind space keep float POSITION; UVs and weights quantize safely.
  steps.push(quantize({ pattern: /^(TEXCOORD|WEIGHTS)/, quantizeTexcoord: 14, quantizeWeight: 8 }))
} else if (flag !== '--no-quantize') steps.push(quantize({ quantizePosition: 14, quantizeNormal: 10, quantizeTexcoord: 12 }))
await doc.transform(...steps)
doc.createExtension(EXTMeshoptCompression).setRequired(true).setEncoderOptions({ method: EXTMeshoptCompression.EncoderMethod.FILTER })
await io.write(dst, doc)
console.log('wrote', dst)
