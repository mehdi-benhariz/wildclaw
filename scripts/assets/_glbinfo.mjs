import { NodeIO } from '@gltf-transform/core'
import { ALL_EXTENSIONS } from '@gltf-transform/extensions'
import { MeshoptDecoder } from 'meshoptimizer'
await MeshoptDecoder.ready
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.decoder': MeshoptDecoder })
for (const f of process.argv.slice(2)) {
  const doc = await io.read(f)
  const r = doc.getRoot()
  const meshes = r.listMeshes().map(m => m.listPrimitives().map(p => ({ attrs: p.listSemantics().join(','), n: p.getAttribute('POSITION').getCount(), mat: p.getMaterial()?.getName() })))
  const mats = r.listMaterials().map(m => ({ name: m.getName(), base: !!m.getBaseColorTexture(), nrm: !!m.getNormalTexture(), color: m.getBaseColorFactor().map(v => +v.toFixed(2)), rough: m.getRoughnessFactor(), metal: m.getMetallicFactor(), alpha: m.getAlphaMode() }))
  let min = [1e9, 1e9, 1e9], max = [-1e9, -1e9, -1e9]
  for (const m of r.listMeshes()) for (const p of m.listPrimitives()) { const a = p.getAttribute('POSITION'); const mn = a.getMin([]), mx = a.getMax([]); for (let i = 0; i < 3; i++) { min[i] = Math.min(min[i], mn[i]); max[i] = Math.max(max[i], mx[i]) } }
  const nodes = r.listNodes().map(n => ({ name: n.getName(), s: n.getScale().map(v => +v.toFixed(3)), t: n.getTranslation().map(v => +v.toFixed(2)) }))
  console.log(f.split('/').pop(), JSON.stringify({ meshes, mats, textures: r.listTextures().length, min: min.map(v => +v.toFixed(2)), max: max.map(v => +v.toFixed(2)), nodes: nodes.slice(0, 3) }))
}
