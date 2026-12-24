"""Bind a generated hunter mesh to the UAL mannequin skeleton by weight transfer.

Usage: bpyenv/bin/python bind_hunter.py <UAL.glb> <meshy_hunter.glb> <out.glb>

1. Import the UAL rig (armature + mannequin) at rest, import the generated mesh.
2. Match facing, height and hip position of the generated mesh to the mannequin.
3. Pose the mannequin's upper arms so its arms lie along the generated mesh's arms (A-pose vs rest).
4. Transfer vertex-group weights from the posed mannequin (nearest face, interpolated).
5. Un-pose the generated mesh with the inverse arm rotation so it sits in the rig's rest pose.
6. Export ONLY the skinned mesh + armature (no animation); the game swaps the geometry onto the
   original mannequin by joint name, so the shipped skeleton and clips are untouched.
"""
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
ual, gen, out = argv[0], argv[1], argv[2]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ual)
arm = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
if arm.animation_data:
    arm.animation_data.action = None
for pb in arm.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
mann_meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
mann = max(mann_meshes, key=lambda o: len(o.data.vertices))
print('ARM', arm.name, 'MANN', [m.name for m in mann_meshes], 'chosen', mann.name, len(mann.data.vertices))
bpy.context.view_layer.update()

before = set(bpy.context.scene.objects)
bpy.ops.import_scene.gltf(filepath=gen)
new_objs = [o for o in bpy.context.scene.objects if o not in before]
hero = next(o for o in new_objs if o.type == 'MESH')
for o in new_objs:
    if o is not hero and o.type != 'MESH':
        pass
# Bake the generated object's transform into its vertices, detach from any import empties.
mw = hero.matrix_world.copy()
hero.parent = None
hero.matrix_world = Matrix.Identity(4)
hero.data.transform(mw)
for o in new_objs:
    if o is not hero:
        bpy.data.objects.remove(o, do_unlink=True)


def eval_world_verts(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return pts


def band(pts, lo, hi, zmin, H):
    sel = [p for p in pts if zmin + lo * H <= p.z <= zmin + hi * H]
    return sel


def centroid(pts):
    c = Vector((0, 0, 0))
    for p in pts:
        c += p
    return c / max(1, len(pts))


mp = eval_world_verts(mann)
mz0 = min(p.z for p in mp)
mH = max(p.z for p in mp) - mz0
hp = [hero.matrix_world @ v.co for v in hero.data.vertices]
hz0 = min(p.z for p in hp)
hH = max(p.z for p in hp) - hz0
print('HEIGHTS mann %.3f hero %.3f' % (mH, hH))

# Facing: toes stick out in front of the shins.
def facing(pts, z0, H):
    feet = centroid(band(pts, 0.0, 0.04, z0, H))
    shin = centroid(band(pts, 0.14, 0.24, z0, H))
    return feet.y - shin.y

fm, fh = facing(mp, mz0, mH), facing(hp, hz0, hH)
print('FACING mann %.3f hero %.3f' % (fm, fh))
S = mH / hH * 1.0
T = Matrix.Scale(S, 4)
if (fm > 0) != (fh > 0):
    T = Matrix.Rotation(3.14159265, 4, 'Z') @ T
hero.data.transform(T)
hp = [v.co.copy() for v in hero.data.vertices]
hz0 = min(p.z for p in hp)
hH = max(p.z for p in hp) - hz0
hipM = centroid(band(mp, 0.45, 0.58, mz0, mH))
hipH = centroid(band(hp, 0.45, 0.58, hz0, hH))
off = Vector((hipM.x - hipH.x, hipM.y - hipH.y, mz0 - hz0))
hero.data.transform(Matrix.Translation(off))
hp = [v.co.copy() for v in hero.data.vertices]
print('ALIGNED scale %.4f offset %s' % (S, tuple(round(x, 3) for x in off)))

# ─── arm matching ─────────────────────────────────────────────────────────
aw = arm.matrix_world
awi = aw.inverted()


def bone_head_world(name):
    return aw @ arm.pose.bones[name].head


def hand_centroid(pts, side):
    xs = [side * p.x for p in pts]
    mx = max(xs)
    sel = [p for p in pts if side * p.x > mx * 0.86]
    return centroid(sel)


rots = {}
for side, suf in ((1, 'l'), (-1, 'r')):
    ua = 'upperarm_' + suf
    if ua not in arm.pose.bones:
        continue
    sh = bone_head_world(ua)
    # Which world side is this bone on?
    s = 1 if sh.x > 0 else -1
    hm = hand_centroid(mp, s)
    hh = hand_centroid(hp, s)
    dm = (hm - sh).normalized()
    dh = (hh - sh).normalized()
    q = dm.rotation_difference(dh)
    rots[ua] = (q, sh)
    print('ARM', ua, 'side', s, 'mann', tuple(round(x, 3) for x in dm), 'hero', tuple(round(x, 3) for x in dh), 'angle %.1f deg' % (q.angle * 57.2958))


def pose_arms(inverse=False):
    for name, (q, sh) in rots.items():
        pb = arm.pose.bones[name]
        qq = q.inverted() if inverse else q
        h = awi @ sh
        # armature-space rotation about the shoulder (armature assumed unscaled-rotation-wise via awi)
        R = (awi.to_3x3() @ qq.to_matrix() @ aw.to_3x3()).to_4x4()
        pb.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ pb.matrix
        bpy.context.view_layer.update()


pose_arms(False)
bpy.context.view_layer.update()

# ─── weight transfer ──────────────────────────────────────────────────────
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = hero
hero.select_set(True)
for vg in mann.vertex_groups:
    hero.vertex_groups.new(name=vg.name)
mod = hero.modifiers.new('xfer', 'DATA_TRANSFER')
mod.object = mann
mod.use_object_transform = True
mod.use_vert_data = True
mod.data_types_verts = {'VGROUP_WEIGHTS'}
mod.vert_mapping = 'POLYINTERP_NEAREST'
mod.layers_vgroup_select_src = 'ALL'
mod.layers_vgroup_select_dst = 'NAME'
bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
bpy.ops.object.vertex_group_clean(group_select_mode='ALL', limit=0.01)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)

# ─── un-pose to rest ──────────────────────────────────────────────────────
for pb in arm.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()
pose_arms(True)
am = hero.modifiers.new('unpose', 'ARMATURE')
am.object = arm
bpy.ops.object.modifier_apply(modifier=am.name)
for pb in arm.pose.bones:
    pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()

# ─── re-parent like the mannequin, export ───────────────────────────────
world = hero.matrix_world.copy()
hero.parent = arm
hero.matrix_world = mann.matrix_world.copy()
hero.data.transform(hero.matrix_world.inverted() @ world)
am = hero.modifiers.new('Armature', 'ARMATURE')
am.object = arm
hero.name = 'HunterSkin'
for m in mann_meshes:
    bpy.data.objects.remove(m, do_unlink=True)
for o in list(bpy.context.scene.objects):
    if o not in (arm, hero) and o.type in ('MESH', 'EMPTY') and o.parent is None and not o.children:
        bpy.data.objects.remove(o, do_unlink=True)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
print('VGROUPS', len(hero.vertex_groups), 'VERTS', len(hero.data.vertices))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_skins=True,
                          export_image_format='WEBP', export_image_quality=82, export_yup=True)
print('DONE', out)
