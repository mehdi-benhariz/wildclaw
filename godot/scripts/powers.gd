class_name Powers
extends Node
## The hunter's eight powers. `use` starts one; `step` carries the ones that last.

const LIST := {
	cable = {name = "Cable", cd = 2.4, color = "#70f6ff", text = "Yank a shardling into reach. Pulls you to the boss instead."},
	stasis = {name = "Stasis", cd = 5.8, color = "#8eeaff", text = "Freeze a shardling. Your next hit shatters it for extra damage."},
	kinetic = {name = "Kinetic", cd = 4.6, color = "#ffcf6b", text = "Lift a shardling and hurl it into the others."},
	well = {name = "Gravity well", cd = 11.0, color = "#b98cff", text = "Drag every shardling nearby into one spot, then implode."},
	echo = {name = "Echo", cd = 13.0, color = "#7dffcf", text = "Leave a double that shardlings chase. It explodes."},
	blink = {name = "Blink", cd = 4.5, color = "#9fb4ff", text = "Flash forward through anything, cutting all you pass."},
	icewall = {name = "Ice Wall", cd = 12.0, color = "#a8f0ff", text = "Raise a wall that stops orbs and rings. A charging boss breaks on it."},
	storm = {name = "Shard Storm", cd = 0.0, color = "#fff2a8", text = "Needs full resonance. Blades circle you and lightning falls."},
}

var game: Node
var left := {}           # power -> seconds until ready
var tethered: Shardling
var held: Shardling
var echo_t := 0.0
var echo_pos := Vector3.ZERO
var storm_t := 0.0
var _pull_t := 0.0
var _storm_tick := 0.0
var _bolt_tick := 0.0
var _spin := 0.0
## The wall runs from a to b; it stands until its time or its strength runs out.
var wall_t := 0.0
var wall_hp := 0.0
var wall_a := Vector3.ZERO
var wall_b := Vector3.ZERO
var _wall := Node3D.new()
var _after := []         # after-images of a blink: {node, mat, t}
var _ghost: Node3D
var _ghost_mat := StandardMaterial3D.new()
var _blades := Node3D.new()

func _ready() -> void:
	reset()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; _ghost_mat.albedo_color = Color("#7dffcf", 0.35)
	_ghost = _double(_ghost_mat)
	for i in 3: var mat: StandardMaterial3D = _ghost_mat.duplicate(); mat.albedo_color = Color("#7f9bff"); _after.append({node = _double(mat), mat = mat, t = 0.0})
	for i in 11:
		var c := Fx.piece("crystal", Fx.material("fx_ice")); var k := (i - 5) / 5.0; var h := randf_range(2.3, 3.4) * (1.0 - 0.3 * k * k)
		c.position = Vector3(k * 3.1, h * 0.42, randf_range(-0.16, 0.16)); c.scale = Vector3(1.25, h, 0.95); c.rotation = Vector3(randf_range(-0.12, 0.12), randf() * TAU, -k * 0.2 + randf_range(-0.08, 0.08)); _wall.add_child(c)
	_wall.visible = false; game.add_child(_wall)
	for i in 6:
		var b := Weapons.build(0); b.position = Vector3(cos(i * TAU / 6), 0, sin(i * TAU / 6)) * 2.6; b.rotation = Vector3(PI / 2, -i * TAU / 6, 0); Weapons.charge(b, 1.4); _blades.add_child(b)
	_blades.visible = false; game.add_child(_blades)

## A see-through copy of the hunter, for the echo and the blink.
func _double(mat: Material) -> Node3D:
	var g: Node3D = load("res://baked/hunter.scn").instantiate()
	for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false): m.material_override = mat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visible = false; game.add_child(g)
	return g

func _pose(g: Node3D, at: Transform3D) -> void:
	g.transform = at; g.visible = true; g.reset_physics_interpolation()
	var skel: Skeleton3D = g.get_node("Skeleton")
	for i in skel.get_bone_count(): skel.set_bone_pose(i, game.hunter.rig.skel.get_bone_pose(i))

