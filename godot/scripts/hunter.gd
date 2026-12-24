class_name Hunter
extends Node3D
## Movement, stamina, dodge, combos and charged strikes. Values match the web game's config.ts.

signal swung(heavy: bool)
signal stepped
signal dodged
signal charged(level: int)
signal landed_hard
signal tired

const WALK := 5.4
const SPRINT := 8.6
const GRAVITY := -26.0
const DODGE_TIME := 0.56
const CHARGE_LEVELS := [0.55, 1.1, 1.65]

static func _st(grip: Vector3, dir: Vector3, edge: Vector3, twist := 0.0, bend := 0.0, crouch := 0.0, shield := 0.0) -> Dictionary:
	var y := dir.normalized()
	var z := (edge - y * edge.dot(y)).normalized()
	return {grip = grip, q = Quaternion(Basis(y.cross(z), y, z)), twist = twist, bend = bend, crouch = crouch, shield = shield}

static var ST := {
	carry = _st(Vector3(-0.2, 0.3, 0.28), Vector3(-0.3, 0.75, -0.6), Vector3(-1, 0, 0)),
	ready = _st(Vector3(-0.04, 0.2, 0.42), Vector3(0.05, 0.9, 0.35), Vector3(0, -0.35, 0.9), 0, 0, 0.08),
	over_up = _st(Vector3(-0.05, 0.8, 0.04), Vector3(0, 0.35, -1), Vector3(0, 1, 0.35), 0.1, -0.15),
	over_mid = _st(Vector3(-0.02, 0.62, 0.42), Vector3(0, 1, 0.12), Vector3(0, -0.12, 1), 0, 0.05),
	over_down = _st(Vector3(0, -0.02, 0.62), Vector3(0, -0.35, 1), Vector3(0, -1, -0.35), 0, 0.38, 0.24),
	sweep_start = _st(Vector3(-0.42, 0.22, 0.18), Vector3(-1, 0.12, -0.35), Vector3(0.2, 0, 1), 0.65, 0, 0.12),
	sweep_mid = _st(Vector3(0, 0.2, 0.55), Vector3(0, 0.08, 1), Vector3(1, 0, 0), 0, 0, 0.16),
	sweep_end = _st(Vector3(0.38, 0.18, 0.3), Vector3(1, 0.1, -0.1), Vector3(0, 0, -1), -0.65, 0, 0.12),
	rise_start = _st(Vector3(-0.2, -0.2, 0.2), Vector3(-0.3, -0.55, -0.8), Vector3(0, -0.8, 0.55), 0.4, 0.25, 0.3),
	rise_low = _st(Vector3(-0.05, -0.22, 0.52), Vector3(0, -0.85, 0.52), Vector3(0, 0.5, 0.85), 0, 0.2, 0.28),
	rise_mid = _st(Vector3(-0.04, 0.32, 0.58), Vector3(0, 0.3, 1), Vector3(0, 1, -0.3), 0, 0, 0.1),
	rise_end = _st(Vector3(0.02, 0.82, 0.22), Vector3(0.1, 0.7, -0.7), Vector3(0, 0.7, 0.7), 0, -0.2),
	charge = _st(Vector3(-0.16, 0.72, -0.02), Vector3(-0.3, 0.5, -0.85), Vector3(0, 1, 0.3), 0.5, -0.05, 0.16),
	charge_down = _st(Vector3(0, -0.12, 0.72), Vector3(0, -0.5, 1), Vector3(0, -1, -0.5), 0, 0.45, 0.32),
	# Shield: 0 hangs at the side, 1 covers the front, 2 is thrust out.
	guard = _st(Vector3(-0.34, 0.12, 0.12), Vector3(0.05, 0.35, 1), Vector3(0, 1, -0.3), -0.22, 0.05, 0.14, 1.0),
	poke_back = _st(Vector3(-0.38, 0.16, -0.08), Vector3(0.06, 0.03, 1), Vector3(0, 1, 0), 0.4, 0, 0.12, 0.9),
	poke_out = _st(Vector3(-0.02, 0.24, 0.74), Vector3(0, -0.02, 1), Vector3(0, 1, 0), -0.4, 0.1, 0.18, 0.35),
	bash_back = _st(Vector3(-0.36, 0.0, 0.0), Vector3(-0.1, 0.3, 1), Vector3(0, 1, 0), -0.55, -0.05, 0.22, 0.8),
	bash_out = _st(Vector3(-0.42, 0.0, -0.1), Vector3(-0.2, 0.2, 1), Vector3(0, 1, 0), 0.5, 0.18, 0.2, 2.0),
	victory = _st(Vector3(-0.22, 0.95, 0.12), Vector3(-0.1, 1, 0.1), Vector3(0, 0, 1), 0, -0.15),
}
## keys: [time, stance] ("" = the pose the attack started from); lunge: [start, end, metres].
const ATTACKS := {
	overhead = {keys = [[0.0, ""], [0.3, "over_up"], [0.4, "over_mid"], [0.48, "over_down"], [0.76, "over_down"], [0.95, "ready"]], dur = 0.95, active = [0.38, 0.52], lunge = [0.34, 0.5, 1.3], combo = 0.56, next = "sweep"},
	sweep = {keys = [[0.0, ""], [0.22, "sweep_start"], [0.33, "sweep_mid"], [0.42, "sweep_end"], [0.62, "sweep_end"], [0.8, "ready"]], dur = 0.8, active = [0.27, 0.44], lunge = [0.25, 0.42, 0.9], combo = 0.48, next = "rising"},
	rising = {keys = [[0.0, ""], [0.26, "rise_start"], [0.34, "rise_low"], [0.4, "rise_mid"], [0.47, "rise_end"], [0.7, "rise_end"], [0.9, "ready"]], dur = 0.9, active = [0.32, 0.48], lunge = [0.3, 0.46, 1.0], combo = 0.54, next = "overhead"},
	charged = {keys = [[0.0, ""], [0.1, "over_mid"], [0.2, "charge_down"], [0.62, "charge_down"], [0.95, "ready"]], dur = 0.95, active = [0.06, 0.24], lunge = [0.04, 0.2, 1.6], combo = 0.5, next = "sweep"},
	poke = {keys = [[0.0, ""], [0.13, "poke_back"], [0.21, "poke_out"], [0.32, "poke_out"], [0.6, "ready"]], dur = 0.6, active = [0.15, 0.28], lunge = [0.13, 0.25, 0.9], combo = 0.38, next = "poke"},
	bash = {keys = [[0.0, ""], [0.1, "bash_back"], [0.19, "bash_out"], [0.42, "bash_out"], [0.7, "ready"]], dur = 0.7, active = [0.12, 0.28], lunge = [0.1, 0.26, 1.9], combo = 0.44, next = "poke"},
	plunge = {keys = [[0.0, ""], [0.14, "over_up"], [0.3, "over_mid"], [9.0, "over_mid"]], dur = 9.0, active = [0.12, 9.0], lunge = [0.0, 0.0, 0.0], combo = 9.0, next = ""},
}

