class_name Fx
extends Node3D
## The effects kit: particles, blasts, ground scars, shock rings, trails, lightning, lights and rune circles.
## Everything is made once at the start and reused. Rules of the game never depend on what happens here.

## One emitter per kind; each particle is sent with its own place, speed, colour, size and life.
const KINDS := {
	smoke = {n = 260, tex = "smoke.webp", add = false, gravity = 0.7, drag = 1.9, order = -4},
	dirt = {n = 70, tex = "dirt.webp", add = false, gravity = -5.0, drag = 1.0, order = -3, upright = true},
	splash = {n = 70, tex = "splash.webp", add = false, gravity = -5.0, drag = 1.2, order = -2, upright = true},
	shard = {n = 320, gravity = -18.0, drag = 0.3, bounce = 0.4, solid = {}},
	ice = {n = 200, gravity = -18.0, drag = 0.3, bounce = 0.4, solid = {real = true, gain = 1.9, rough = 0.1}, photo = "fx_ice_d.webp"},
	stone = {n = 200, gravity = -18.0, drag = 0.3, bounce = 0.4, solid = {real = true, gain = 3.0, rough = 0.95}, photo = "rock_face1_d.webp"},
	flame = {n = 200, tex = "fire.webp", grid = Vector2(16, 4), gravity = 0.9, drag = 2.0, order = 1, upright = true, tall = 2.0, boost = 1.7},
	blast = {n = 24, tex = "blast.webp", grid = Vector2(5, 5), once = true, cover = 1.0, gravity = 0.8, drag = 1.6, order = 0, boost = 1.5},
	slash = {n = 40, tex = "slash.webp", add = true, gravity = 0.0, drag = 4.0, order = 3, boost = 1.6},
	glow = {n = 120, tex = "glow.png", add = true, gravity = 0.0, drag = 3.0, order = 2, boost = 1.3},
	ember = {n = 420, tex = "glow.png", add = true, gravity = 0.7, drag = 0.9, turbulence = 3.5, order = 3, boost = 2.2},
	spark = {n = 800, tex = "streak.png", add = true, gravity = -13.0, drag = 1.6, bounce = 0.35, stretch = 0.42, order = 4, boost = 2.0},
}
const SEND := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM

## Shared by enemies, shots and powers. Null in a run without a window, where nothing is drawn.
static var I: Fx
static var _mats := {}
static var _shapes := {}

var cable := PackedVector3Array()
var trail_color := Color(0.3, 0.95, 1.0)
## Pushes the grass over for a moment: {pos, r, t}. Read by the game's grass update.
var gusts := []
var _idle := DisplayServer.get_name() == "headless"
var _spray := {}
var _rings := []         # {node, t, life, r, inward, color, flat}
var _scars := {}         # texture -> [{node, t, life, heat}]
var _lights := []        # {node, t, life, energy}
var _columns := []       # {node, t, life, light}
var _runes: Array[MeshInstance3D] = []
var _rune_k := [0.0, 0.0, 0.0]
var _next := {}
var _trail := []         # [base, tip, age]
var _tails := {}         # node -> {pts, color, width, live}
var _bolts := []
var _lines := ArrayMesh.new()
var _v := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _i := PackedInt32Array()
var _eye := Vector3.ZERO

# ── shared materials and shapes ────────────────────────────────────────

static func tex(file: String) -> Texture2D: return load("res://assets/tex/fx_" + file)

static func material(shader: String, params := {}, order := 0) -> ShaderMaterial:
	var key := shader + str(params) + str(order)
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/%s.gdshader" % shader); m.render_priority = order
	m.set_shader_parameter("noise", tex("noise.png")); m.set_shader_parameter("height_tex", Arena.height_texture()); m.set_shader_parameter("height_map", Vector4(Arena._half, Arena._step, Arena._n, 0))
	if shader == "fx_ice": m.set_shader_parameter("photo", tex("ice_d.webp")); m.set_shader_parameter("photo_n", tex("ice_n.webp"))
	elif shader in ["fx_ground", "fx_orb"] and params.mode == 1: m.set_shader_parameter("photo", tex("lava.webp"))
	for k in params: m.set_shader_parameter(k, params[k])
	_mats[key] = m
	return m