func reset() -> void:
	wall_t = 0.0; _wall.hide()
	for a in _after: a.t = 0.0; a.node.hide()
	for k in LIST: left[k] = 0.0
	tethered = null; held = null; echo_t = 0.0; storm_t = 0.0; _pull_t = 0.0
	if _ghost: _ghost.visible = false; _blades.visible = false; game.fx.cable = PackedVector3Array()

func cooldown(k: String) -> float: return LIST[k].cd * game.hunter.mods.cooldown

var pulling: bool:
	get: return tethered != null

func use(k: String) -> bool:
	if k == "kinetic" and held: held.state_t = 0.0; return true
	if left[k] > 0.0 or game.hunter.state in ["faint", "victory"]: return false
	var h: Hunter = game.hunter
	var color := Color(LIST[k].color)
	var t: Shardling = game.target()
	if k in ["cable", "stasis", "kinetic"] and t == null: game.hud.toast("Nothing in range"); return false
	match k:
		"cable":
			tethered = t; _pull_t = 1.2; game.sfx("grapple")
			if not t.boss: t.hold("tethered", 0.0, Color.WHITE)
			game.fx.burst(t.aim, color)
		"stasis":
			if t.kind == "tideboss" and t.ward: t.freeze_ward(); game.hud.toast("Shell frozen: hit it")
			elif t.boss: t.cooldown = maxf(t.cooldown, 2.2); game.deal(t, 18.0, color, "power")
			else: t.hold("stasis", 2.8, color)
			game.fx.streak(h.transform * h.rig.launcher, t.aim, color, 0.16); game.fx.explode(t.aim, 1.2 + t.radius * 0.5, color, "frost"); game.sfx("charge", 1.35)
		"kinetic":
			game.fx.explode(t.pos + Vector3.UP * 0.3, 1.5, color, "earth"); game.sfx("whoosh", 1.2)
			if t.boss: game.deal(t, 24.0, color, "power"); game.hud.toast("Too heavy to lift")
			else: held = t; t.hold("held", 0.85, color)
		"well":
			var at: Vector3 = t.pos if t else Arena.grounded(h.pos + game.aim_flat() * 7.0)
			game.shots.zone("well", at, 9.0, 2.4, color); game.sfx("gather")
		"echo":
			echo_t = 4.0; echo_pos = h.pos; game.sfx("evade"); _pose(_ghost, h.transform)
			game.fx.ring(h.pos + Vector3.UP * 0.2, 2.2, color); game.fx.spray("ember", h.pos + Vector3.UP, 30, color, {speed = 2.0, spread = 0.6, up = 1.0, size = 0.1, life = 1.0})
		"blink": _blink(h, color)
		"icewall": _raise_wall(h, color)
		"storm":
			if game.resonance < 100.0: game.hud.toast("Resonance %d%%: land hits to charge it" % int(game.resonance)); return false
			game.resonance = 0.0; storm_t = 6.0; _blades.visible = true; game.sfx("roar", 1.5); game.cam.shake(0.5)
			game.fx.column(Arena.grounded(h.pos), 1.6, 26.0, color, 0.9, 1.0); game.fx.explode(h.pos + Vector3.UP, 4.5, color); game.fx.scar("crack", h.pos, 4.0, color, 1.0)
			for b in _blades.get_children(): game.fx.tail(b, Color("#6fefff"), 0.2, 0.26)
			game.hud.banner("SHARD STORM", "")
	left[k] = cooldown(k)
	return true