var rig := HunterRig.new()
var weapon := 0
## Upgrades taken this run; see boons.gd.
var mods := Boons.BASE.duplicate()
## Enemies this swing has already struck, so each is hit once.
var struck := []
var combo_step := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var vy := 0.0
var heading := 0.0
var grounded := true
var state := "move"
var state_t := 0.0
var hp := 150.0
var red := 0.0
var stamina := 100.0
var stamina_delay := 0.0
var exhausted := false
var sprinting := false
var attack_id := ""
var attack_t := 0.0
var swing_open := false
var swing_heavy := false
var swing_level := 0
var charge_t := 0.0
var charge_level := 0
## Shield: force soaked up while blocking, given back by the bash. swing_force is what the current bash carries.
var stored := 0.0
var swing_force := 0.0
var knock := "back"
var _knock_dir := Vector3.ZERO
var _dodge_dir := Vector3.ZERO
var _queued := ""
var _cur := {}
var _from := {}
var _ready_t := 0.0
var _air_iframe := 0.0
var _air_attack := false
var _walk_phase := 0.0
var _last_step := 0

func _ready() -> void:
	add_child(rig)
	reset(Vector3(0, 0, 12), PI)

func reset(p: Vector3, h: float) -> void:
	pos = Arena.grounded(p); vel = Vector3.ZERO; vy = 0.0; heading = h; grounded = true
	hp = mods.max_hp; red = 0.0; stamina = 100.0; exhausted = false
	swing_open = false; _queued = ""; struck = []; combo_step = 0; stored = 0.0
	_cur = ST.carry.duplicate(); _from = _cur.duplicate()
	_set_state("move"); _ready_t = 0.0
	_sync(0.0)
	reset_physics_interpolation()