## warn, dash, burn, rune, sigil (a rune that floats), scorch, crack, frost
static func ground(kind: String) -> ShaderMaterial:
	match kind:
		"warn": return material("fx_ground", {mode = 0, tex = tex("rune.png")}, -5)
		"dash": return material("fx_ground", {mode = 4}, -5)
		"burn": return material("fx_ground", {mode = 1}, -6)
		"shade": return material("fx_ground", {mode = 5}, -7)
		"rune": return material("fx_ground", {mode = 3, tex = tex("rune.png")}, -5)
		"sigil": return material("fx_ground", {mode = 3, tex = tex("rune.png"), conform = false}, 1)
		"scorch": return material("fx_ground", {mode = 2, tex = tex("scorch.png"), molten = true, photo = tex("lava.webp")}, -8)
		"frost": return material("fx_ground", {mode = 2, tex = tex("frost.png"), real = true, photo = tex("ice_d.webp")}, -8)
	return material("fx_ground", {mode = 2, tex = tex(kind + ".png")}, -8)

static func shape(kind: String) -> Mesh:
	if _shapes.has(kind): return _shapes[kind]
	var m: Mesh
	match kind:
		"disc": m = _disc()
		"wave":
			var c := CylinderMesh.new(); c.top_radius = 1.0; c.bottom_radius = 1.0; c.height = 1.0; c.cap_top = false; c.cap_bottom = false; c.radial_segments = 72; c.rings = 4; m = c
		"column":
			var c := CylinderMesh.new(); c.top_radius = 1.0; c.bottom_radius = 1.0; c.height = 1.0; c.cap_top = false; c.cap_bottom = false; c.radial_segments = 20; c.rings = 12; m = c
		"ball": var s := SphereMesh.new(); s.radius = 1.0; s.height = 2.0; s.radial_segments = 40; s.rings = 20; m = s
		"crystal": m = _crystal()
		"piece": var p := PrismMesh.new(); p.size = Vector3(0.7, 1.3, 0.5); m = p
		"quad": m = QuadMesh.new()
	_shapes[kind] = m
	return m

## A block of ice: six uneven faces that lean in, broken off at a slant.
static func _crystal() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(0xFFFFFFFF)
	var wide := [0.5, 0.43, 0.52, 0.4, 0.49, 0.45]; var lean := [0.1, -0.06, 0.05, 0.12, -0.04, 0.02]; var rows := [[-0.5, 1.0, 0.0], [0.14, 0.82, 0.05], [0.36, 0.5, 0.12]]; var tip := Vector3(0.07, 0.5, -0.04)
	for i in 6:
		for r in 3:
			var v := []
			for q in [[i, r], [i + 1, r], [i + 1, r + 1], [i, r + 1]]:
				var a: float = (q[0] % 6) * TAU / 6.0 + lean[q[0] % 6]
				if q[1] == 3: v.append(tip)
				else: var w: float = wide[q[0] % 6] * rows[q[1]][1]; v.append(Vector3(cos(a) * w, rows[q[1]][0] + sin(a * 2.0 + 1.0) * rows[q[1]][2], sin(a) * w))
			for k in ([0, 3, 1, 1, 3, 2] if r < 2 else [0, 3, 1]): st.set_uv(Vector2(i * 0.5 + (0.5 if k in [1, 2] else 0.0), -v[k].y)); st.add_vertex(v[k])
	st.generate_normals(); st.generate_tangents()
	return st.commit()

## A flat disc with enough points in it to follow the ground.
static func _disc() -> ArrayMesh:
	var v := PackedVector3Array([Vector3.ZERO]); var idx := PackedInt32Array()
	for ring in 7:
		for s in 32:
			var a := s * TAU / 32.0; var r := (ring + 1) / 7.0
			v.append(Vector3(cos(a) * r, 0, sin(a) * r))
			var n := 1 + ring * 32 + s; var m := 1 + ring * 32 + (s + 1) % 32
			if ring == 0: idx.append_array([0, n, m])
			else: idx.append_array([n - 32, n, m, n - 32, m, m - 32])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