func step(dt: float) -> void:
	for k in left: left[k] = maxf(0.0, left[k] - dt)
	var h: Hunter = game.hunter
	if tethered:
		_pull_t -= dt
		if not tethered.alive or _pull_t <= 0.0:
			if tethered.state == "tethered": tethered.release()
			tethered = null; game.fx.cable = PackedVector3Array()
		else:
			var to: Vector3 = tethered.pos - h.pos; to.y = 0.0
			if tethered.boss:
				if to.length() > tethered.radius + 1.6: h.pos += to.normalized() * minf(22.0 * dt, to.length()); h.pos = Arena.resolve(h.pos, 0.45)
				else: _pull_t = 0.0
			else: tethered.pos = tethered.pos.lerp(h.pos + to.normalized() * 1.9, 1.0 - exp(-8.0 * dt)); if to.length() < 2.4: _pull_t = minf(_pull_t, 0.25)
			game.fx.cable = PackedVector3Array([h.transform * h.rig.launcher, tethered.aim])
	if held:
		if not held.alive or held.state != "held": held = null
		else:
			held.pos = held.pos.lerp(h.pos + game.aim_flat() * 2.3, 1.0 - exp(-8.0 * dt))
			if held.state_t <= 0.02:
				var m := held
				held = null
				m.release(_throw_dir(m) * 19.0); game.deal(m, 28.0, Color("#ffcf6b"), "power"); game.sfx("whoosh")
	if echo_t > 0.0:
		echo_t -= dt; _ghost_mat.albedo_color.a = 0.3 + 0.2 * sin(echo_t * (6.0 if echo_t > 1.0 else 26.0))
		if echo_t <= 0.0:
			_ghost.visible = false; game.sfx("blast"); game.cam.shake(0.35)
			game.fx.explode(echo_pos + Vector3.UP, 4.5, Color("#7dffcf")); game.fx.column(echo_pos, 1.0, 9.0, Color("#7dffcf"), 0.5, 1.0)
			game.blast(echo_pos, 4.5, 44.0 * h.mods.decoy, Color("#7dffcf"), 9.0)
	for a in _after:
		if a.t <= 0.0: continue
		a.t -= dt; a.mat.albedo_color.a = maxf(0.0, a.t) * 1.5; a.node.visible = a.t > 0.0
	if wall_t > 0.0:
		wall_t -= dt
		_wall.scale.y = minf(1.0, _wall.scale.y + dt * 9.0)
		if randf() < dt * 12.0: game.fx.emit("ember", wall_a.lerp(wall_b, randf()) + Vector3.UP * randf_range(0.2, 2.6), Vector3.UP * 0.4, Color("#c8f4ff"), 0.07, 1.3)
		if wall_t <= 0.0: break_wall()
	if storm_t > 0.0: _storm(dt, h)

# ── blink ──────────────────────────────────────────────────────────────

## At once to a point ahead, through enemies, rock and danger alike. Everything on the line is cut.
func _blink(h: Hunter, color: Color) -> void:
	var dir: Vector3 = game.move_dir.normalized() if game.move_dir.length() > 0.2 else game.assist(Vector3.ZERO)
	if dir == Vector3.ZERO: dir = game.aim_flat()
	var saved: bool = game.near_miss(); var from := h.pos; var to := Arena.resolve(from + dir * 8.0, 0.45); to = Arena.grounded(to)
	for i in 3: _pose(_after[i].node, Transform3D(h.basis, Arena.grounded(from.lerp(to, i / 3.0)))); _after[i].t = 0.28 + i * 0.09
	var up := Vector3.UP * 1.1
	game.fx.streak(from + up, to + up, Color(color, 0.7), 0.42, 0.3); game.fx.streak(from + up, to + up, Color.WHITE, 0.08, 0.2)
	for i in 5: game.fx.spray("ember", from.lerp(to, i / 4.0) + up, 7, color, {speed = 2.0, spread = 0.5, size = 0.11, life = 0.8})
	game.fx.explode(from + up, 1.2, color); game.fx.dust(from, 6); game.fx.dust(to, 8); game.fx.gust(from.lerp(to, 0.5), 4.0)
	game.sfx("evade", 1.3); game.sfx("trueSlash", 1.3); game.cam.shake(0.2)
	h.pos = to; h.vel = dir * 5.0; h.vy = 0.0; h.heading = atan2(dir.x, dir.z); h._set_state("move"); h.swing_open = false; h.transform = Transform3D(Basis(Vector3.UP, h.heading), to); h.reset_physics_interpolation()
	game.protect(0.35)
	if saved: game._start_flow()
	for m: Shardling in game.monsters.duplicate():
		if m.alive and Geometry3D.get_closest_point_to_segment(m.pos, from, to).distance_to(m.pos) < m.radius + 1.2: game.fx.cut(m.aim, color, dir, true); game.deal(m, 30.0, color, "power", dir.cross(Vector3.UP) * 4.0)

