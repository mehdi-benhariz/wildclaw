class_name Shots
extends Node3D
## Everything that flies, spreads or lies on the ground: bolts, orbs, moon discs, shock rings, fire, wells and health shards.

## shape -> [mesh, shader, settings]
const SHAPES := {
	orb = ["ball", "fx_orb", {mode = 0}], rock = ["ball", "fx_orb", {mode = 1}], hole = ["ball", "fx_orb", {mode = 3}], disk = ["disc", "fx_disk", {}], wave = ["wave", "fx_wave", {}],
}
const DISC_RANGE := 14.0

var game: Node
var list := []       # {pos, vel, hostile, damage, pierce, life, owner, struck, node, color}
var zones := []      # {kind, pos, r, t, tick, node, ...}
var shards := []     # {pos, node, t}
var discs := []      # {pos, dir, phase, gone, struck, damage, heavy, t, tick, node}
var _free := {}      # shape -> [Node3D]
var _gem: SphereMesh

func _ready() -> void:
	_gem = SphereMesh.new(); _gem.radius = 0.6; _gem.height = 2.0; _gem.radial_segments = 4; _gem.rings = 1

func _take(shape: String, color: Color, look := Vector4(1, 1, 0, 0)) -> Node3D:
	var m: Node3D
	if _free.get(shape, []): m = _free[shape].pop_back()
	else:
		if shape == "moon": m = Node3D.new(); var blade := Weapons.build(4); blade.transform = Transform3D.IDENTITY; Weapons.charge(blade, 0.7); m.add_child(blade); m.scale = Vector3.ONE * 1.25
		elif shape == "gem":
			var g := MeshInstance3D.new(); g.mesh = _gem; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = Color("#8dffb0"); g.material_override = mat; m = g
		elif SHAPES.has(shape): var s: Array = SHAPES[shape]; m = Fx.piece(s[0], Fx.material(s[1], s[2], 0 if shape != "disk" else 1))
		else: m = Fx.piece("disc", Fx.ground(shape))
		add_child(m)
	if m is MeshInstance3D and shape != "gem": Fx.paint(m, color, look)
	m.rotation = Vector3.ZERO; m.show()
	return m

func _put(shape: String, m: Node3D) -> void:
	m.hide(); game.fx.untail(m)
	if not _free.has(shape): _free[shape] = []
	_free[shape].append(m)

func _drop_zone(z: Dictionary) -> void:
	_put(z.shape, z.node)
	if z.has("extra"): _put(z.extra_shape, z.extra)

func clear() -> void:
	for s in list: _put("orb", s.node)
	for z in zones: _drop_zone(z)
	for s in shards: _put("gem", s.node)
	for d in discs: _put("moon", d.node)
	list.clear(); zones.clear(); shards.clear(); discs.clear()

func fire(at: Vector3, vel: Vector3, color: Color, size: float, props: Dictionary) -> void:
	var s := {pos = at, vel = vel, hostile = false, damage = 10.0, pierce = 0, life = 1.1, owner = null, struck = [], color = color, size = size, mark = null}
	s.merge(props, true)
	s.node = _take("orb", color)
	s.node.position = at; s.node.scale = Vector3.ONE * size; s.node.reset_physics_interpolation()
	game.fx.tail(s.node, color, size * 1.15, 0.26); game.fx.flash(at, color, size * 5.0)
	list.append(s)

func zone(kind: String, at: Vector3, radius: float, seconds: float, color: Color, props := {}) -> Dictionary:
	var shape: String = {wave = "wave", fire = "burn", well = "hole", mark = "warn", scorch = "burn"}[kind]
	var z := {kind = kind, pos = at, r = radius, t = seconds, tick = 0.0, delay = 0.0, follow = false, shape = shape, struck = false, color = color, look = 1.0}
	z.merge(props, true)
	z.node = _take(shape, color, Vector4.ZERO)
	z.node.position = at + Vector3.UP * (0.15 if kind != "well" else 1.7); z.node.scale = Vector3.ONE * 0.01; z.node.reset_physics_interpolation()
	if kind == "well": z.extra_shape = "disk"
	elif z.get("effect", "") == "meteor": z.extra_shape = "rock"
	if z.has("extra_shape"): z.extra = _take(z.extra_shape, color); z.extra.position = z.node.position; z.extra.scale = Vector3.ONE * 0.01; z.extra.visible = kind == "well"; z.extra.reset_physics_interpolation()
	zones.append(z)
	return z