static func piece(kind: String, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = shape(kind); m.material_override = mat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind in ["disc", "wave"]: m.extra_cull_margin = 6.0
	return m

static func paint(m: GeometryInstance3D, color: Color, look := Vector4.ZERO) -> void:
	m.set_instance_shader_parameter("tint", color); m.set_instance_shader_parameter("look", look)

# ── setup ──────────────────────────────────────────────────────────────

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	I = self
	for k: String in KINDS:
		var d: Dictionary = KINDS[k]; var p := GPUParticles3D.new()
		p.process_material = material("fx_spray", {gravity = d.gravity, drag = d.drag, turbulence = d.get("turbulence", 0.0), bounce = d.get("bounce", 0.0), stretch = d.get("stretch", 0.0), tumble = d.has("solid")})
		p.draw_pass_1 = shape("piece" if d.has("solid") else "quad")
		if d.has("solid"):
			var look: Dictionary = d.solid.duplicate()
			if d.has("photo"): look.photo = load("res://assets/tex/" + d.photo)
			p.material_override = material("fx_shard", look)
		elif d.has("grid"): p.material_override = material("fx_fire", {tex = tex(d.tex), grid = d.grid, once = d.has("once"), upright = d.has("upright"), tall = d.get("tall", 1.0), cover = d.get("cover", 0.6), boost = d.boost}, d.order)
		else: p.material_override = material("fx_add" if d.add else "fx_mix", {tex = tex(d.tex), streak = d.has("stretch"), upright = d.has("upright"), mono = d.add, boost = d.get("boost", 1.0)}, d.order)
		p.amount = d.n; p.lifetime = 4.0; p.emitting = false; p.fixed_fps = 0; p.interpolate = false; p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-150, -50, -150), Vector3(300, 200, 300)); p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p); _spray[k] = p
	for i in 14: _rings.append({node = _add(piece("wave", material("fx_wave"))), t = 0.0, life = 1.0, r = 1.0, inward = false, color = Color.WHITE, look = 0.0, wall = 1.0})
	for k in [["scorch", 7], ["crack", 6], ["frost", 5]]:
		_scars[k[0]] = []
		for i in k[1]: _scars[k[0]].append({node = _add(piece("disc", ground(k[0]))), t = 0.0, life = 1.0, heat = 0.0, color = Color.WHITE, turn = 0.0})
	for i in 5:
		var l := OmniLight3D.new(); l.shadow_enabled = false; l.light_specular = 0.3; l.omni_attenuation = 1.4; l.visible = false; add_child(l)
		_lights.append({node = l, t = 0.0, life = 1.0, energy = 0.0})
	for i in 7: _columns.append({node = _add(piece("column", material("fx_column"))), t = 0.0, life = 1.0, light = 0.0, color = Color.WHITE, h = 1.0})
	for i in 3: _runes.append(_add(piece("disc", ground("rune" if i == 0 else "sigil"))))
	var mi := MeshInstance3D.new(); mi.mesh = _lines; mi.material_override = material("fx_ribbon", {}, 2); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-150, -50, -150), Vector3(300, 200, 300))
	add_child(mi)

func _add(m: MeshInstance3D) -> MeshInstance3D:
	m.visible = false; add_child(m)
	return m

func _pick(name: String, list: Array) -> Dictionary:
	var i: int = _next.get(name, 0); _next[name] = (i + 1) % list.size()
	return list[i]

func clear() -> void:
	_trail.clear(); _bolts.clear(); _tails.clear(); gusts.clear(); cable = PackedVector3Array()
	for k in _scars: for s in _scars[k]: s.t = 0.0; s.node.hide()
	for i in 3: _rune_k[i] = 0.0; _runes[i].hide()

# ── particles ──────────────────────────────────────────────────────────

func emit(kind: String, at: Vector3, vel: Vector3, color: Color, size: float, life: float, grow := 1.0, spin := 0.0) -> void:
	if _idle: return
	(_spray[kind] as GPUParticles3D).emit_particle(Transform3D(Basis.IDENTITY, at), vel, color, Color(size, life, grow, spin), SEND)