# ── ice wall ───────────────────────────────────────────────────────────

func _raise_wall(h: Hunter, color: Color) -> void:
	var f: Vector3 = game.assist(Vector3.ZERO)
	if f == Vector3.ZERO: f = game.aim_flat()
	var mid := Arena.grounded(h.pos + f * 2.6); var side := Vector3(-f.z, 0, f.x) * 3.4
	wall_a = Arena.grounded(mid - side); wall_b = Arena.grounded(mid + side); wall_t = 5.5; wall_hp = 90.0
	_wall.transform = Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), mid); _wall.scale.y = 0.08; _wall.show(); _wall.reset_physics_interpolation()
	for c: Node3D in _wall.get_children():
		# Each crystal starts from its own patch of ground.
		var at := _wall.transform * Vector3(c.position.x, 0, 0); c.position.y = Arena.height(at.x, at.z) - mid.y + c.scale.y * 0.42; Fx.paint(c, color, Vector4(1, 0, 0, 0))
	for i in 4: var at := wall_a.lerp(wall_b, i / 3.0); game.fx.scar("frost", at, 1.9, color, 0.0, 6.0); game.fx.spray("ice", at + Vector3.UP * 0.4, 7, Color(0.8, 0.94, 1.0, 0.25), {speed = 3.0, up = 5.0, size = 0.16, life = 0.9}); game.fx.dust(at, 4, 1.0, Color(0.85, 0.95, 1.0, 0.45))
	game.fx.light(mid + Vector3.UP, color, 9.0, 4.0, 0.5); game.sfx("break", 0.7); game.sfx("charge", 0.8); game.cam.shake(0.3)
	for m: Shardling in game.monsters.duplicate():
		if m.alive and _near_wall(m.pos).distance_to(m.pos) < m.radius + 0.9: game.deal(m, 16.0, color, "power", f * 7.0)

func _near_wall(p: Vector3) -> Vector3: return Geometry3D.get_closest_point_to_segment(p, wall_a, wall_b)

## True when the wall stands between two points.
func wall_between(from: Vector3, to: Vector3) -> bool:
	return wall_t > 0.0 and Geometry2D.segment_intersects_segment(Vector2(from.x, from.z), Vector2(to.x, to.z), Vector2(wall_a.x, wall_a.z), Vector2(wall_b.x, wall_b.z)) != null

func hurt_wall(amount: float) -> void:
	wall_hp -= amount; game.sfx("break", 1.7)
	for c: MeshInstance3D in _wall.get_children(): Fx.paint(c, Color("#a8f0ff"), Vector4(1, 1.0 - wall_hp / 90.0, 0, 0))
	if wall_hp <= 0.0: break_wall()

func break_wall() -> void:
	if not _wall.visible: return
	wall_t = 0.0; _wall.hide(); game.sfx("break", 0.9)
	for i in 6: var at := wall_a.lerp(wall_b, i / 5.0) + Vector3.UP * 1.1; game.fx.spray("ice", at, 13, Color(0.8, 0.94, 1.0, 0.25), {speed = 5.0, up = 2.5, size = 0.24, life = 1.2, spread = 0.8}); game.fx.spray("smoke", at, 2, Color(0.85, 0.95, 1.0, 0.4), {speed = 1.5, size = 1.3, life = 1.0, grow = 1.8})