var arms: Dictionary:
	get: return Weapons.LIST[weapon]

func equip(i: int) -> void:
	weapon = i; rig.equip(i)

func heal(amount: float) -> void: hp = minf(mods.max_hp, hp + amount)

var iframes: bool:
	get:
		if state == "dodge": return state_t > 0.04 and state_t < 0.38
		return state == "faint" or state == "victory" or (state == "air" and (state_t < 0.35 or _air_iframe > 0.0))

var swing_active: bool:
	get: return state == "attack" and swing_open and attack_t >= ATTACKS[attack_id].active[0] and attack_t <= ATTACKS[attack_id].active[1]

var trail_active: bool:
	get: return state == "attack" and attack_t >= ATTACKS[attack_id].active[0] - 0.05 and attack_t <= ATTACKS[attack_id].active[1] + 0.06

var charge_progress: float:
	get: return clampf(charge_t / CHARGE_LEVELS[2], 0.0, 1.0) if state == "charge" else 0.0

func blade() -> PackedVector3Array:
	var x := transform * rig.sword.transform
	return PackedVector3Array([x * Vector3(0, arms.base, 0), x * Vector3(0, arms.tip, 0)])

func _set_state(s: String) -> void:
	_ready_t = 2.2 if s == "move" and (state == "attack" or state == "charge") else (_ready_t if s == "move" else 0.0)
	state = s; state_t = 0.0

func _spend(cost: float) -> bool:
	if stamina < minf(cost, 8.0): return false
	stamina = maxf(0.0, stamina - cost); stamina_delay = 0.55
	return true

func _blend(to: Dictionary, rate: float, dt: float) -> void: _mix(_cur, to, 1.0 - exp(-rate * dt))

func _mix(a: Dictionary, b: Dictionary, k: float) -> void:
	_cur = {grip = a.grip.lerp(b.grip, k), q = a.q.slerp(b.q, k), twist = lerpf(a.twist, b.twist, k), bend = lerpf(a.bend, b.bend, k), crouch = lerpf(a.crouch, b.crouch, k), shield = lerpf(a.shield, b.shield, k)}

func _keys(def: Dictionary) -> void:
	var i := 0
	while i < def.keys.size() - 2 and attack_t >= def.keys[i + 1][0]: i += 1
	var a: Array = def.keys[i]; var b: Array = def.keys[i + 1]
	_mix(ST[a[1]] if a[1] else _from, ST[b[1]] if b[1] else _from, smoothstep(a[0], b[0], attack_t))

func _attack(id: String, level := 0) -> void:
	_from = _cur; attack_id = id; attack_t = 0.0; _queued = ""
	struck = []; combo_step = combo_step + 1 if id in ["sweep", "rising"] else 1
	swing_open = true; swing_level = level; swing_heavy = id in ["charged", "plunge", "bash"]
	_set_state("attack")
	swung.emit(swing_heavy)

## Holding heavy winds up a strike, or raises the shield.
func _charge() -> void:
	if arms.id == "aegis": _queued = ""; swing_open = false; _set_state("guard"); return
	_from = _cur; charge_t = 0.0; charge_level = 0; _queued = ""
	_set_state("charge")

func _dodge(dir: Vector3, sprint: bool) -> void:
	if not _spend(22.0): tired.emit(); return
	_dodge_dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3(sin(heading), 0, cos(heading))
	heading = atan2(_dodge_dir.x, _dodge_dir.z)
	swing_open = false; _queued = ""
	var flat := Vector2(vel.x, vel.z).length()
	if sprint and state == "move" and grounded and flat > SPRINT * 0.75:
		vel = _dodge_dir * maxf(flat, 9.5); vy = 7.2; grounded = false; _air_attack = false; _air_iframe = 0.55
		_set_state("air")
	else: _set_state("dodge")
	dodged.emit()