## o: speed, size, life, grow, spread (metres around `at`), up (added lift), dir (throw it mostly that way), flat (hug the ground)
func spray(kind: String, at: Vector3, n: int, color: Color, o := {}) -> void:
	if _idle: return
	var speed: float = o.get("speed", 3.0); var size: float = o.get("size", 0.3); var life: float = o.get("life", 0.6); var spread: float = o.get("spread", 0.15)
	var up: float = o.get("up", 0.0); var dir: Vector3 = o.get("dir", Vector3.ZERO); var flat: bool = o.get("flat", false); var grow: float = o.get("grow", 1.0)
	for i in n:
		var d := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		if flat: d.y = absf(d.y) * 0.15
		var v: Vector3 = (d * (0.45 if dir != Vector3.ZERO else 1.0) + dir) * speed * randf_range(0.4, 1.15) + Vector3.UP * up * randf_range(0.5, 1.2)
		emit(kind, at + d * spread * randf(), v, Color(color * randf_range(0.8, 1.1), color.a), size * randf_range(0.65, 1.3), life * randf_range(0.65, 1.25), grow, randf_range(-3, 3))

## Sparks where a blow lands.
func burst(at: Vector3, color: Color, strength := 1.0) -> void:
	spray("spark", at, int(16 * strength), color, {speed = 8.0 * strength, size = 0.07, life = 0.45})
	emit("glow", at, Vector3.ZERO, Color(color, 0.8), 1.1 * strength, 0.14, 1.6)

## A cut: the slash picture, sparks thrown along the swing, splinters off the target.
func cut(at: Vector3, color: Color, dir: Vector3, heavy: bool) -> void:
	emit("slash", at, Vector3.ZERO, Color(color, 1.0), 3.4 if heavy else 2.1, 0.2, 1.35, randf_range(-5, 5))
	spray("spark", at, 34 if heavy else 16, color.lerp(Color.WHITE, 0.3), {speed = 13.0 if heavy else 9.0, size = 0.08, life = 0.4, dir = dir})
	spray("shard", at, 9 if heavy else 4, Color(color, 0.5), {speed = 6.0, size = 0.11, life = 0.8, up = 2.5, dir = dir * 0.6})
	if heavy: light(at, color, 7.0, 4.0, 0.2)

func flash(at: Vector3, color: Color, size: float, life := 0.16) -> void: emit("glow", at, Vector3.ZERO, color, size, life, 1.5)

func light(at: Vector3, color: Color, radius: float, energy: float, life: float) -> void:
	if _idle: return
	var l := _pick("light", _lights); var n: OmniLight3D = l.node
	n.position = at; n.light_color = color; n.omni_range = radius; n.light_energy = energy; n.visible = true
	l.t = life; l.life = life; l.energy = energy

func dust(at: Vector3, n: int, size := 0.8, color := Color(0.62, 0.55, 0.42, 0.4)) -> void:
	spray("smoke", at + Vector3.UP * 0.15, n, color, {speed = 1.8, size = size, life = 0.8, grow = 2.2, spread = 0.4, flat = true, up = 0.4})

func gust(at: Vector3, r: float) -> void: gusts.append({pos = at, r = r, t = 0.45})