## Keeps an enemy on its side of the wall. A charge into it ends badly for whoever is charging.
func meet_wall(m: Shardling, was: Vector3) -> void:
	if wall_t <= 0.0 or not m.alive or m.state in ["held", "tethered"]: return
	var near := _near_wall(m.pos); var off := m.pos - near; off.y = 0.0; var need := minf(m.radius, 1.6) + 0.45
	var crossed := wall_between(was, m.pos)
	if off.length() >= need and not crossed: return
	if m.boss and m.state == "strike":
		m.pos = was; m.stun(3.4); game.hud.toast("It broke on the ice: strike now"); game.sfx("slam"); game.cam.shake(0.7); game.score += 200
		break_wall(); game.fx.explode(near + Vector3.UP * 1.2, 3.5, Color("#a8f0ff"), "frost"); return
	if m.state == "thrown": m.velocity = Vector3.ZERO; m.state_t = 0.0; m.pos = was; hurt_wall(20.0); game.deal(m, 26.0, Color("#a8f0ff"), "power"); return
	if m.state == "strike": hurt_wall(10.0); m._enter("free")
	var side := was - near; side.y = 0.0
	if side.length() < 0.01: side = off if off.length() > 0.01 else Vector3.BACK
	m.pos = Arena.grounded(near + side.normalized() * need)

func _storm(dt: float, h: Hunter) -> void:
	storm_t -= dt; _spin += dt * 5.0; _storm_tick -= dt; _bolt_tick -= dt
	_blades.position = h.pos + Vector3.UP * 1.1; _blades.rotation.y = _spin
	if randf() < dt * 30.0: var a := randf() * TAU; game.fx.emit("ember", Arena.grounded(h.pos + Vector3(cos(a), 0, sin(a)) * 3.4), Vector3(-sin(a) * 4.0, 3.5, cos(a) * 4.0), Color("#8ff4ff"), 0.13, 1.0)
	if _storm_tick <= 0.0:
		_storm_tick = 0.3
		for m: Shardling in game.monsters: if m.alive and m.pos.distance_to(h.pos) < 3.8 + m.radius: game.deal(m, 11.0, Color("#35e9ff"), "storm")
	if _bolt_tick <= 0.0:
		_bolt_tick = 0.32
		var near: Array = game.monsters.filter(func(m): return m.alive and m.pos.distance_to(h.pos) < 20.0)
		if near:
			var m: Shardling = near.pick_random()
			game.fx.lightning(m.aim + Vector3(randf_range(-5, 5), 20, randf_range(-5, 5)), m.pos, Color("#fff2a8"), 0.24, 3); game.fx.light(m.aim + Vector3.UP * 2.0, Color("#dfe6ff"), 16.0, 7.0, 0.25); game.fx.scar("scorch", m.pos, 1.5, Color("#fff2a8"), 1.0, 5.0); game.fx.spray("stone", m.pos, 6, Color(0.45, 0.4, 0.34, 0.0), {speed = 4.0, up = 5.0, size = 0.14, life = 0.9})
			game.sfx("volley", 1.4); game.cam.shake(0.08)
			game.deal(m, 24.0, Color("#fff2a8"), "storm")
	if storm_t <= 0.0:
		_blades.visible = false
		for b in _blades.get_children(): game.fx.untail(b)

## Aim throws at another shardling roughly where the camera looks, so bowling works without precision.
func _throw_dir(thrown: Shardling) -> Vector3:
	var f: Vector3 = game.aim_flat(); var best := f; var top := 0.75
	for m: Shardling in game.monsters:
		if m == thrown or not m.alive: continue
		var d := m.pos - thrown.pos; d.y = 0.0
		var s := d.normalized().dot(f)
		if d.length() < 16.0 and s > top: top = s; best = d.normalized()
	return best