## Returns true when the hit landed.
func hurt(damage: float, from: Vector3) -> bool:
	if iframes: return false
	hp = maxf(0.0, hp - damage)
	red = 0.0 if hp <= 0.0 else minf(red + damage * 0.5, mods.max_hp - hp)
	swing_open = false; _queued = ""; _from = _cur
	_knock_dir = Vector3(pos.x - from.x, 0, pos.z - from.z)
	_knock_dir = _knock_dir.normalized() if _knock_dir.length_squared() > 1e-4 else -Vector3(sin(heading), 0, cos(heading))
	_set_state("faint" if hp <= 0.0 else "hit")
	return true

func celebrate() -> void: _set_state("victory")

func _turn(dir: Vector3, rate: float, dt: float) -> void:
	heading = lerp_angle(heading, atan2(dir.x, dir.z), 1.0 - exp(-rate * dt))

## input: {dir: Vector3 world-space, aim: Vector3 toward the enemy to face or zero, sprint, attack, heavy, heavy_held, dodge}
func step(dt: float, input: Dictionary) -> void:
	state_t += dt
	sprinting = false
	var dir: Vector3 = input.dir
	match state:
		"move": _step_move(dt, input)
		"attack": _step_attack(dt, input)
		"charge": _step_charge(dt, input)
		"guard": _step_guard(dt, input)
		"dodge":
			var k := state_t / DODGE_TIME
			vel = _dodge_dir * 10.5 * (1.0 if k < 0.7 else maxf(0.0, 1.0 - (k - 0.7) / 0.3))
			_blend(ST.carry, 14, dt)
			if state_t >= DODGE_TIME: _set_state("move")
		"hit":
			vel = _knock_dir * 7.0 * maxf(0.0, 1.0 - state_t / 0.5)
			_blend(ST.carry, 10, dt)
			if state_t >= 0.75: _set_state("move")
		"air":
			_air_iframe = maxf(0.0, _air_iframe - dt)
			_blend(ST.ready, 8, dt)
			vel = vel * exp(-0.8 * dt) + dir * dt * 6.0
			if input.attack and not _air_attack and state_t > 0.1:
				_air_attack = true; vy = minf(vy, 2.0); _attack("plunge")
			elif grounded: _set_state("move")
		"faint": vel *= exp(-6.0 * dt); _blend(ST.carry, 6, dt)
		"victory": vel *= exp(-8.0 * dt); _blend(ST.victory, 5, dt)

	if not sprinting and state not in ["charge", "guard"]:
		if stamina_delay > 0.0: stamina_delay = maxf(0.0, stamina_delay - dt)
		else: stamina = minf(100.0, stamina + 28.0 * mods.regen * (1.0 if state == "move" else 0.5) * dt)
	if stamina <= 0.5: exhausted = true
	elif stamina > 30.0: exhausted = false
	if red > 0.0 and hp > 0.0:
		var g := minf(red, 3.2 * dt); hp = minf(mods.max_hp, hp + g); red -= g
	_integrate(dt)
	_sync(dt)

func _step_move(dt: float, input: Dictionary) -> void:
	var dir: Vector3 = input.dir
	var speed := WALK
	if input.sprint and dir.length() > 0.1 and not exhausted and stamina > 0.0:
		speed = SPRINT; sprinting = true; _ready_t = 0.0
		stamina = maxf(0.0, stamina - 15.0 * dt); stamina_delay = 0.55
	if Arena.WATER_LEVEL - Arena.height(pos.x, pos.z) > 0.35: speed *= 0.7
	_ready_t = maxf(0.0, _ready_t - dt)
	if _ready_t > 0.0: speed = minf(speed, WALK * 0.8)
	vel = vel.lerp(dir * speed, 1.0 - exp(-11.0 * dt))
	if dir.length() > 0.05: _turn(dir, 11.0, dt)
	if _ready_t > 0.0: _blend(ST.ready, 8, dt)
	else: _blend(ST.carry, 5, dt)
	if input.dodge: _dodge(dir, input.sprint)
	elif input.heavy: _charge()
	elif input.attack: _attack(arms.get("opener", "overhead"))

