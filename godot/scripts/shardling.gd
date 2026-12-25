class_name Shardling
extends Node3D
## Every enemy. States: free, windup, strike, stagger, stasis, held, thrown, tethered, stunned, dazed, fuse, dead.
## An attack is always announced: the body coils and a mark spreads on the ground before anything can hurt.

signal struck(from: Shardling, damage: float)
signal shot(from: Shardling, dir: Vector3)
signal slam(from: Shardling)
signal burst(from: Shardling)
signal roared(from: Shardling)
signal cast(from: Shardling, move: String)
signal stomped(from: Shardling)

const KINDS := {
	moss = {name = "Mossling", scene = "mossback", color = "#91d36a", height = 0.95, speed = 2.7, hp = 84.0, near = 1.7, far = 2.8, windup = 0.55, dash = 10.5, dash_t = 0.28, damage = 12.0, rest = 1.4, score = 90},
	cinder = {name = "Cinderbit", scene = "ashwing", color = "#ff7a45", height = 0.82, speed = 4.1, hp = 60.0, near = 4.5, far = 7.5, windup = 0.65, dash = 18.0, dash_t = 0.48, damage = 14.0, rest = 1.8, score = 120},
	tide = {name = "Tidebit", scene = "tidehorn", color = "#5fd4ff", height = 1.1, speed = 2.5, hp = 72.0, near = 8.0, far = 15.0, windup = 0.8, dash = 0.0, dash_t = 0.2, damage = 11.0, rest = 2.0, score = 130},
	boss = {name = "Elder Mossback", scene = "boss", color = "#b98cff", height = 4.2, speed = 2.3, hp = 2300.0, near = 4.0, far = 60.0, windup = 1.05, dash = 15.0, dash_t = 1.15, damage = 24.0, rest = 1.2, score = 3000, boss = true, brood = ["moss", "moss", "moss"], title = "ELDER MOSSBACK", note = "Lure its charge into the boulders"},
	fireboss = {name = "Elder Cinderwing", scene = "ashwing", color = "#ff7a45", height = 3.7, speed = 3.3, hp = 1050.0, near = 4.0, far = 60.0, windup = 0.95, dash = 18.0, dash_t = 1.0, damage = 16.0, rest = 1.8, score = 1800, boss = true, brood = ["cinder", "cinder"], title = "ELDER CINDERWING", note = "Its flames turn blades aside. Lure it into the lake"},
	tideboss = {name = "Elder Tidehorn", scene = "tidehorn", color = "#5fd4ff", height = 3.6, speed = 2.6, hp = 1500.0, near = 8.0, far = 60.0, windup = 1.0, dash = 0.0, dash_t = 0.2, damage = 16.0, rest = 1.9, score = 2400, boss = true, brood = ["tide", "moss"], title = "ELDER TIDEHORN", note = "Freeze its water shell, then strike"},
}

## How each model is built, for the shader that moves its legs, tail and head. All in units of its own height.
const BUILD := {
	mossback = {split = -0.12, tail = -0.38, neck = 0.25}, boss = {split = -0.12, tail = -0.38, neck = 0.25},
	ashwing = {split = 0.15, tail = -0.22, neck = 0.3}, tidehorn = {six_legs = true, tail = -0.45, neck = 0.4},
}

## Kept for the whole session: otherwise the models leave memory between waves and are read from disk again mid-fight.
static var _scenes := {}