func drop(at: Vector3) -> void:
	var n := _take("gem", Color("#8dffb0"))
	n.scale = Vector3.ONE * 0.2; n.position = at; n.reset_physics_interpolation()
	shards.append({pos = Arena.grounded(at), node = n, t = 0.0})

## dt: player time. slow: the same step in the enemies' (possibly slowed) time.
func step(dt: float, slow: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var s: Dictionary = list[i]
		if _step_shot(s, slow if s.hostile else dt): _put("orb", s.node); list.remove_at(i)
	for i in range(discs.size() - 1, -1, -1):
		if _step_disc(discs[i], dt): _put("moon", discs[i].node); discs.remove_at(i)
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		if _step_zone(z, slow if z.kind in ["wave", "mark", "scorch"] else dt): _drop_zone(z); zones.remove_at(i)
	for i in range(shards.size() - 1, -1, -1):
		var s: Dictionary = shards[i]
		s.t += dt
		var to: Vector3 = game.hunter.pos - s.pos
		if to.length() < 4.5 and s.t > 0.4: s.pos += to.normalized() * minf(to.length(), 11.0 * dt)
		s.node.position = s.pos + Vector3.UP * (0.65 + sin(s.t * 3.0) * 0.1); s.node.rotation.y = s.t * 2.0
		if randf() < dt * 7.0: game.fx.emit("ember", s.node.position, Vector3.UP, Color("#8dffb0"), 0.08, 0.8)
		if to.length() < 0.8 and s.t > 0.3:
			game.hunter.heal(22.0); game.sfx("potion"); game.fx.ring(game.hunter.pos + Vector3.UP * 0.2, 1.4, Color("#8dffb0")); game.fx.spray("ember", game.hunter.pos + Vector3.UP, 24, Color("#8dffb0"), {speed = 1.5, up = 2.0, spread = 0.7, size = 0.1, life = 1.0})
			game.hud.number(game.hunter.pos + Vector3.UP * 2.0, "+22", Color("#8dffb0"))
			_put("gem", s.node); shards.remove_at(i)

func _step_shot(s: Dictionary, dt: float) -> bool:
	var from: Vector3 = s.pos
	# A bolt bends toward the beast it was meant for until it has hit it.
	if not s.hostile and is_instance_valid(s.mark) and s.mark.alive and s.mark not in s.struck:
		var way: Vector3 = (s.mark.aim - s.pos).normalized(); var now: Vector3 = s.vel.normalized(); var off := now.angle_to(way)
		if off > 0.001 and off < 1.2: s.vel = now.slerp(way, minf(1.0, 5.0 * dt / off)) * s.vel.length()
	s.life -= dt; s.pos += s.vel * dt
	if s.hostile:
		s.pos.y = lerpf(s.pos.y, Arena.height(s.pos.x, s.pos.z) + 1.0, 1.0 - exp(-6.0 * dt))
		if game.powers.wall_between(from, s.pos): _splash(s); game.powers.hurt_wall(12.0); return true
		var h: Hunter = game.hunter
		if h.trail_active and not h.arms.ranged:
			var b := h.blade()
			if Geometry3D.get_closest_point_to_segment(s.pos, b[0], b[1]).distance_to(s.pos) < 1.05: _reflect(s)
		if s.hostile and Vector2(s.pos.x - h.pos.x, s.pos.z - h.pos.z).length() < (0.55 if h.state != "guard" else 0.8) and absf(s.pos.y - h.pos.y - 1.0) < 1.2:
			var hurt: bool = game.hurt_player(s.pos, s.damage)
			if game.guarded == "parry": _reflect(s)
			elif hurt or game.guarded == "block": _splash(s); return true
	else:
		for m: Shardling in game.monsters:
			if not m.alive or m in s.struck or m.aim.distance_to(s.pos) > m.radius + 0.3 + s.size: continue
			s.struck.append(m)
			game.deal(m, s.damage, s.color, "returned" if s.get("returned", false) else "shot", s.vel.normalized() * 3.0)
			if s.size > 0.2: game.fx.explode(s.pos, 1.3, s.color)
			if s.pierce <= 0: return true
			s.pierce -= 1
	if s.pos.y < Arena.height(s.pos.x, s.pos.z): _splash(s); return true
	s.node.position = s.pos
	if randf() < dt * 30.0: game.fx.emit("ember", s.pos, s.vel * 0.12, s.color, s.size * 0.5, 0.5)
	return s.life <= 0.0

func _splash(s: Dictionary) -> void: game.fx.explode(s.pos, 1.1, s.color, "water" if s.hostile and s.color.b > 0.9 and s.color.r < 0.6 else "arcane")

## Batted back with a melee swing: it returns to whoever sent it.
func _reflect(s: Dictionary) -> void:
	var to: Vector3 = game.aim_flat()
	if is_instance_valid(s.owner) and s.owner.alive: to = (s.owner.aim - s.pos).normalized()
	s.hostile = false; s.returned = true; s.vel = to * 30.0; s.damage = 46.0; s.life = 1.5; s.color = Color("#ffffff")
	Fx.paint(s.node, Color.WHITE, Vector4(1, 0, 0, 0)); game.fx.recolor_tail(s.node, Color.WHITE)
	game.reward_reflect(s.pos)

# ── the moon disc ──────────────────────────────────────────────────────

func throw_disc(at: Vector3, dir: Vector3, amount: float, heavy: bool, hover: float) -> void:
	var n := _take("moon", Color.WHITE)
	n.position = at; n.reset_physics_interpolation(); game.fx.tail(n, Color("#cfe0ff"), 0.42, 0.24)
	discs.append({pos = at, dir = dir, phase = "out", gone = 0.0, struck = [], damage = amount, heavy = heavy, t = hover, tick = 0.0, node = n})

func recall_discs() -> void:
	for d in discs: if d.phase != "back": d.phase = "back"; d.struck.clear()

func _step_disc(d: Dictionary, dt: float) -> bool:
	var h: Hunter = game.hunter; var reach := 0.75
	match d.phase:
		"out":
			var far := DISC_RANGE * (0.7 if d.heavy else 1.0); var pace: float = 30.0 * (1.1 - 0.75 * d.gone / far)
			d.pos += d.dir * pace * dt; d.gone += pace * dt
			var stop := Arena.blocks(d.pos)
			if stop: game.fx.burst(d.pos, Color("#fff0c0")); game.sfx("metal1", 1.4); d.pos -= d.dir * 0.5
			if stop or d.gone >= far: d.phase = "hover" if d.heavy and not stop else "back"; d.struck.clear()
		"hover":
			# Stays spinning where it was sent, drifting after the nearest prey.
			d.t -= dt; d.tick -= dt; reach = 1.7
			var prey: Shardling = null
			for m: Shardling in game.monsters: if m.alive and m.pos.distance_to(d.pos) < 7.0 and (prey == null or m.pos.distance_to(d.pos) < prey.pos.distance_to(d.pos)): prey = m
			if prey and prey.aim.distance_to(d.pos) > 0.3: d.pos = d.pos.move_toward(prey.aim, 3.5 * dt)
			if d.tick <= 0.0: d.tick = 0.28; d.struck.clear(); game.fx.ring(d.pos, 1.7, Color("#cfe0ff")); game.sfx("swing", 1.7)
			if d.t <= 0.0: d.phase = "back"; d.struck.clear()
		"back":
			var to: Vector3 = h.pos + Vector3.UP * 1.1 - d.pos
			if to.length() < 1.0: game.sfx("metal1", 1.7); game.fx.flash(d.pos, Color("#dfe8ff"), 1.6); return true
			d.pos += to.normalized() * minf(34.0 * dt, to.length())
	if d.phase != "hover" and d.dir.y > -0.2: d.pos.y = lerpf(d.pos.y, maxf(d.pos.y, Arena.height(d.pos.x, d.pos.z) + 0.6), 1.0 - exp(-20.0 * dt))
	for m: Shardling in game.monsters.duplicate():
		if not m.alive or m in d.struck or m.aim.distance_to(d.pos) > m.radius + reach: continue
		d.struck.append(m)
		game.fx.cut(m.aim, Color("#dfe8ff"), d.dir * (-1.0 if d.phase == "back" else 1.0), false); game.sfx("hit", 1.35)
		game.deal(m, d.damage, Color("#dfe8ff"), "shot", Vector3.ZERO if d.phase == "hover" else d.dir * 2.0)
	# It slices enemy orbs out of the air.
	for s in list: if s.hostile and s.pos.distance_to(d.pos) < 1.0: s.life = 0.0; _splash(s)
	d.node.position = d.pos; d.node.rotation.y += dt * 26.0
	return false

# ── on the ground ──────────────────────────────────────────────────────

func _step_zone(z: Dictionary, dt: float) -> bool:
	var h: Hunter = game.hunter; var fx: Fx = game.fx
	# A delayed hazard waits unseen; one that follows settles under the hunter when its time comes.
	if z.delay > 0.0:
		z.delay -= dt; z.node.visible = z.delay <= 0.0
		if z.follow: z.pos = Arena.grounded(h.pos); z.node.position = z.pos + Vector3.UP * 0.15; z.node.reset_physics_interpolation()
		return false
	z.t -= dt
	match z.kind:
		"wave":
			z.r += z.speed * dt
			z.node.scale = Vector3(z.r, 1, z.r)
			var d := Vector2(h.pos.x - z.pos.x, h.pos.z - z.pos.z).length()
			if not z.struck and absf(d - z.r) < 0.6:
				# Leaping or rolling through the ring both work.
				if h.grounded: z.struck = true; game.hurt_player(z.pos, z.damage)
			Fx.paint(z.node, z.color, Vector4(1.5 if z.look > 1.5 else 1.15, clampf(z.t * 2.5, 0.0, 1.0), z.look, z.r))
			for i in 2:
				if randf() > dt * z.r * 9.0: continue
				var a := randf() * TAU; var at := Arena.grounded(z.pos + Vector3(cos(a), 0, sin(a)) * z.r); var push: Vector3 = Vector3(cos(a), 0, sin(a)) * z.speed * 0.6
				if z.look > 1.5: fx.emit("splash", at + Vector3.UP * 0.6, push + Vector3.UP * 2.0, Color(0.92, 0.98, 1.0, 0.8), 1.2, 0.45, 1.4)
				else: fx.emit("smoke", at + Vector3.UP * 0.3, push, Color(0.6, 0.52, 0.4, 0.45), 1.0, 0.7, 2.0, 1.0); fx.emit("stone", at, push + Vector3.UP * 5.0, Color(0.45, 0.4, 0.34, 0.0), 0.16, 0.9)
		"mark":
			var k := clampf(1.0 - z.t / z.warn, 0.0, 1.0); var fiery: bool = z.effect == "meteor"
			z.node.scale = Vector3(z.r, 1, z.r)
			Fx.paint(z.node, Color("#ff3b4e") if k > 0.7 else z.color, Vector4(k, 0.6 + 0.4 * k, 0, 0))
			if fiery:
				var way := Vector3(5.0, 17.0, 2.5) * (1.0 - k * k); var rock: Node3D = z.extra
				rock.position = z.pos + way
				if not rock.visible: rock.scale = Vector3.ONE * 0.5; rock.show(); rock.reset_physics_interpolation(); fx.tail(rock, Color("#ff7a2c"), 0.5, 0.26)
				rock.rotation += Vector3(5, 3, 0) * dt
				for i in 2: if randf() < dt * 35.0: fx.emit("flame", rock.position, way.normalized() * 3.0, Color("#ff7a30"), 1.0, 0.4, 0.5)
				if randf() < dt * 18.0: fx.emit("smoke", rock.position, way.normalized() * 2.0, Color(0.2, 0.16, 0.15, 0.55), 0.7, 0.9, 2.0, 1.0)
			elif randf() < dt * (14.0 + 40.0 * k):
				var a := randf() * TAU; fx.emit("spark", z.pos + Vector3(cos(a), 0.05, sin(a)) * z.r * randf(), Vector3.UP * (2.0 + 4.0 * k), Color(0.75, 0.93, 1.0), 0.07, 0.4)
			if z.t <= 0.0:
				game.sfx("blast" if fiery else "splash", 1.1); game.cam.shake(0.2)
				if fiery: fx.explode(z.pos + Vector3.UP * 0.4, 2.3, z.color, "fire")
				else: fx.column(z.pos, 0.6, 6.5, z.color, 0.75); fx.explode(z.pos + Vector3.UP * 0.4, 2.2, z.color, "water"); fx.spray("splash", z.pos + Vector3.UP * 5.0, 4, Color(0.92, 0.98, 1.0, 0.9), {speed = 2.0, size = 2.2, life = 0.8, grow = 1.4})
				if h.pos.distance_to(z.pos) < z.r + 0.2: game.hurt_player(z.pos, z.damage)
				if fiery: zone("scorch", z.pos, z.r * 0.8, 3.5, z.color)
		"scorch":
			_burn(z, dt)
			z.tick -= dt
			if z.tick <= 0.0 and h.grounded and h.pos.distance_to(z.pos) < z.r: z.tick = 0.45; game.scorch_player(3.0)
		"fire":
			_burn(z, dt)
			z.tick -= dt
			if z.tick <= 0.0:
				z.tick = 0.4
				for m: Shardling in game.monsters: if m.alive and m.pos.distance_to(z.pos) < z.r + m.radius: game.deal(m, z.damage, z.color, "burn")
		"well":
			var grow := minf(1.0, minf((2.4 - z.t) * 5.0, z.t * 6.0)); var pulse := 1.0 + sin(z.t * 14.0) * 0.05
			z.node.scale = Vector3.ONE * maxf(0.01, 0.62 * grow * pulse); z.extra.scale = Vector3.ONE * maxf(0.01, 2.7 * grow); z.extra.rotation = Vector3(0.3, 0, 0.18)
			Fx.paint(z.extra, z.color, Vector4(1, 0, 0, 0))
			z.tick -= dt
			if z.tick <= 0.0: z.tick = 0.3; fx.ring(z.pos + Vector3.UP * 0.3, z.r, z.color, true); fx.light(z.node.position, z.color, 9.0, 3.0, 0.4); fx.gust(z.pos, 4.0)
			for i in 3:
				if randf() > dt * 45.0: continue
				var a := randf() * TAU; var o := Vector3(cos(a), randf_range(-0.2, 0.35), sin(a)) * randf_range(2.5, 6.0)
				fx.emit("ember" if i else "shard", z.node.position + o, -o * 2.0 + Vector3(-sin(a), 0, cos(a)) * 5.0, Color(z.color, 1.0) if i else Color(0.35, 0.3, 0.26, 0.1), 0.13, 0.6)
			for m: Shardling in game.monsters:
				if not m.alive or m.boss: continue
				var to: Vector3 = z.pos - m.pos; to.y = 0.0
				if to.length() > z.r: continue
				m.stagger(Vector3.ZERO, 0.2)
				if to.length() > 0.7: m.pos += to.normalized() * minf(9.0 * dt, to.length())
			if z.t <= 0.0:
				fx.explode(z.pos + Vector3.UP * 1.2, 4.0, z.color); fx.scar("crack", z.pos, 3.6, z.color, 1.0); game.sfx("blast"); game.cam.shake(0.45)
				game.blast(z.pos, 4.0, 26.0, z.color, 4.0)
				if h.mods.freeze_well:
					for m: Shardling in game.monsters: if m.alive and not m.boss and m.pos.distance_to(z.pos) < 4.5: m.hold("stasis", 2.6, Color("#8eeaff"))
	return z.t <= 0.0

func _burn(z: Dictionary, dt: float) -> void:
	z.node.scale = Vector3(z.r, 1, z.r); Fx.paint(z.node, z.color, Vector4(1, minf(1.0, z.t * 1.5), 0, 0))
	if randf() < dt * 11.0 * z.r and z.t > 0.3:
		var a := randf() * TAU; var at := Arena.grounded(z.pos + Vector3(cos(a), 0, sin(a)) * z.r * sqrt(randf()) * 0.8)
		game.fx.emit("flame", at + Vector3.UP * 0.25, Vector3.UP * 0.1, z.color, randf_range(0.55, 1.0), 1.0, 1.15)
		if randf() < 0.3: game.fx.emit("ember", at + Vector3.UP * 0.4, Vector3.UP * 1.5, z.color, 0.08, 1.1)
