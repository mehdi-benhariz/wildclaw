"""Blender (bpy) build step for generated monster/hunter meshes.
Usage: bpyenv/bin/python build_meshes.py <in.glb> <out.glb> <target_len> <axis:len|height> <tri_ratio> <basecolor_px> <aux_px>
Normalises the mesh into the game frame used by src/game/monsters/skeletons.ts:
  centred on the bbox in X/Z, feet (min Y) at 0, scaled so the chosen extent equals target_len,
  glTF +Z forward / +Y up. Decimates, resizes textures and exports GLB with WebP images."""
import bpy, sys, mathutils
a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
src, dst, target, axis, ratio, base_px, aux_px = a[0], a[1], float(a[2]), a[3], float(a[4]), int(a[5]), int(a[6])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
# Unparent (keep transform) and apply all transforms so vertex coords are world coords.
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
mn = mathutils.Vector((1e9,) * 3); mx = mathutils.Vector((-1e9,) * 3)
for v in obj.data.vertices:
    mn = mathutils.Vector(map(min, mn, v.co)); mx = mathutils.Vector(map(max, mx, v.co))
size = mx - mn
ext = max(size.x, size.y) if axis == 'len' else size.z
s = target / ext
c = (mn + mx) / 2
for v in obj.data.vertices:
    v.co = mathutils.Vector(((v.co.x - c.x) * s, (v.co.y - c.y) * s, (v.co.z - mn.z) * s))
obj.data.update()
tris0 = sum(len(p.vertices) - 2 for p in obj.data.polygons)
if ratio < 0.999:
    m = obj.modifiers.new('dec', 'DECIMATE')
    m.ratio = ratio
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='dec')
tris1 = sum(len(p.vertices) - 2 for p in obj.data.polygons)
# Resize textures: base colour keeps more resolution than normal / metal-roughness maps.
mat = obj.data.materials[0]
base_img = None
for node in mat.node_tree.nodes:
    if node.type == 'BSDF_PRINCIPLED':
        l = node.inputs['Base Color'].links
        if l and l[0].from_node.type == 'TEX_IMAGE':
            base_img = l[0].from_node.image
for img in bpy.data.images:
    if img.size[0] == 0:
        continue
    px = base_px if img == base_img else aux_px
    if img.size[0] > px:
        img.scale(px, px)
    print('IMG', img.name, img.size[0], 'base' if img == base_img else 'aux')
print('SCALE', round(s, 4), 'SIZE', tuple(round(x * s, 3) for x in size), 'TRIS', tris0, '->', tris1)
bpy.ops.export_scene.gltf(filepath=dst, export_format='GLB', use_selection=False, export_image_format='WEBP',
                          export_image_quality=82, export_yup=True, export_apply=True, export_animations=False,
                          export_materials='EXPORT', export_texcoords=True, export_normals=True)
print('WROTE', dst)