var kind := "moss"
var spec: Dictionary
var elite := false
var height := 0.95
var radius := 0.45
var pos := Vector3.ZERO
var velocity := Vector3.ZERO
var state := "free"
var state_t := 0.0
var hp := 1.0
var max_hp := 1.0
var cooldown := 1.4
var move := ""           # boss: slam, charge, volley, meteor, tide or geyser
## The fire and water elders are guarded until the right trick strips the ward; it returns after a while.
var ward := false
var ward_frozen := false
var ward_hp := 0.0
var ward_t := 0.0
var phase := 0           # boss: how many summons have happened
var hurt_t := 0.0        # drives the hit flash and the health bar
var burning := 0.0
var _steady := 0.0       # after a daze: seconds until it can be dazed again
var _dir := Vector3.BACK
var _bob := randf() * TAU
var _phase := randf() * TAU
var _body := Node3D.new()
var _pose := Vector3.ONE
var _tilt := 0.0
var _lift := 0.0
var _landed := false
var _ring: MeshInstance3D
var _ring_color := Color.WHITE
var _mark: MeshInstance3D
var _shade: MeshInstance3D
var _model: MeshInstance3D
var _ice: Node3D
var _color := Color.WHITE
## What the shader shows: walking, rearing up, lunging, frost, the glow of a coming blow, and fading away.
var _walk := randf() * TAU
var _speed := 0.0
var _rear := 0.0
var _lunge := 0.0
var _frost := 0.0
var _heat := 0.0
var _fade := 0.0
var _was := Vector3.ZERO
var _feet := 0
var _glow := MeshInstance3D.new()
var _glow_mat := StandardMaterial3D.new()
var _shell: MeshInstance3D

var alive: bool:
	get: return state != "dead" and state != "fuse"
var aim: Vector3:
	get: return pos + Vector3(0, minf(height * 0.55, 1.7) + _lift, 0)
var boss: bool:
	get: return spec.get("boss", false)
## True while an attack is on its way, for the threat arrows and the attack limit.
var threatening: bool:
	get: return state == "windup" or state == "strike"

func _init(k: String, at: Vector3, toughness := 1.0, is_elite := false) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	kind = k; spec = KINDS[k]; elite = is_elite
	height = spec.height * (1.55 if elite else 1.0)
	radius = height * 0.45
	max_hp = spec.hp * toughness * (2.6 if elite else 1.0); hp = max_hp
	pos = Arena.grounded(at); position = pos
	cooldown = 0.7 + randf() * 1.1
	add_child(_body)
	if not _scenes.has(spec.scene): _scenes[spec.scene] = load("res://baked/%s.scn" % spec.scene)
	var mesh: Node3D = _scenes[spec.scene].instantiate()
	mesh.scale = Vector3.ONE * height
	_body.add_child(mesh); _model = mesh.get_node("Body"); _was = pos
	var c := Color("#c79bff") if elite else Color(spec.color)
	_color = c; _model.material_override = _hide(false)
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; _glow_mat.albedo_color = Color(c, 0.55)
	# A shard crystal on the back tells the kinds apart from a distance.
	var gem := SphereMesh.new(); gem.radius = height * 0.13; gem.height = height * 0.5; gem.radial_segments = 4; gem.rings = 1; gem.material = _glow_mat
	_glow.mesh = gem; _glow.position = Vector3(0, height * 1.02, 0); _body.add_child(_glow)
	_ring = Fx.piece("disc", Fx.ground("sigil")); _ring.scale = Vector3.ONE * (radius + 0.35); _ring.visible = false; add_child(_ring)
	# Thin legs cast almost no shadow of their own, so this one keeps the feet on the ground.
	_shade = Fx.piece("disc", Fx.ground("shade")); _shade.scale = Vector3(height * 0.42, 1, height * 0.72); add_child(_shade); Fx.paint(_shade, Color.BLACK, Vector4(0, 1, 0, 0))
	_mark = Fx.piece("disc", Fx.ground("warn")); _mark.visible = false; add_child(_mark)
	if kind in ["fireboss", "tideboss"]:
		_shell = Fx.piece("ball", Fx.material("fx_orb", {mode = 2}))
		_shell.scale = Vector3(0.65, 0.62, 0.84) * height; _shell.position.y = height * 0.5; _body.add_child(_shell)
		raise_ward()
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The living hide, or the one that burns away.
func _hide(fading: bool) -> ShaderMaterial:
	var old: StandardMaterial3D = _model.mesh.surface_get_material(0)
	var p: Dictionary = {hide = old.albedo_texture, glow = old.emission, unit = _model.scale.x}
	p.merge(BUILD[spec.scene])
	return Fx.material("beast_fade" if fading else "beast", p)