## style: fire, frost, water, earth, or arcane (made of the colour itself)
func explode(at: Vector3, r: float, color: Color, style := "arcane") -> void:
	if _idle: return
	var g := Arena.grounded(at); var big := clampf(r / 3.0, 0.5, 2.0)
	flash(at, Color(color.lerp(Color.WHITE, 0.45), 0.85), r * 2.0, 0.12); flash(at, Color(color, 0.4), r * 3.0, 0.32)
	light(at + Vector3.UP * 0.8, color, r * 3.5, 7.0, 0.45); gust(g, r * 1.9)
	spray("spark", at, int(34 * big), color.lerp(Color.WHITE, 0.25), {speed = 5.0 + r * 2.8, size = 0.09, life = 0.65, up = 3.0})
	match style:
		"fire":
			for i in 3: emit("blast", at + Vector3(randfn(0, 0.16), 0.45 + i * 0.14, randfn(0, 0.16)) * r, Vector3.UP * (0.5 + i * 0.5), Color(1.0, 0.7, 0.5), r * (2.7 - i * 0.5), 1.15 + i * 0.2, 1.35, randf_range(-0.3, 0.3))
			spray("flame", g + Vector3.UP * 0.1 if at.y - g.y < 1.5 else at, int(9 * big), color, {speed = r * 1.3, size = r * 0.55, life = 0.7, spread = r * 0.5, up = 1.0, grow = 1.3, flat = true})
			spray("smoke", at, int(6 * big), Color(0.16, 0.13, 0.12, 0.75), {speed = r * 0.8, size = r * 0.7, life = 1.5, spread = r * 0.4, up = 2.4, grow = 2.0})
			spray("ember", at, int(26 * big), color, {speed = 4.0, size = 0.11, life = 1.7, spread = r * 0.5, up = 2.5})
			spray("stone", at, int(12 * big), Color(0.2, 0.16, 0.14, 0.0), {speed = 4.0 + r, size = 0.17, life = 1.2, up = 5.0})
			scar("scorch", g, r * 0.95, color, 1.0)
			if r >= 4.0:
				# Big ones climb into a mushroom: a stem, then a cap that rolls outward.
				for i in 14: emit("smoke", at + Vector3(randf_range(-0.5, 0.5), i * 0.22, randf_range(-0.5, 0.5)), Vector3(0, 6.0 + i * 0.35, 0), Color(0.3, 0.2, 0.15, 0.8), r * 0.38, 1.9, 1.6, randf_range(-1, 1))
				for i in 14: var a := i * TAU / 14.0; emit("smoke", at + Vector3.UP * r * 0.7, Vector3(cos(a) * r * 1.0, 9.0, sin(a) * r * 1.0), Color(0.22, 0.17, 0.15, 0.85), r * 0.6, 2.2, 1.9, randf_range(-1, 1))
		"frost":
			spray("ice", at, int(30 * big), Color(0.72, 0.93, 1.0, 0.3), {speed = 3.0 + r * 1.6, size = 0.2, life = 1.1, up = 4.0, spread = r * 0.3})
			spray("smoke", at, int(9 * big), Color(0.85, 0.95, 1.0, 0.45), {speed = r * 1.2, size = r * 0.6, life = 1.2, spread = r * 0.3, flat = true, grow = 1.9})
			spray("ember", at, int(18 * big), Color(0.7, 0.93, 1.0), {speed = 3.0, size = 0.07, life = 1.5, spread = r * 0.5})
			scar("frost", g, r * 1.05, color)
		"water":
			spray("splash", at, int(5 * big), Color(0.92, 0.98, 1.0, 0.95), {speed = r * 0.7, size = r * 1.1, life = 0.55, up = 3.0, grow = 1.5, spread = r * 0.3})
			spray("spark", at, int(30 * big), Color(0.75, 0.93, 1.0), {speed = 4.0 + r, size = 0.08, life = 0.8, up = 5.0})
			spray("smoke", at, int(7 * big), Color(0.85, 0.94, 1.0, 0.4), {speed = r, size = r * 0.55, life = 1.0, spread = r * 0.3, grow = 1.9})
		"earth":
			spray("dirt", at, int(5 * big), Color(1.0, 0.95, 0.88, 0.95), {speed = r * 0.6, size = r * 0.85, life = 0.6, up = 2.5, grow = 1.5, spread = r * 0.35})
			spray("smoke", at, int(12 * big), Color(0.6, 0.52, 0.4, 0.55), {speed = r * 1.6, size = r * 0.55, life = 1.2, flat = true, grow = 2.1, spread = r * 0.3})
			spray("stone", at, int(18 * big), Color(0.4, 0.35, 0.3, 0.0), {speed = 3.0 + r * 1.2, size = 0.19, life = 1.2, up = 5.5, spread = r * 0.4})
			scar("crack", g, r * 1.1, color, 1.0)
		_:
			spray("shard", at, int(16 * big), Color(color, 0.9), {speed = 4.0 + r * 1.4, size = 0.14, life = 0.9, up = 3.0})
			spray("smoke", at, int(7 * big), Color(color.lerp(Color(0.5, 0.5, 0.55), 0.45), 0.3), {speed = r * 1.1, size = r * 0.6, life = 0.9, spread = r * 0.3, grow = 1.9})
			spray("ember", at, int(20 * big), color, {speed = 3.5, size = 0.1, life = 1.3, spread = r * 0.5})
	ring(at, r * 1.25, color, false, 1.0 if style == "earth" else 2.0 if style == "water" else 0.0)