func _step_attack(dt: float, input: Dictionary) -> void:
	var def: Dictionary = ATTACKS[attack_id]
	var pace: float = arms.speed * mods.attack_speed if attack_id != "plunge" else 1.0
	attack_t += dt * pace
	_keys(def)
	if input.attack: _queued = "attack"
	if input.heavy: _queued = "heavy"
	if input.dodge: _queued = "dodge"
	if attack_id == "plunge":
		if grounded:
			swing_open = false; attack_id = "overhead"; attack_t = 0.5; _from = _cur
			landed_hard.emit()
		return
	# Dodging breaks out of the wind-up and the recovery, never out of the blow itself.
	if input.dodge and (attack_t < def.active[0] * 0.8 or attack_t > def.active[1]):
		_dodge(input.dir, input.sprint)
		return
	# A shield can always come up, except in the middle of the blow.
	if input.heavy and arms.id == "aegis" and (attack_t < def.active[0] or attack_t > def.active[1]): _charge(); return
	var face: Vector3 = input.get("aim", Vector3.ZERO)
	if face == Vector3.ZERO: face = input.dir
	if attack_t < def.active[0] and face.length_squared() > 0.01: _turn(face, 16.0 * pace, dt)
	var l: Array = def.lunge
	vel = Vector3(sin(heading), 0, cos(heading)) * (l[2] / (l[1] - l[0]) * pace * arms.lunge if attack_t > l[0] and attack_t < l[1] else 0.0)
	if attack_t > def.active[1]: swing_open = false
	if attack_t >= def.combo and _queued:
		var q := _queued
		_queued = ""
		match q:
			"dodge": _dodge(input.dir, input.sprint)
			"heavy": _charge()
			_: _attack(def.next)
	elif attack_t >= def.dur: _set_state("move")

func _step_charge(dt: float, input: Dictionary) -> void:
	charge_t += dt * mods.attack_speed
	_blend(ST.charge, 9, dt)
	# Creep forward while charging so the strike can be lined up.
	vel = vel.lerp(input.dir * WALK * 0.3, 1.0 - exp(-10.0 * dt))
	var face: Vector3 = input.get("aim", Vector3.ZERO)
	if face == Vector3.ZERO: face = input.dir
	if face.length_squared() > 0.01: _turn(face, 7.0, dt)
	var lvl := 0
	for t: float in CHARGE_LEVELS: if charge_t >= t: lvl += 1
	if lvl > charge_level: charge_level = lvl; charged.emit(lvl)
	if input.dodge: _dodge(input.dir, input.sprint)
	elif not input.heavy_held or charge_t > 2.4: _attack("charged", charge_level)

func _step_guard(dt: float, input: Dictionary) -> void:
	_blend(ST.guard, 26, dt)
	vel = vel.lerp(input.dir * WALK * 0.5, 1.0 - exp(-12.0 * dt))
	var face: Vector3 = input.get("aim", Vector3.ZERO)
	if face == Vector3.ZERO: face = input.dir
	if face.length_squared() > 0.01: _turn(face, 12.0, dt)
	if input.dodge: _dodge(input.dir, input.sprint)
	elif not input.heavy_held and state_t > 0.12: swing_force = stored; stored = 0.0; _attack("bash")

func _integrate(dt: float) -> void:
	pos.x += vel.x * dt; pos.z += vel.z * dt
	pos = Arena.resolve(pos, 0.45)
	var ground := Arena.height(pos.x, pos.z)
	if not grounded or pos.y > ground + 0.35:
		vy += GRAVITY * (1.6 if state == "attack" and attack_id == "plunge" else 1.0) * dt
		pos.y += vy * dt
		grounded = pos.y <= ground
		if grounded: pos.y = ground; vy = 0.0
	else: pos.y = ground; vy = 0.0
	var sp := Vector2(vel.x, vel.z).length()
	if grounded and state in ["move", "guard"] and sp > 0.5:
		_walk_phase += dt * (5.0 + sp * 1.05)
		if int(_walk_phase / PI) != _last_step: _last_step = int(_walk_phase / PI); stepped.emit()

func _sync(dt: float) -> void:
	transform = Transform3D(Basis(Vector3.UP, heading), pos)
	if rig.skel == null: return
	var glow := 0.5 + charge_level * 1.1 if state == "charge" else (1.6 if swing_open and swing_heavy else 0.3)
	rig.update(dt, state, state_t, Vector2(vel.x, vel.z).length() if state in ["move", "guard"] else 0.0, knock, clampf(state_t / DODGE_TIME, 0, 1), _cur, glow)