func _enter(s: String, t := 0.0) -> void:
	if state == "thrown" and s != "thrown" and Fx.I: Fx.I.untail(self)
	if state == "stasis" and s != "stasis": _thaw()
	if s == "dead" and Fx.I: _perish()
	state = s; state_t = t
	_mark.visible = s == "windup"; _ring.visible = s in ["stasis", "held", "stunned", "dazed"]
	if s != "strike": _landed = false

## Returns true when this blow finished it.
func damage(amount: float) -> bool:
	if not alive: return false
	hp = maxf(0.0, hp - amount); hurt_t = 1.0
	if hp <= 0.0:
		velocity = Vector3.ZERO
		if kind == "cinder": _enter("fuse", 0.55)
		else: _enter("dead")
		return true
	return false

func raise_ward() -> void:
	ward = true; ward_frozen = false; ward_hp = 520.0; _shell.visible = true
	Fx.paint(_shell, Color(1.0, 0.36, 0.1) if kind == "fireboss" else Color(0.2, 0.6, 1.0), Vector4(1, 0, 0, 0))

func freeze_ward() -> void:
	ward_frozen = true; Fx.paint(_shell, Color(0.5, 0.8, 1.0), Vector4(1, 1, 0, 0))

func drop_ward() -> void:
	ward = false; ward_frozen = false; ward_t = 15.0; _shell.visible = false; stun(3.8)

func stun(seconds: float) -> void:
	velocity = Vector3.ZERO; _enter("stunned", seconds); _ring_color = Color("#ffe27a"); _ring.position.y = height * 1.12

## Left reeling by a blow: whatever it was doing stops. Then it keeps its feet for a while, so it cannot be locked down.
func daze(seconds: float) -> bool:
	if boss or not alive or _steady > 0.0 or state not in ["free", "windup", "strike", "stagger"]: return false
	_steady = seconds + 1.8; velocity *= 0.5; _enter("dazed", seconds); cooldown = maxf(cooldown, 0.6)
	_ring_color = Color("#ffe27a"); _ring.position.y = height * 1.12
	return true

## Knock it back. A light knock never stops an attack that has begun; only a strong one (half a second or more) does.
func stagger(push: Vector3, seconds: float) -> void:
	if boss or not alive or state in ["held", "thrown"]: return
	velocity = push / (1.8 if elite else 1.0)
	if state == "dazed" and seconds <= state_t: velocity *= 0.4; return
	if threatening and (seconds < 0.5 and seconds > 0.25 or elite and seconds < 0.6): velocity = Vector3.ZERO; return
	_enter("stagger", seconds); cooldown = maxf(cooldown, 0.7 if seconds >= 0.5 else 0.15)

func hold(new_state: String, seconds: float, color: Color) -> void:
	_enter(new_state, seconds); velocity = Vector3.ZERO
	_ring_color = color
	_ring.position.y = 0.35 if new_state == "held" else 0.12
	if new_state == "stasis": _encase()
	cooldown = maxf(cooldown, 1.2)

func release(push := Vector3.ZERO) -> void:
	velocity = push
	if push.length() > 4.0:
		_enter("thrown", 0.7)
		if Fx.I: Fx.I.tail(self, Color("#ffcf6b"), 0.4, 0.3)
	else: _enter("free")
	cooldown = maxf(cooldown, 1.2)