# ── things on the ground ───────────────────────────────────────────────

## `inward` shrinks the ring instead, for things that pull. look: 0 light, 1 dust, 2 water.
func ring(at: Vector3, radius: float, color: Color, inward := false, look := 0.0) -> void:
	if _idle: return
	var r := _pick("ring", _rings)
	# High above the ground it floats; near it, it follows the slope.
	var air := at.y - Arena.height(at.x, at.z) > 1.3
	r.t = 0.5; r.life = 0.5; r.r = radius; r.inward = inward; r.color = color; r.look = look; r.wall = clampf(radius * 0.22, 0.25, 1.3); r.air = -1.0 if air else 1.0
	r.node.position = at; r.node.visible = true

func scar(kind: String, at: Vector3, radius: float, color: Color, heat := 0.0, life := 9.0) -> void:
	if _idle: return
	var s := _pick(kind, _scars[kind])
	s.t = life; s.life = life; s.heat = heat; s.color = color; s.turn = randf() * TAU
	s.node.position = at; s.node.scale = Vector3(radius, 1, radius); s.node.visible = true

## A spout of water (light = 0) or a pillar of light (1).
func column(at: Vector3, radius: float, height: float, color: Color, life: float, lit := 0.0) -> void:
	if _idle: return
	var c := _pick("column", _columns)
	c.t = life; c.life = life; c.light = lit; c.color = color; c.h = height
	c.node.position = at + Vector3.UP * height * 0.5; c.node.scale = Vector3(radius, height, radius); c.node.visible = true

## The circles that stack up around the hunter while a strike is charged.
func charge(at: Vector3, level: int, color: Color, dt: float) -> void:
	if _idle: return
	var t := Time.get_ticks_msec() * 0.001
	for i in 3:
		_rune_k[i] = move_toward(_rune_k[i], 1.0 if level > i else 0.0, dt * (4.0 if level > i else 6.0))
		var n := _runes[i]; n.visible = _rune_k[i] > 0.01
		if not n.visible: continue
		var r: float = [2.0, 1.35, 0.85][i]; n.position = at + Vector3.UP * [0.0, 1.5, 2.7][i]; n.scale = Vector3(r, 1, r) * (1.4 - 0.4 * _rune_k[i])
		paint(n, color.lerp(Color.WHITE, 0.15 * i), Vector4(_rune_k[i], _rune_k[i] * 0.95, t * [0.8, -1.4, 2.2][i], 0))
	if level > 0 and randf() < dt * 20.0 * level:
		var a := randf() * TAU; emit("ember", Arena.grounded(at) + Vector3(cos(a) * 1.8, 0.1, sin(a) * 1.8), Vector3(-cos(a), 3.0, -sin(a)), color, 0.12, 0.9)

# ── ribbons ────────────────────────────────────────────────────────────

func trail(blade: PackedVector3Array) -> void:
	if blade: _trail.append([blade[0], blade[1], 0.0])

## Give a flying thing a tail. It keeps fading after the thing is gone.
func tail(node: Node3D, color: Color, width: float, life := 0.22) -> void:
	if not _idle: _tails[node.get_instance_id()] = {node = node, pts = [], color = color, width = width, life = life, live = true}

func untail(node: Node3D) -> void:
	var id := node.get_instance_id()
	if not _tails.has(id): return
	var t: Dictionary = _tails[id]; t.live = false; _tails.erase(id); _tails["%d.%d" % [id, Time.get_ticks_usec()]] = t

func recolor_tail(node: Node3D, color: Color) -> void:
	if _tails.has(node.get_instance_id()): _tails[node.get_instance_id()].color = color

func lightning(a: Vector3, b: Vector3, color: Color, width := 0.11, forks := 2) -> void:
	if _idle: return
	var jag := a.distance_to(b) * 0.06; var p := PackedVector3Array(); var n := 13
	for i in n: p.append(a.lerp(b, i / float(n - 1)) + Vector3(randfn(0, jag), randfn(0, jag * 0.6), randfn(0, jag)) * (1.0 if i in range(1, n - 1) else 0.0))
	_bolts.append({p = p, t = 0.24, life = 0.24, color = color, w = width})
	for f in forks:
		var from := p[randi_range(2, n - 5)]; var q := PackedVector3Array([from]); var d := ((b - a).normalized() + Vector3(randfn(0, 0.6), randfn(0, 0.3), randfn(0, 0.6))).normalized()
		for i in 5: from += d * jag * 2.4 + Vector3(randfn(0, jag), randfn(0, jag), randfn(0, jag)) * 0.6; q.append(from)
		_bolts.append({p = q, t = 0.17, life = 0.17, color = color, w = width * 0.45})
	burst(b, color)

