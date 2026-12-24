extends SceneTree
## Turns tools/out/world.{json,bin} (dumped from the web game) into baked/*.scn.
## Run: Godot --path godot -s res://bake/bake.gd

const CELL := 45.0
const SUN := Vector3(-0.72, 0.5, -0.36)
const CLIPS := ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Sword_Idle", "Crouch_Idle_Loop", "Roll", "Hit_Chest", "Hit_Head", "Death01", "Jump_Loop"]
var bin: FileAccess
var fog := Color("#cfcfb9").srgb_to_linear()
var cache := {}
var tris := 0

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://baked")
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/out/world.json"))
	bin = FileAccess.open("res://tools/out/world.bin", FileAccess.READ)
	_arena(world)
	_hunter()
	for k in world.beasts: _beast(k, world.beasts[k])
	print("BAKE OK, draw instances' triangles at LOD0: ", tris)
	quit()

func _f(a: Dictionary) -> PackedFloat32Array:
	bin.seek(int(a.offset))
	return bin.get_buffer(int(a.count) * 4).to_float32_array()

func _i(a: Dictionary) -> PackedInt32Array:
	bin.seek(int(a.offset))
	return bin.get_buffer(int(a.count) * 4).to_int32_array()

func _v3(f: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array(); o.resize(f.size() / 3)
	for k in o.size(): o[k] = Vector3(f[k * 3], f[k * 3 + 1], f[k * 3 + 2])
	return o

func _arrays(g: Dictionary, tint_scale := 1.0) -> Array:
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v3(_f(g.attrs.position))
	a[Mesh.ARRAY_NORMAL] = _v3(_f(g.attrs.normal))
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	if g.attrs.has("uv"):
		var f := _f(g.attrs.uv); var uv := PackedVector2Array(); uv.resize(n)
		for k in n: uv[k] = Vector2(f[k * 2], f[k * 2 + 1])
		a[Mesh.ARRAY_TEX_UV] = uv
	if g.attrs.has("color"):
		var f := _f(g.attrs.color); var c := PackedColorArray(); c.resize(n)
		for k in n: c[k] = Color(f[k * 3] * tint_scale, f[k * 3 + 1] * tint_scale, f[k * 3 + 2] * tint_scale)
		a[Mesh.ARRAY_COLOR] = c
	for extra in ["aH", "aDepth"]:
		if g.attrs.has(extra):
			var f := _f(g.attrs[extra]); var uv2 := PackedVector2Array(); uv2.resize(n)
			for k in n: uv2[k] = Vector2(f[k], 0)
			a[Mesh.ARRAY_TEX_UV2] = uv2
	if g.attrs.has("aSplat"):
		var f := _f(g.attrs.aSplat); var b := PackedByteArray(); b.resize(n * 4)
		for k in n * 4: b[k] = int(clampf(f[k], 0, 1) * 255.0)
		a[Mesh.ARRAY_CUSTOM0] = b
	a[Mesh.ARRAY_INDEX] = _i(g.index)
	return a

func _mesh(a: Array, lods: bool) -> ArrayMesh:
	var m: ArrayMesh
	if lods:
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
		im.generate_lods(60, 25, [])
		m = im.get_mesh()
	else:
		m = ArrayMesh.new()
		var flags := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if a[Mesh.ARRAY_CUSTOM0] != null else 0
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	return m

func _tex(key: String) -> Texture2D:
	return load("res://assets/tex/%s.webp" % key.get_slice(".", key.get_slice_count(".") - 1))

func _col(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _shader(name: String, params: Dictionary) -> ShaderMaterial:
	var key := name + str(params)
	if cache.has(key): return cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name)
	params.fog_color = Vector3(fog.r, fog.g, fog.b)
	params.fog_density = 0.0042
	for k in params: m.set_shader_parameter(k, params[k])
	cache[key] = m
	return m

func _material(o: Dictionary, a: Array) -> Material:
	var d: Dictionary = o.material
	var u: Dictionary = d.uniforms
	if o.tag == "terrain":
		var p := {tiles = Vector4(u.uTiles[0], u.uTiles[1], u.uTiles[2], u.uTiles[3]), meadow_tint = _col(u.uMeadowTint)}
		for k in 4: p["g%d" % k] = _tex(u["uG%d" % k]); p["n%d" % k] = _tex(u["uN%d" % k])
		return _shader("terrain", p)
	if d.type == "ShaderMaterial":
		return _shader("water", {sun_dir = SUN.normalized()}) if u.has("uDeep") else _shader("waterfall", {})
	if a[Mesh.ARRAY_TEX_UV2] != null:
		return _shader("grass", {albedo_tex = _tex(d.map), use_tex = true}) if d.has("map") else _shader("grass", {use_tex = false})
	if u.has("uRockTile"):
		return _shader("rock", {albedo_tex = _tex(u.uRockMap), normal_tex = _tex(u.uRockNor), moss_tex = _tex(u.uRockMoss), tile = u.uRockTile, moss = u.uMossAmt, tint = _col(d.color)})
	if d.has("map"):
		if u.has("uTime"): return _shader("tree", {albedo_tex = _tex(d.map), card = not d.has("normalMap"), tint = _col(d.color)})
		return _shader("rock", {albedo_tex = _tex(d.map), normal_tex = _tex(d.normalMap), tint = _col(d.color)})
	var glow := Vector3.ZERO
	if d.type == "MeshBasicMaterial": glow = _col(d.color)
	elif d.has("emissive"): glow = _col(d.emissive) * float(d.emissiveIntensity)
	return _shader("plain", {tint = _col(d.color), glow = glow, banner = u.has("uTime")})

func _add(root: Node, n: Node, label: String) -> void:
	n.name = label
	root.add_child(n, true)
	n.owner = root

func _arena(world: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Arena"
	for o: Dictionary in world.objects:
		var a := _arrays(o.geometry, 0.5 if o.tag == "terrain" else 1.0)
		var mat := _material(o, a)
		if o.kind == "mesh":
			var parts := _split(a) if o.tag == "terrain" else [a]
			for part: Array in parts:
				var mesh := _mesh(part, false)
				mesh.surface_set_material(0, mat)
				var mi := MeshInstance3D.new(); mi.mesh = mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if o.cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tris += part[Mesh.ARRAY_INDEX].size() / 3
				_add(root, mi, o.tag if o.tag else "Mesh")
			continue
		if int(o.count) == 0: continue
		var mesh := _mesh(a, a[Mesh.ARRAY_INDEX].size() > 3000 and not mat.shader.resource_path.contains("tree"))
		mesh.surface_set_material(0, mat)
		tris += a[Mesh.ARRAY_INDEX].size() / 3 * int(o.count)
		var mats := _f(o.matrices)
		var cols := _f(o.colors) if o.colors else PackedFloat32Array()
		var cells := {}
		for k in int(o.count):
			var cell := Vector2i(floori(mats[k * 12 + 3] / CELL), floori(mats[k * 12 + 11] / CELL))
			if not cells.has(cell): cells[cell] = PackedInt32Array()
			cells[cell].append(k)
		for cell: Vector2i in cells:
			var ids: PackedInt32Array = cells[cell]
			var origin := Vector3((cell.x + 0.5) * CELL, 0, (cell.y + 0.5) * CELL)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = not cols.is_empty()
			mm.mesh = mesh
			mm.instance_count = ids.size()
			for j in ids.size():
				var e := ids[j] * 12
				mm.set_instance_transform(j, Transform3D(Basis(Vector3(mats[e], mats[e + 4], mats[e + 8]), Vector3(mats[e + 1], mats[e + 5], mats[e + 9]), Vector3(mats[e + 2], mats[e + 6], mats[e + 10])), Vector3(mats[e + 3], mats[e + 7], mats[e + 11]) - origin))
				if mm.use_colors: mm.set_instance_color(j, Color(cols[ids[j] * 3], cols[ids[j] * 3 + 1], cols[ids[j] * 3 + 2]))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.position = origin
			var ground_cover := a[Mesh.ARRAY_TEX_UV2] != null
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if o.cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if ground_cover:
				mi.visibility_range_end = 95.0
				mi.add_to_group("grass", true)
			_add(root, mi, "Cover" if ground_cover else (o.tag if o.tag else "Props"))

	var env := Environment.new()
	var sky := Sky.new()
	var hs := Color("#b3cdf5").srgb_to_linear(); var hg := Color("#5e5132").srgb_to_linear()
	var top := Color("#4f86cc").srgb_to_linear(); var gr := Color("#8f8a73").srgb_to_linear()
	var k := 1.15 / PI
	sky.sky_material = _shader("sky", {sun_dir = SUN.normalized(), top = Vector3(top.r, top.g, top.b), ground = Vector3(gr.r, gr.g, gr.b), hemi_sky = Vector3(hs.r, hs.g, hs.b) * k, hemi_ground = Vector3(hg.r, hg.g, hg.b) * k})
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new(); we.environment = env
	_add(root, we, "Env")
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffdcaa")
	sun.light_energy = 3.1 / PI
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.transform = Transform3D(Basis.looking_at(-SUN.normalized()), Vector3.ZERO)
	_add(root, sun, "Sun")

	root.set_meta("height", _f(world.height))
	root.set_meta("height_n", int(world.height.n))
	root.set_meta("height_half", float(world.height.half))
	root.set_meta("height_step", float(world.height.step))
	var obs := PackedFloat32Array()
	for ob: Dictionary in world.obstacles: obs.append_array([ob.x, ob.z, ob.r, ob.h if ob.kind != "tree" else 0.0])
	root.set_meta("obstacles", obs)
	_save(root, "res://baked/arena.scn")

## Split the terrain into culling chunks.
func _split(a: Array) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cells := {}
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
		var key := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
		if not cells.has(key): cells[key] = PackedInt32Array()
		cells[key].append_array([idx[t], idx[t + 1], idx[t + 2]])
	var out := []
	for key in cells:
		var map := {}
		var order := PackedInt32Array(); var ni := PackedInt32Array()
		for i: int in cells[key]:
			if not map.has(i): map[i] = order.size(); order.append(i)
			ni.append(map[i])
		var b := []; b.resize(Mesh.ARRAY_MAX)
		var pos := PackedVector3Array(); var nor := PackedVector3Array(); var col := PackedColorArray(); var spl := PackedByteArray()
		for i in order:
			pos.append(v[i]); nor.append(a[Mesh.ARRAY_NORMAL][i]); col.append(a[Mesh.ARRAY_COLOR][i])
			spl.append_array(a[Mesh.ARRAY_CUSTOM0].slice(i * 4, i * 4 + 4))
		b[Mesh.ARRAY_VERTEX] = pos; b[Mesh.ARRAY_NORMAL] = nor; b[Mesh.ARRAY_COLOR] = col; b[Mesh.ARRAY_CUSTOM0] = spl; b[Mesh.ARRAY_INDEX] = ni
		out.append(b)
	return out

func _hunter() -> void:
	var src: Node = load("res://assets/models/hunter.glb").instantiate()
	var skin_src: Node = load("res://assets/models/hunter_skin.glb").instantiate()
	var skel: Skeleton3D = src.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	var skin: MeshInstance3D
	for m: MeshInstance3D in skin_src.find_children("*", "MeshInstance3D", true, false):
		if m.skin: skin = m
	var xf := Transform3D.IDENTITY
	var n: Node = skel
	while n is Node3D: xf = n.transform * xf; n = n.get_parent()
	var root := Node3D.new(); root.name = "HunterBody"
	for c in skel.get_children(): c.free()
	skel.get_parent().remove_child(skel); skel.owner = null
	skel.transform = xf
	_add(root, skel, "Skeleton")
	skin.get_parent().remove_child(skin); skin.owner = null
	skin.transform = Transform3D.IDENTITY
	skel.add_child(skin); skin.owner = root; skin.name = "Skin"
	skin.skeleton = NodePath("..")
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex("hunter_skin_d")
	mat.normal_enabled = true; mat.normal_texture = _tex("hunter_skin_n")
	mat.roughness_texture = _tex("hunter_skin_mr"); mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic_texture = _tex("hunter_skin_mr"); mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE; mat.metallic = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	skin.mesh.surface_set_material(0, mat)
	var lib := AnimationLibrary.new()
	print("clips: ", player.get_animation_list())
	for name in player.get_animation_list():
		for want in CLIPS:
			if String(name).get_file() == want or String(name).get_file() == want.trim_suffix("_Loop"):
				lib.add_animation(want, player.get_animation(name))
	print("kept: ", lib.get_animation_list(), " bones ", skel.get_bone_count(), " binds ", skin.skin.get_bind_count(), " first bind ", skin.skin.get_bind_name(0), " xf ", xf)
	root.set_meta("clips", lib)
	_save(root, "res://baked/hunter.scn")

## Every beast is baked one metre tall with its feet on the ground; the game scales it.
func _beast(kind: String, s: Dictionary) -> void:
	var root := Node3D.new(); root.name = "Beast"
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(_arrays(s.geometry), true)
	var look: Array = {mossback = ["hide_moss", "#91d36a"], ashwing = ["hide_ash", "#ff9a6c"], tidehorn = ["hide_tide", "#7bd8de"], boss = ["hide_moss", "#b98cff"]}[kind]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex(look[0]); mat.roughness = 0.78; mat.metallic = 0.08
	mat.emission_enabled = true; mat.emission = Color(look[1]); mat.emission_energy_multiplier = 0.11
	mi.mesh.surface_set_material(0, mat)
	mi.scale = Vector3.ONE / float(s.height)
	mi.position.y = -float(s.minY) / float(s.height)
	_add(root, mi, "Body")
	print(kind, " aabb ", mi.mesh.get_aabb(), " tris ", mi.mesh.surface_get_array_index_len(0) / 3)
	_save(root, "res://baked/%s.scn" % kind)

func _save(root: Node, path: String) -> void:
	var ps := PackedScene.new()
	assert(ps.pack(root) == OK)
	print(path, " ", error_string(ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)))
	root.free()