## Where the ground mark points: the strike that is coming.
func _show_mark(k: float) -> void:
	var c := Color("#ff3b4e") if k > 0.7 else Color("#ff9a3c")
	Fx.paint(_mark, c, Vector4(k, 0.55 + 0.45 * k, 0, 0))
	if boss and move != "charge" or spec.dash <= 0.0:
		_mark.material_override = Fx.ground("warn"); _mark.position = Vector3(0, 0.12, 0); _mark.scale = Vector3(1, 1, 1) * (radius + (2.6 if boss else 0.5)); _mark.rotation = Vector3.ZERO
	else:
		var reach: float = spec.dash * spec.dash_t
		_mark.material_override = Fx.ground("dash")
		_mark.position = Vector3(0, 0.12, reach * 0.5); _mark.scale = Vector3(radius + 0.25, 1, reach * 0.5 + radius)

## `may_attack` is the game's limit on how many enemies attack at once.
func step(dt: float, player: Vector3, time: float, may_attack: bool) -> void:
	if state == "dead": return
	state_t = maxf(0.0, state_t - dt); cooldown = maxf(0.0, cooldown - dt); hurt_t = maxf(0.0, hurt_t - dt * 0.35); _steady = maxf(0.0, _steady - dt)
	if boss and not ward and ward_t > 0.0 and state != "stunned":
		ward_t -= dt
		if ward_t <= 0.0 and not Arena.in_lake(pos): raise_ward()
		elif ward_t <= 0.0: ward_t = 1.0
	_bob += dt * (9.0 if state == "free" else 2.5)
	var to := player - pos; to.y = 0.0
	var dist := to.length()
	to = to / dist if dist > 0.01 else Vector3.BACK
	var pose := Vector3(1.0 + sin(_bob) * 0.03, 1.0 - sin(_bob) * 0.05, 1.0)
	var tilt := 0.0; var lift := 0.0
	var gap := dist - (radius if boss else 0.0)
	match state:
		"stasis", "stunned", "dazed", "stagger":
			pos += velocity * dt; velocity *= exp(-6.0 * dt)
			if state == "stasis": pose = _pose
			elif state == "stunned": tilt = sin(_bob * 2.0) * 0.08; pose = Vector3(1.06, 0.88, 1.0)
			elif state == "dazed": tilt = -0.1 + sin(_bob * 3.0) * 0.12; pose = Vector3(1.05, 0.86, 1.0)
			else: tilt = -0.25
			if state_t <= 0.0: _enter("free")
		"held": lift = 1.1 + sin(_bob * 0.8 + _phase) * 0.12; rotation.y += dt * 2.7
		"tethered": pose = Vector3(0.9, 0.9, 1.2)
		"thrown":
			pos += velocity * dt; velocity *= exp(-1.2 * dt); lift = 0.9 * state_t / 0.7; rotation.y += dt * 14.0
			if state_t <= 0.0: _enter("stagger", 0.5)
		"fuse":
			pose = Vector3.ONE * (1.0 + (0.55 - state_t) * 0.8); _glow_mat.albedo_color = Color(1, 0.9, 0.6, 1)
			if state_t <= 0.0: _enter("dead"); _fade = 1.0; visible = false; burst.emit(self)
		"windup":
			var total := _windup()
			var k := 1.0 - state_t / total
			# Track the player for most of the wind-up, then commit so a late dodge works.
			if k < 0.72: _dir = to; rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-12.0 * dt))
			_show_mark(k)
			pose = Vector3(1.0 + 0.14 * k, 1.0 - 0.24 * k, 1.0 - 0.1 * k); tilt = -0.18 * k
			if boss and move == "slam": pose = Vector3(1.0, 1.0 + 0.05 * k, 1.0); tilt = -0.08 * k
			if state_t <= 0.0: _release_attack()
		"strike":
			pose = Vector3(0.9, 1.05, 1.2); tilt = 0.12
			var was: Vector3 = pos + _dir * spec.dash * dt
			pos = was
			if not _landed and gap < (0.6 if boss else radius + 0.65): _landed = true; struck.emit(self, spec.damage)
			var free_pos := Arena.resolve(pos, radius)
			# A boss that charges into rock knocks itself silly.
			if boss and free_pos.distance_to(was) > 0.12 and state_t < spec.dash_t - 0.1:
				pos = free_pos; stun(3.4); slam.emit(self)
			elif state_t <= 0.0: _enter("free")
		"free":
			if velocity.length_squared() > 0.05: pos += velocity * dt; velocity *= exp(-4.8 * dt)
			var side := Vector3(-to.z, 0, to.x)
			var pace: float = spec.speed * (1.0 + 0.35 * phase if boss else 1.0)
			var weave := sin(time * 1.2 + _phase)
			if gap > spec.far * 0.9 if not boss else gap > spec.near: pos += (to + side * weave * 0.35).normalized() * pace * dt
			elif gap < spec.near * 0.75 and not boss: pos -= to * pace * 0.7 * dt; pos += side * signf(weave) * pace * 0.4 * dt
			elif not boss: pos += side * signf(sin(time * 0.7 + _phase)) * pace * 0.45 * dt
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 1.0 - exp(-(3.0 if boss else 9.0) * dt))
			if cooldown <= 0.0 and may_attack and gap < spec.far:
				if boss: move = _choose(gap)
				_dir = to; _enter("windup", _windup()); _show_mark(0.0)
				if boss: roared.emit(self)
	if state not in ["held", "tethered"]:
		var r := Vector2(pos.x, pos.z).length()
		if r > Arena.ARENA_RADIUS * 0.8: pos *= Arena.ARENA_RADIUS * 0.8 / r
		pos = Arena.resolve(pos, minf(radius, 1.4))
	pos.y = Arena.height(pos.x, pos.z)
	_lift = lerpf(_lift, lift, 1.0 - exp(-14.0 * dt)); position = pos
	_pose = _pose.lerp(pose, 1.0 - exp(-18.0 * dt)); _tilt = lerpf(_tilt, tilt, 1.0 - exp(-16.0 * dt))
	_body.scale = _pose * (1.0 + maxf(0.0, hurt_t - 0.93) * 1.6); _body.rotation.x = _tilt; _body.position.y = _lift
	_speed = lerpf(_speed, minf(Vector2(pos.x - _was.x, pos.z - _was.z).length() * 60.0, 20.0) if state in ["free", "strike", "tethered"] else 0.0, 0.25); _was = pos