## Straight streak left behind by something very fast.
func streak(a: Vector3, b: Vector3, color: Color, width: float, life := 0.3) -> void:
	if not _idle: _bolts.append({p = PackedVector3Array([a, a.lerp(b, 0.3), a.lerp(b, 0.7), b]), t = life, life = life, color = color, w = width})

## Three claw marks torn through the air in front of a beast.
func claws(at: Vector3, dir: Vector3, size: float, color: Color) -> void:
	if _idle: return
	var side := dir.cross(Vector3.UP).normalized()
	for i in 3:
		var p := PackedVector3Array(); var o := (i - 1) * 0.28 * size
		for k in 7: var a := lerpf(-1.1, 1.1, k / 6.0); p.append(at + side * (sin(a) * size * 0.8 + o * 0.4) + Vector3.UP * ((cos(a) * 0.55 - sin(a) * 0.5) * size + o) + dir * cos(a) * size * 0.45)
		_bolts.append({p = p, t = 0.22, life = 0.22, color = color, w = 0.09 * size})

func _ribbon(p: Array, width: float, color: Color, fade_from := 0.0, head := 1.0) -> void:
	var n := p.size(); var at := _v.size()
	if n < 2: return
	for i in n:
		var k := i / float(n - 1); var along: Vector3 = p[mini(i + 1, n - 1)] - p[maxi(i - 1, 0)]
		var side := along.cross(_eye - p[i]).normalized() * width * lerpf(fade_from, head, k)
		var c := Color(color, color.a * lerpf(fade_from, 1.0, k))
		_v.append(p[i] - side); _v.append(p[i] + side); _c.append(c); _c.append(c)
		_uv.append(Vector2(0, i * 0.3)); _uv.append(Vector2(1, i * 0.3))
		if i: var o := at + i * 2; _i.append_array([o - 2, o - 1, o, o - 1, o + 1, o])

## The blade's sweep, smoothed between the 60 samples a second that the game takes.
func _sweep() -> void:
	var n := _trail.size(); var at := _v.size(); var count := 0
	for s in n - 1:
		var a: Array = _trail[maxi(s - 1, 0)]; var b: Array = _trail[s]; var c: Array = _trail[s + 1]; var d: Array = _trail[mini(s + 2, n - 1)]
		for j in 4 if s < n - 2 else 5:
			var k := j / 4.0; var age := lerpf(b[2], c[2], k) / 0.17; var al := clampf(1.0 - age, 0.0, 1.0)
			var lo: Vector3 = b[0].cubic_interpolate(c[0], a[0], d[0], k); var hi: Vector3 = b[1].cubic_interpolate(c[1], a[1], d[1], k)
			var out := (hi - lo) * 0.12
			for e in [[lo.lerp(hi, age * 0.6), 0.02, 0.0], [hi - out * 0.4, 0.5, 1.0], [hi + out, 1.0, 0.7]]: _v.append(e[0]); _uv.append(Vector2(e[1], (s + k) * 0.12)); _c.append(Color(trail_color, al * al * e[2]))
			if count:
				var o := at + count * 3
				for q in 2: _i.append_array([o - 3 + q, o - 2 + q, o + q, o - 2 + q, o + 1 + q, o + q])
			count += 1

# ── each frame ─────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	if _idle: return
	for r in _rings:
		if r.t <= 0.0: continue
		r.t -= dt
		var k := clampf(1.0 - r.t / r.life, 0.0, 1.0); var e := 1.0 - pow(1.0 - k, 3.0); var size: float = maxf(0.05, r.r * ((1.0 - e) if r.inward else e))
		r.node.visible = r.t > 0.0; r.node.scale = Vector3(size, 1, size)
		paint(r.node, r.color, Vector4(r.wall * (1.0 - k * 0.5), (1.0 - k) * minf(1.0, k * 8.0 + 0.3), r.look, maxf(size, 1.0) * r.air))
	for key in _scars: for s in _scars[key]:
		if s.t <= 0.0: continue
		s.t -= dt; s.node.visible = s.t > 0.0
		paint(s.node, s.color, Vector4(s.heat * clampf(1.0 - (s.life - s.t) / 2.2, 0.0, 1.0), clampf(s.t / 2.5, 0.0, 1.0) * clampf((s.life - s.t) * 12.0, 0.0, 1.0), s.turn, 0))
	for l in _lights:
		if l.t <= 0.0: continue
		l.t -= dt; l.node.visible = l.t > 0.0; l.node.light_energy = l.energy * pow(clampf(l.t / l.life, 0.0, 1.0), 1.6)
	for c in _columns:
		if c.t <= 0.0: continue
		c.t -= dt; c.node.visible = c.t > 0.0
		var k: float = 1.0 - c.t / c.life; paint(c.node, c.color, Vector4(minf(1.0, k * 6.0), clampf((1.0 - k) * 2.2, 0.0, 1.0), c.light, 0))
	for i in range(gusts.size() - 1, -1, -1): gusts[i].t -= dt; if gusts[i].t <= 0.0: gusts.remove_at(i)
	_ribbons(dt)

func _ribbons(dt: float) -> void:
	_v.clear(); _c.clear(); _uv.clear(); _i.clear(); _eye = get_viewport().get_camera_3d().global_position
	for s in _trail: s[2] += dt
	while _trail and _trail[0][2] > 0.17: _trail.pop_front()
	if _trail.size() >= 3: _sweep()
	if cable.size() == 2:
		var p := []; var t := Time.get_ticks_msec() * 0.02
		for i in 9: var k := i / 8.0; p.append(cable[0].lerp(cable[1], k) + Vector3(0, sin(k * 9.0 - t) * 0.07 * sin(k * PI), cos(k * 7.0 - t) * 0.07 * sin(k * PI)))
		_ribbon(p, 0.1, Color("#70f6ff"), 1.0)
	for id in _tails.keys():
		var t: Dictionary = _tails[id]
		if t.live and is_instance_valid(t.node):
			var at: Vector3 = t.node.get_global_transform_interpolated().origin if t.node.is_physics_interpolated_and_enabled() else t.node.global_position
			if t.pts.is_empty() or t.pts[-1][0].distance_squared_to(at) > 0.09: t.pts.append([at, 0.0])
		for p in t.pts: p[1] += dt
		while t.pts and t.pts[0][1] > t.life: t.pts.pop_front()
		if not t.live and t.pts.is_empty() or not is_instance_valid(t.node): _tails.erase(id); continue
		_ribbon(t.pts.map(func(p): return p[0]), t.width, Color(t.color, 0.9))
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Dictionary = _bolts[i]
		b.t -= dt
		if b.t <= 0.0: _bolts.remove_at(i)
		else: _ribbon(b.p, b.w * (0.6 + 0.4 * b.t / b.life), Color(b.color, b.t / b.life), 0.55, 0.55 if b.p.size() != 4 else 1.0)
	_lines.clear_surfaces()
	if _i.is_empty(): return
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _v; a[Mesh.ARRAY_COLOR] = _c; a[Mesh.ARRAY_TEX_UV] = _uv; a[Mesh.ARRAY_INDEX] = _i
	_lines.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)

## Puts one of everything in front of the title camera, tiny, so nothing has to be prepared during a fight.
func prewarm(at: Vector3) -> void:
	if _idle: return
	for k in KINDS: emit(k, at, Vector3.ZERO, Color(1, 1, 1, 0.02), 0.02, 0.3)
	for k in _scars: scar(k, at, 0.02, Color.BLACK, 0.0, 0.3)
	ring(at, 0.02, Color.BLACK); column(at, 0.01, 0.02, Color.BLACK, 0.3); light(at, Color.BLACK, 1.0, 0.01, 0.3); lightning(at, at + Vector3.UP * 0.02, Color(1, 1, 1, 0.01)); charge(at, 3, Color.BLACK, 0.1)