# ── looks only; nothing below changes the fight ────────────────────────

var mouth: Vector3:
	get: return pos + Basis(Vector3.UP, rotation.y) * Vector3(0, height * 0.62 + _lift, height * 0.62)

## Frozen: crystals grow around it, and burst when it is freed.
func _encase() -> void:
	if Fx.I == null or DisplayServer.get_name() == "headless": return
	if _ice == null:
		_ice = Node3D.new(); add_child(_ice)
		for i in 7:
			var c := Fx.piece("crystal", Fx.material("fx_ice")); var a := i * TAU / 7.0 + randf() * 0.5; var h := height * randf_range(0.55, 1.15)
			c.scale = Vector3(height * 0.42, h, height * 0.42); c.position = Vector3(cos(a) * radius * 0.95, h * 0.4, sin(a) * radius * 1.15); c.rotation = Vector3(sin(a) * 0.35, a, -cos(a) * 0.35)
			Fx.paint(c, Color(0.55, 0.85, 1.0), Vector4(0.75, 0.2, 0, 0)); _ice.add_child(c)
	_ice.show(); _ice.scale = Vector3(1, 0.05, 1); create_tween().tween_property(_ice, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.I.scar("frost", pos, radius + 1.0, Color.WHITE, 0.0, 5.0)

func _thaw() -> void:
	if _ice == null or not _ice.visible: return
	_ice.hide(); Fx.I.spray("ice", aim, 14, Color(0.8, 0.94, 1.0, 0.25), {speed = 5.0, size = 0.16 * maxf(1.0, height), life = 0.9, up = 3.0, spread = radius})

func _perish() -> void:
	_fade = 0.0; _model.material_override = _hide(true); _glow.hide(); _shade.hide()
	if _shell: _shell.hide()
	Fx.I.spray("shard", aim, 40 if boss else 12, Color(_color, 0.8), {speed = 5.0 + height, size = 0.13 * maxf(1.0, height * 0.7), life = 1.1, up = 3.5, spread = radius})

func _process(dt: float) -> void:
	if Fx.I == null: return
	var t := Time.get_ticks_msec() * 0.001; var fx := Fx.I
	if state == "dead":
		if not visible: return
		_fade += dt / (2.6 if boss else 1.0)
		_model.set_instance_shader_parameter("skin", Vector4(0, _frost, _fade, _phase)); _model.set_instance_shader_parameter("aura", Color(_color, 1.0))
		_body.rotation.z = lerpf(_body.rotation.z, 0.35, 1.0 - exp(-3.0 * dt)); _body.position.y = -0.12 * height * _fade
		if randf() < dt * (150.0 if boss else 45.0): fx.emit("ember", aim + Vector3(randf_range(-1, 1), randf_range(-0.9, 1.1), randf_range(-1, 1)) * radius, Vector3.UP * 1.6, _color, 0.1 * maxf(1.0, height * 0.6), 1.3)
		if _fade >= 1.0: visible = false
		return
	var calm := 1.0 - exp(-10.0 * dt); var coil := 1.0 - state_t / _windup() if state == "windup" else 0.0
	_walk += _speed * dt * PI / (0.5 * height) * (0.0 if state == "stasis" else 1.0)
	_rear = lerpf(_rear, coil * (1.0 if boss and move == "slam" else 0.45) if state == "windup" else -0.12 if state == "strike" else 0.35 if state in ["held", "tethered"] else 0.0, calm)
	_lunge = lerpf(_lunge, -0.5 * coil if state == "windup" else 1.0 if state == "strike" else 0.0, 1.0 - exp(-18.0 * dt))
	_frost = move_toward(_frost, 1.0 if state == "stasis" else 0.0, dt * (6.0 if state == "stasis" else 1.2)); _heat = lerpf(_heat, coil, calm)
	_model.set_instance_shader_parameter("gait", Vector4(_walk, clampf(_speed / (height * 1.4), 0.0, 1.0), _rear, _lunge))
	_model.set_instance_shader_parameter("skin", Vector4(maxf(0.0, hurt_t - 0.9) * 9.0, _frost, 0, _phase))
	var warn := _color.lerp(Color("#ff4030"), 0.6 if not elite else 0.3)
	_model.set_instance_shader_parameter("aura", Color(warn, 0.1 + _heat * 0.8) if _heat > 0.02 else Color(_color, 0.45 if elite else 0.05))
	Fx.paint(_shade, Color.BLACK, Vector4(0, clampf(1.0 - _lift, 0.25, 1.0), 0, 0))
	_glow.rotation.y = t * 1.6; _glow_mat.albedo_color.a = 0.55 + 0.4 * _heat
	if _ring.visible: Fx.paint(_ring, _ring_color, Vector4(1, 0.9, t * 2.0, 0))
	_body.rotation.z = lerpf(_body.rotation.z, sin(t * 7.0 + _phase) * 0.16 if state == "dazed" else 0.0, calm)
	if state in ["dazed", "stunned"]:
		# Stars circle its head.
		for i in 3:
			if randf() < dt * 30.0: var a := t * 6.0 + i * TAU / 3.0; fx.emit("ember", pos + Vector3(cos(a) * radius, height * 1.12 + _lift, sin(a) * radius), Vector3.ZERO, Color("#ffe27a"), 0.11 * maxf(1.0, height * 0.6), 0.3)
	if state == "held" and randf() < dt * 40.0: fx.emit("stone", pos + Vector3(randf_range(-1, 1), 0.1, randf_range(-1, 1)), Vector3(0, 8.0, 0), Color(0.45, 0.4, 0.34, 0.0), 0.1, 0.7)
	if state == "windup" and (spec.dash <= 0.0 or move in ["volley", "meteor", "tide", "geyser"]):
		# Power gathers at the mouth: a swelling light that draws sparks in.
		fx.emit("glow", mouth, Vector3.ZERO, Color(_color, 0.5), (0.4 + 0.9 * coil) * maxf(1.0, height * 0.55), 0.09)
		var off := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * (0.7 + height * 0.35)
		if randf() < dt * 70.0: fx.emit("ember", mouth + off, -off * 3.2, _color, 0.12 * maxf(1.0, height * 0.5), 0.3)
	if state == "strike" and randf() < dt * 55.0:
		if spec.scene == "ashwing": fx.emit("flame", aim + Vector3(randfn(0, 0.3), -0.1, randfn(0, 0.3)) * radius, Vector3.UP, _color, 0.5 * maxf(1.0, height * 0.6), 0.45, 1.3)
		fx.dust(pos, 1, 0.45 * maxf(1.0, height * 0.6))
	if kind == "fireboss" and ward and randf() < dt * 34.0:
		var o := Basis(Vector3.UP, rotation.y) * Vector3(randf_range(-0.22, 0.22), randf_range(0.35, 0.75), randf_range(-0.5, 0.5)) * height
		fx.emit("flame", pos + o, Vector3.UP * 1.5, Color("#ff6a24"), randf_range(0.8, 1.5), 0.6, 1.3)
	elif spec.scene == "ashwing" and randf() < dt * 5.0: fx.emit("ember", aim, Vector3(randfn(0, 0.5), 1.0, randfn(0, 0.5)), _color, 0.07 * maxf(1.0, height * 0.6), 1.1)
	elif kind == "tideboss" and ward and not ward_frozen and randf() < dt * 14.0: fx.emit("spark", aim + Vector3(randfn(0, 1), 1.0, randfn(0, 1)) * radius * 0.8, Vector3.DOWN, Color(0.75, 0.93, 1.0), 0.07, 0.6)
	var step := int(_walk / PI)
	if step != _feet and _speed > 0.8:
		_feet = step
		if boss: fx.dust(pos + Basis(Vector3.UP, rotation.y) * Vector3(radius * (0.5 if step % 2 else -0.5), 0, radius * 0.6), 4, 0.9); stomped.emit(self)

func _windup() -> float: return spec.windup * ((0.8 if phase >= 1 else 1.0) if boss else 1.0)

func _choose(gap: float) -> String:
	if kind == "fireboss": return "slam" if gap < 4.0 and randf() < 0.55 else "charge" if randf() < 0.58 else "meteor"
	if kind == "tideboss": return ["volley", "volley", "tide", "geyser"].pick_random() if gap > 5.0 else "tide" if randf() < 0.6 else "geyser"
	if gap < 4.5: return "slam" if randf() < 0.75 else "volley"
	return "charge" if randf() < 0.6 else "volley" if randf() < 0.7 else "slam"

func _release_attack() -> void:
	cooldown = spec.rest * randf_range(0.8, 1.3) * (0.7 if boss and phase >= 2 else 1.0)
	if boss and move == "slam": slam.emit(self); _tilt = 0.25; _enter("free")
	elif boss and move in ["meteor", "tide", "geyser"]: cast.emit(self, move); _tilt = 0.2; _enter("free")
	elif boss and move == "volley":
		for i in range(-2, 3): shot.emit(self, _dir.rotated(Vector3.UP, i * 0.2))
		_enter("free")
	elif spec.dash <= 0.0: shot.emit(self, _dir); velocity = -_dir * 3.0; _enter("free")
	else: _enter("strike", spec.dash_t)
