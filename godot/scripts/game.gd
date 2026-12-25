extends Node3D
## The run: waves, upgrades between them, a boss, then optional endless waves. Owns damage, scoring and input.

const CENTER := Vector3(0, 0, -8)
const START := Vector3(0, 0, 12)
const WAVES := 9
const KEYS := {
	left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT], up = [KEY_W, KEY_UP], down = [KEY_S, KEY_DOWN],
	attack = [KEY_J], heavy = [KEY_K], dodge = [KEY_SPACE], sprint = [KEY_SHIFT], lock = [KEY_TAB, KEY_C], pause = [KEY_ESCAPE, KEY_P],
	cable = [KEY_E], stasis = [KEY_R], kinetic = [KEY_F], well = [KEY_G], echo = [KEY_Q], storm = [KEY_X], blink = [KEY_V], icewall = [KEY_T],
	weapon1 = [KEY_1], weapon2 = [KEY_2], weapon3 = [KEY_3], weapon4 = [KEY_4], weapon5 = [KEY_5], weapon6 = [KEY_6], weapon_next = [], weapon_prev = [],
}
const PAD := {attack = JOY_BUTTON_X, heavy = JOY_BUTTON_Y, dodge = JOY_BUTTON_A, sprint = JOY_BUTTON_LEFT_SHOULDER, cable = JOY_BUTTON_RIGHT_SHOULDER, kinetic = JOY_BUTTON_B, stasis = JOY_BUTTON_DPAD_UP, well = JOY_BUTTON_DPAD_DOWN, storm = JOY_BUTTON_LEFT_STICK, icewall = JOY_BUTTON_BACK, lock = JOY_BUTTON_RIGHT_STICK, pause = JOY_BUTTON_START, weapon_next = JOY_BUTTON_DPAD_RIGHT, weapon_prev = JOY_BUTTON_DPAD_LEFT}
const MOUSE := {attack = MOUSE_BUTTON_LEFT, heavy = MOUSE_BUTTON_RIGHT, cable = MOUSE_BUTTON_MIDDLE, weapon_next = MOUSE_BUTTON_WHEEL_DOWN, weapon_prev = MOUSE_BUTTON_WHEEL_UP}
## Enemies per wave: [kind, count, elites among them].
const LINEUP := [
	[["moss", 4, 0]],
	[["moss", 4, 0], ["cinder", 2, 0]],
	[["fireboss", 1, 0], ["cinder", 2, 0]],
	[["moss", 3, 0], ["cinder", 2, 0], ["tide", 2, 0]],
	[["cinder", 5, 0], ["tide", 2, 0], ["moss", 2, 1]],
	[["tideboss", 1, 0], ["tide", 1, 0], ["moss", 1, 0]],
	[["moss", 5, 1], ["cinder", 3, 1], ["tide", 3, 0]],
	[["moss", 4, 2], ["cinder", 4, 1], ["tide", 3, 1]],
	[["boss", 1, 0], ["moss", 2, 0]],
]
const FLOW := 1.4

var hunter := Hunter.new()
var cam := HuntCamera.new()
var fx := Fx.new()
var hud := Hud.new()
var shots := Shots.new()
var powers := Powers.new()
var mode := "title"      # title, playing, boon, paused, ended
var monsters: Array[Shardling] = []
var locked: Shardling
## With a ranged weapon: the enemy a shot will go for (or null), and the exact point it is sent to. The display shows both.
var focus: Shardling
var aim_point := Vector3.ZERO
var boons := {}
var wave := 0
var endless := false
var score := 0
var kills := 0
var combo := 0
var peak := 0
var resonance := 0.0
var flow_t := 0.0
var run_time := 0.0
var using_pad := false
## How the last thing that came at the hunter met the shield: "", "block" or "parry".
var guarded := ""
## Where the player is steering, for powers that follow it.
var move_dir := Vector3.ZERO
var _crit := false
var _sun: DirectionalLight3D
var _env: Environment
var _hazy := {}          # world materials -> the fog colour they were baked with
var _mood := 0.0         # how dark the day has turned
var _mood_set := -1.0
var _slow_until := 0
var _combo_t := 0.0
var _wave_delay := 0.0
var _grace := 0.0
var _freeze := 0.0
var _hits := 0
var _ember_t := 0.0
var _lock_held := 0.0
var _trail_t := 0.0
var _offer := []
## The second half of a wave: [kind, elite] pairs that arrive once the first is nearly gone.
var _reserve := []
var _before_pause := "playing"
var _sounds := {}
var _music := AudioStreamPlayer.new()
var _tracks := {}
var _grass: Array[ShaderMaterial] = []
var _warm: Node3D
var _warm_frames := 12
## Scales the chance to daze. The tests turn it off where luck would get in the way.
var daze_luck := 1.0
## Set by the benchmark and the tests to drive the hunter without a keyboard.
var bot: Callable

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Prefs.load_all()
	_bind_keys()
	var arena: Node = load("res://baked/arena.scn").instantiate()
	Arena.setup(arena)
	add_child(arena)
	for g: MultiMeshInstance3D in get_tree().get_nodes_in_group("grass"):
		var m: ShaderMaterial = g.multimesh.mesh.surface_get_material(0)
		if m not in _grass: _grass.append(m)
	_sun = arena.get_node("Sun"); _env = (arena.get_node("Env") as WorldEnvironment).environment
	for n in arena.get_children():
		var m: Material = n.mesh.surface_get_material(0) if n is MeshInstance3D else n.multimesh.mesh.surface_get_material(0) if n is MultiMeshInstance3D else null
		if m is ShaderMaterial: _hazy[m] = m.get_shader_parameter("fog_color")
	# Menus keep running while the tree is paused; everything that moves in the fight stops.
	process_mode = Node.PROCESS_MODE_ALWAYS; fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	shots.game = self; powers.game = self; hud.game = self
	add_child(hunter); add_child(cam); add_child(fx); add_child(shots); add_child(hud); add_child(powers)
	cam.make_current()
	for bus in ["Music", "Sound"]: AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for f in ResourceLoader.list_directory("res://assets/audio/sfx"):
		if not f.ends_with(".mp3"): continue
		var p := AudioStreamPlayer.new(); var id := f.get_basename()
		p.stream = load("res://assets/audio/sfx/" + f); p.max_polyphony = 3; p.bus = "Sound"; p.volume_db = -18.0 if id == "step" else -6.0
		add_child(p); _sounds[id] = p
	for t in ["battle", "enraged"]: _tracks[t] = load("res://assets/audio/music/%s.mp3" % t); _tracks[t].loop = true
	_music.bus = "Music"; _music.volume_db = -9.0; add_child(_music)
	_sounds.amb_wind.stream.loop = true; _sounds.amb_wind.volume_db = -16.0; _sounds.amb_wind.play()
	hunter.swung.connect(func(heavy: bool): sfx("swingHeavy" if heavy or hunter.weapon == 2 else "swing", 1.35 if hunter.weapon == 1 else 1.0))
	hunter.dodged.connect(_dodged)
	hunter.stepped.connect(_footstep)
	hunter.tired.connect(func(): hud.toast("Out of stamina"))
	hunter.charged.connect(func(l: int): sfx("charge", 0.9 + l * 0.15); cam.shake(0.1); fx.ring(hunter.pos + Vector3.UP * 0.2, 1.2 + l * 0.6, Color(hunter.arms.color)); fx.light(hunter.pos + Vector3.UP * 1.5, Color(hunter.arms.color), 6.0, 2.0 + l, 0.35); fx.gust(hunter.pos, 1.5 + l))
	hunter.landed_hard.connect(_plunge)
	hud.chosen.connect(_choose)
	apply_prefs()
	hud.title()
	_prewarm()
	if "--bench" in args: add_child(load("res://scripts/bench.gd").new())

func _bind_keys() -> void:
	for a: String in KEYS:
		if InputMap.has_action(a): continue
		InputMap.add_action(a, 0.2)
		for k: Key in KEYS[a]:
			var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)
		if PAD.has(a): var e := InputEventJoypadButton.new(); e.button_index = PAD[a]; InputMap.action_add_event(a, e)
		if MOUSE.has(a): var e := InputEventMouseButton.new(); e.button_index = MOUSE[a]; InputMap.action_add_event(a, e)
	for m in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0], ["echo", JOY_AXIS_TRIGGER_LEFT, 1.0], ["blink", JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		var e := InputEventJoypadMotion.new(); e.axis = m[1]; e.axis_value = m[2]; InputMap.action_add_event(m[0], e)

func apply_prefs() -> void:
	var d := Prefs.data
	cam.sensitivity = d.sensitivity; cam.shake_scale = d.shake
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Music"), d.music); AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Sound"), d.sound)
	get_viewport().scaling_3d_scale = d.sharpness
	_env.glow_enabled = d.glow; _env.glow_intensity = 0.55; _env.glow_bloom = 0.0; _env.glow_hdr_threshold = 1.0; _env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	if DisplayServer.get_name() == "headless" or "--bench" in OS.get_cmdline_user_args(): return
	var want := Window.MODE_FULLSCREEN if d.fullscreen else Window.MODE_WINDOWED
	if d.fullscreen != (get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]): get_window().mode = want

## Draw one of everything behind the title screen, so no shader has to be compiled in the middle of a fight.
func _prewarm() -> void:
	_warm = Node3D.new(); add_child(_warm)
	for i in Shardling.KINDS.size():
		var m := Shardling.new(Shardling.KINDS.keys()[i], Vector3.ZERO); _warm.add_child(m); m.position = Vector3(i, 0, 0)
		m.hold("stasis", 1.0, Color.WHITE); m._mark.show()
		if DisplayServer.get_name() != "headless": var f := Shardling.new(Shardling.KINDS.keys()[i], Vector3.ZERO); _warm.add_child(f); f.position = Vector3(i, 0, 2); f._model.material_override = f._hide(true); f.set_process(false)
	for i in Weapons.LIST.size(): var w := Weapons.build(i); w.position = Vector3(i, 1, 0); _warm.add_child(w)
	var sh := Weapons.shield(); sh.position = Vector3(7, 1, 0); _warm.add_child(sh)
	_warm.position = CENTER + Vector3.UP * (Arena.height(CENTER.x, CENTER.z) + 0.4); _warm.scale = Vector3.ONE * 0.02
	for k in [["ball", "fx_orb", {mode = 0}], ["ball", "fx_orb", {mode = 1}], ["ball", "fx_orb", {mode = 3}], ["disc", "fx_disk", {}], ["crystal", "fx_ice", {}]]: _warm.add_child(Fx.piece(k[0], Fx.material(k[1], k[2], 1 if k[1] == "fx_disk" else 0)))
	for k in ["dash", "burn", "rune"]: _warm.add_child(Fx.piece("disc", Fx.ground(k)))
	fx.prewarm(_warm.position)

func sfx(id: String, pitch := 1.0) -> void:
	_sounds[id].pitch_scale = pitch * randf_range(0.96, 1.04); _sounds[id].play()

func _play_track(t: String) -> void:
	if _music.stream == _tracks[t] and _music.playing: return
	_music.stream = _tracks[t]; _music.play()

# ── run flow ───────────────────────────────────────────────────────────

func _choose(id: String) -> void:
	match id:
		"start": start()
		"resume": _pause(false)
		"endless": endless = true; _next_wave()
		"title": _to_title()
		"quit": Prefs.save(); get_tree().quit()
		_: if id.begins_with("boon:") and mode == "boon": _take_boon(id.trim_prefix("boon:"))

func _capture(on: bool) -> void:
	if not bot: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE

func start() -> void:
	get_tree().paused = false
	wave = 0; score = 0; kills = 0; combo = 0; peak = 0; run_time = 0.0; resonance = 0.0; flow_t = 0.0
	_wave_delay = 0.0; _grace = 0.0; _freeze = 0.0; _hits = 0; _crit = false; endless = false; locked = null; focus = null
	_music.stream_paused = false
	boons.clear(); hunter.mods = Boons.BASE.duplicate(); hunter.equip(0)
	shots.clear(); powers.reset(); fx.clear(); _slow_until = 0; Engine.time_scale = 1.0
	hunter.reset(START, PI); cam.snap(hunter.pos, PI)
	_next_wave()

func _to_title() -> void:
	get_tree().paused = false
	mode = "title"; _music.stop(); _music.stream_paused = false; shots.clear(); powers.reset(); fx.clear(); _slow_until = 0; Engine.time_scale = 1.0
	for m in monsters: m.queue_free()
	monsters.clear(); hunter.mods = Boons.BASE.duplicate(); hunter.reset(START, PI)
	_capture(false); hud.title()

func _pause(on: bool) -> void:
	if on: _before_pause = mode
	mode = "paused" if on else _before_pause
	get_tree().paused = on
	_music.stream_paused = on
	_capture(not on)
	if on: hud.pause()
	else: hud.play()

func _next_wave() -> void:
	wave += 1
	for m in monsters: m.queue_free()
	monsters.clear()
	var line: Array = LINEUP[wave - 1] if wave <= WAVES else _endless_line()
	var tough := _toughness(); var lead: Dictionary = Shardling.KINDS[line[0][0]]; var has_boss: bool = lead.get("boss", false)
	var all := []
	_reserve.clear()
	for e in line:
		for i in e[1]: all.append([e[0], i < e[2]])
		if not has_boss and wave > 1: for i in e[1]: _reserve.append([e[0], false])
	for i in all.size():
		var a := float(i) / all.size() * TAU + wave * 0.7
		if has_boss and i == 0: spawn(all[i][0], Vector3(22, 0, -28) if all[i][0] == "fireboss" else CENTER, 1.0 if wave <= WAVES else tough * 0.6)
		else: spawn(all[i][0], CENTER + Vector3(cos(a), 0, sin(a)) * (13 + (i % 3) * 4), tough, all[i][1])
	mode = "playing"; hud.play(); _capture(true)
	_play_track("enraged" if has_boss else "battle")
	var note: String = {1: "Mosslings: watch for the coil, then dodge", 2: "Cinderbits explode when they die", 4: "Tidebits spit orbs. Swing to send them back", 5: "An elite leads this pack", 7: "The basin pushes back", 8: "The Elder stirs"}.get(wave, "Endless") if not has_boss else lead.note
	hud.banner(lead.title if has_boss else "WAVE %d" % wave, note)
	sfx("roar" if has_boss else "banner")

func _endless_line() -> Array:
	var n := wave - WAVES
	if n % 5 == 0: return [[["fireboss", "tideboss", "boss"][(n / 5 - 1) % 3], 1, 0], ["cinder", 2 + n / 5, 0]]
	return [["moss", 3 + n / 2, mini(3, n / 3)], ["cinder", mini(7, 2 + n / 2), mini(2, n / 4)], ["tide", mini(6, 2 + n / 3), mini(2, n / 5)]]

func _toughness() -> float: return 1.0 + (wave - 1) * 0.12

func spawn(kind: String, at: Vector3, tough := 1.0, elite := false) -> Shardling:
	var m := Shardling.new(kind, Arena.resolve(at, 0.6), tough, elite)
	m.struck.connect(_on_struck); m.shot.connect(_on_shot); m.slam.connect(_on_slam); m.burst.connect(_on_burst); m.cast.connect(_on_cast); m.stomped.connect(func(b: Shardling): if b.pos.distance_to(hunter.pos) < 16.0: cam.shake(0.07))
	m.roared.connect(func(b: Shardling): sfx("roar" if b.move == "charge" else "gather", 0.8); if b.move in ["charge", "slam"]: fx.ring(b.mouth, 3.0, Color(b.spec.color)); fx.dust(b.pos, 8, 1.2))
	add_child(m); m.reset_physics_interpolation(); monsters.append(m)
	fx.ring(m.pos + Vector3.UP * 0.3, 1.6 * m.height + 0.5, Color(m.spec.color)); fx.column(m.pos, 0.35 + m.radius * 0.8, 3.0 + m.height * 1.6, Color(m.spec.color), 0.7, 1.0)
	fx.spray("dirt", m.pos + Vector3.UP * 0.3, 2 if not m.boss else 6, Color(1, 0.95, 0.88, 0.9), {speed = 1.0, size = 0.9 * maxf(1.0, m.height * 0.7), life = 0.6, up = 2.0, spread = m.radius})
	return m

func _wave_cleared() -> void:
	if wave == WAVES and not endless: _end(true); return
	hunter.heal(60.0 if monsters.any(func(m): return m.boss) else 15.0)
	_offer = Boons.offer(boons)
	if _offer.is_empty(): _next_wave(); return
	mode = "boon"; _capture(false); hud.boons(_offer, boons); sfx("banner")

func _take_boon(id: String) -> void:
	boons[id] = boons.get(id, 0) + 1
	Boons.apply(id, hunter.mods)
	if id == "heart": hunter.hp = hunter.mods.max_hp
	_next_wave()

func _end(won: bool) -> void:
	mode = "ended"; _music.stop(); powers.reset()
	_capture(false)
	if won: hunter.celebrate(); score += 2000 + maxi(0, 3000 - int(run_time) * 5)
	sfx("victory" if won else "fail")
	var best: bool = score > Prefs.data.best
	if best and not bot: Prefs.data.best = score; Prefs.data.best_wave = wave; Prefs.save()
	hud.over(won, "Score %06d     Wave %d     Dispersed %d     Time %d:%02d     Best combo x%d" % [score, wave, kills, int(run_time) / 60, int(run_time) % 60, peak], best)

# ── targeting ──────────────────────────────────────────────────────────

func alive() -> int:
	var n := 0
	for m in monsters: if m.alive: n += 1
	return n

## Enemies still to beat in this wave, including those yet to arrive.
func left() -> int: return alive() + _reserve.size()

func combo_left() -> float: return _combo_t / 3.0

func aim_flat() -> Vector3: return Vector3(sin(cam.yaw), 0, cos(cam.yaw))

## The enemy that powers act on: the locked one, or the best match for where the camera looks.
func target() -> Shardling:
	if is_instance_valid(locked) and locked.alive: return locked
	if hunter.arms.ranged and is_instance_valid(focus) and focus.alive: return focus
	var best: Shardling = null; var top := -INF; var eye := cam.global_position; var f := -cam.global_basis.z
	for m in monsters:
		if not m.alive or m.state == "held": continue
		var to := m.aim - eye; var d := m.pos.distance_to(hunter.pos)
		var facing := to.normalized().dot(f)
		var s := facing * 2.0 - d * 0.03
		if d <= 26.0 and (facing > 0.2 or d < 4.0) and s > top: top = s; best = m
	return best

## Direction to turn an attack toward, or zero when nothing sensible is near.
func assist(dir: Vector3) -> Vector3:
	if hunter.arms.ranged: return _flat(aim_point - hunter.pos)
	var far := 5.0
	if is_instance_valid(locked) and locked.alive and locked.pos.distance_to(hunter.pos) < far + locked.radius: return _flat(locked.pos - hunter.pos)
	var want := aim_flat() if dir.length_squared() < 0.01 else dir.normalized()
	var best := Vector3.ZERO; var top := -INF
	for m in monsters:
		if not m.alive: continue
		var d := _flat(m.pos - hunter.pos); var gap := m.pos.distance_to(hunter.pos) - m.radius; var facing := d.dot(want)
		if gap > far or facing < 0.1 and gap > 1.6: continue
		var s := facing - gap * 0.25
		if s > top: top = s; best = d
	return best

func muzzle() -> Vector3: return hunter.pos + Vector3.UP * 1.25

## Picks what a ranged weapon points at: the locked enemy, else the one nearest the crosshair that no rock hides,
## else whatever the crosshair itself lies on.
func _take_aim() -> void:
	# It clings to its choice, hardest while a shot is being readied.
	var was := focus; focus = null; var hold := 0.25 if hunter.state in ["charge", "attack"] else 0.07
	if not hunter.arms.ranged: return
	var far := 28.0 if hunter.arms.id == "arc" else Shots.DISC_RANGE + 2.0
	var eye := cam.global_position; var view := cam.global_basis.inverse(); var found := []
	for m in monsters:
		if not m.alive or m.pos.distance_to(hunter.pos) > far + m.radius: continue
		var v := view * (m.aim - eye); var side := absf(atan2(v.x, -v.z))
		if m == locked: found.append([-1.0, m])
		elif side < 0.5: found.append([side + absf(atan2(v.y, -v.z)) * 0.35 + m.pos.distance_to(hunter.pos) * 0.008 - (hold if is_instance_valid(was) and m == was else 0.0), m])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for f in found: if f[1] == locked or _clear(muzzle(), f[1].aim): focus = f[1]; break
	if focus: aim_point = focus.aim; return
	var d := -cam.global_basis.z; var t := eye.distance_to(hunter.pos) + 1.5
	while t < 34.0 and not Arena.blocks(eye + d * t): t += 0.5
	aim_point = eye + d * t
	if _flat(aim_point - hunter.pos).dot(aim_flat()) < 0.7: aim_point = muzzle() + aim_flat() * 12.0

func _clear(from: Vector3, to: Vector3) -> bool:
	var n := ceili(from.distance_to(to) / 0.8)
	for i in range(1, n): if Arena.blocks(from.lerp(to, float(i) / n)): return false
	return true

func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized()

func _cycle_lock() -> void:
	var live := monsters.filter(func(m): return m.alive)
	if live.is_empty(): return
	if not (is_instance_valid(locked) and locked.alive): locked = target() if target() else live[0]
	else:
		live.sort_custom(func(a, b): return a.pos.distance_squared_to(hunter.pos) < b.pos.distance_squared_to(hunter.pos))
		locked = live[(live.find(locked) + 1) % live.size()]
	sfx("ui")

# ── damage ─────────────────────────────────────────────────────────────

## Every point of damage to an enemy passes through here. source: blade, shot, power, blast, storm, burn or chain.
func deal(m: Shardling, amount: float, color: Color, source: String, push := Vector3.ZERO) -> void:
	if not m.alive: return
	var mods: Dictionary = hunter.mods; var direct := source in ["blade", "shot", "returned"]; var big := false
	var heavy: bool = amount >= hunter.arms.heavy * 0.9 and hunter.arms.heavy > hunter.arms.light
	if direct:
		amount *= mods.damage * (1.0 + minf(0.4, combo * mods.momentum))
		if _crit: _crit = false; amount *= 2.0; big = true; sfx("hitVital")
	if mods.execute > 0.0 and m.hp < m.max_hp * 0.35: amount *= 1.0 + mods.execute
	if m.state == "stunned": amount *= 1.6; big = true
	if m.ward: amount = _against_ward(m, amount, source, direct)
	var shattered := direct and m.state == "stasis"
	if shattered: amount *= 1.6; big = true
	var dead := m.damage(amount)
	score += roundi(amount * (1.0 + minf(1.5, combo * 0.08)))
	if source != "burn": combo += 1; _combo_t = 3.0; peak = maxi(peak, combo)
	if powers.storm_t <= 0.0: resonance = minf(100.0, resonance + amount * 0.11 * mods.resonance)
	hud.number(m.aim + Vector3.UP * m.height * 0.6, str(roundi(amount)), Color("#ffe27a") if big else Color.WHITE, big)
	if source not in ["burn", "blade"]: fx.burst(m.aim, color)
	if shattered:
		fx.explode(m.aim, 3.0 * mods.shatter, Color("#8eeaff"), "frost"); cam.shake(0.25); sfx("break", 1.5); hud.toast("Shatter")
		m.stagger(push, 0.6)
		blast(m.pos, 3.0 * mods.shatter, 18.0 * mods.shatter, Color("#8eeaff"), 4.0, m)
	elif push != Vector3.ZERO: m.stagger(push, 0.55 if push.length() >= 6.0 else 0.3)
	if direct and not dead and not shattered: _try_daze(m, source, heavy)
	if direct:
		_hits += 1
		if mods.chain and _hits % 4 == 0: _chain(m)
	if dead: _killed(m, color)

## Some blows leave a small beast reeling, which also breaks off its attack. Big ones shrug most of them off; elders all.
func _try_daze(m: Shardling, source: String, heavy: bool) -> void:
	var chance: float = 1.0 if source == "returned" else hunter.arms.daze * (2.5 if heavy else 1.0)
	chance *= {tide = 0.7, cinder = 1.2}.get(m.kind, 1.0) * (0.4 if m.elite else 1.0) * daze_luck
	if randf() < chance and m.daze(1.6 if heavy else 1.1): sfx("hitVital", 0.8); fx.ring(m.aim, m.radius + 0.6, Color("#ffe27a"))

## What gets through an elder's ward. Knowing the trick is far quicker than wearing it down.
func _against_ward(m: Shardling, amount: float, source: String, direct: bool) -> float:
	if m.kind == "fireboss": return amount * 0.55
	m.ward_hp -= 260.0 if source == "returned" else amount
	if m.ward_frozen and direct or m.ward_hp <= 0.0: break_ward(m, "The shell shatters"); return amount
	return amount * 0.2

func break_ward(m: Shardling, text: String) -> void:
	m.drop_ward(); hud.toast(text + ": strike now"); sfx("break", 0.8); sfx("splash", 0.8); cam.shake(0.6); score += 300
	fx.explode(m.aim, 5.0, Color("#bfeaff"), "water" if text == "Quenched" else "frost"); fx.spray("smoke", m.aim, 16, Color(0.92, 0.95, 1.0, 0.5), {speed = 3.0, size = 2.4, life = 2.0, up = 3.0, spread = 2.0, grow = 1.9})

## Burning ground wears health down without knocking the hunter about.
func scorch_player(amount: float) -> void:
	if mode != "playing" or hunter.iframes: return
	if hunter.hp <= amount: _grace = 0.0; hurt_player(hunter.pos + Vector3.BACK, amount); return
	hunter.hp -= amount; hud.hurt(); sfx("hitWeak", 0.8)

func _on_cast(m: Shardling, move: String) -> void:
	var color := Color(m.spec.color)
	match move:
		"meteor":
			sfx("roar", 1.3)
			for i in 6 + m.phase:
				var off := Vector3.ZERO if i == 0 else Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
				shots.zone("mark", Arena.grounded(hunter.pos + off), 2.1, 1.05, color, {delay = i * 0.16, warn = 1.05, effect = "meteor", damage = 12.0})
		"geyser":
			sfx("gather", 1.2)
			for i in 4 + m.phase: shots.zone("mark", hunter.pos, 1.9, 0.8, color, {delay = 0.05 + i * 0.6, follow = true, warn = 0.8, effect = "geyser", damage = 15.0})
		"tide":
			sfx("slam", 0.9); cam.shake(0.4)
			for i in 2 + mini(1, m.phase): shots.zone("wave", m.pos, m.radius, 1.5, color, {delay = 0.01 + i * 0.75, speed = 11.0, damage = m.spec.damage, look = 2.0})
			fx.explode(m.pos + Vector3.UP, 3.6, color, "water")

func _step_elder(m: Shardling, dt: float) -> void:
	if m.kind != "fireboss": return
	if m.ward and Arena.in_lake(m.pos): break_ward(m, "Quenched")
	elif m.ward and m.state == "strike":
		_trail_t -= dt
		if _trail_t <= 0.0: _trail_t = 0.11; shots.zone("scorch", Arena.grounded(m.pos), 1.5, 3.2, Color("#ff7a45"))

func _chain(from: Shardling) -> void:
	var near := monsters.filter(func(o): return o != from and o.alive and o.pos.distance_to(from.pos) < 9.0)
	near.sort_custom(func(a, b): return a.pos.distance_squared_to(from.pos) < b.pos.distance_squared_to(from.pos))
	for o: Shardling in near.slice(0, 1 + hunter.mods.chain): fx.lightning(from.aim, o.aim, Color("#fff2a8")); deal(o, 14.0, Color("#fff2a8"), "chain")

func _killed(m: Shardling, color: Color) -> void:
	kills += 1; score += m.spec.score * (3 if m.elite else 1)
	fx.ring(m.aim, 1.4 * m.height, color); fx.light(m.aim, Color(m.spec.color), 5.0 + m.height * 2.0, 4.0, 0.4); sfx("break", 1.1)
	if hunter.mods.siphon > 0.0: hunter.heal(hunter.mods.siphon)
	if m.elite or randf() < 0.13: shots.drop(m.pos)
	if locked == m: locked = null
	if m.boss:
		cam.shake(1.0); sfx("crumble"); _freeze = 0.25
		fx.explode(m.aim, 6.5, Color(m.spec.color), {fireboss = "fire", tideboss = "water"}.get(m.kind, "arcane")); fx.column(m.pos, 2.0, 40.0, Color(m.spec.color), 1.8, 1.0); fx.scar("crack", m.pos, 7.0, Color(m.spec.color), 1.0)
		if not bot: _slow_until = Time.get_ticks_msec() + 1300
		for o in monsters: if o.alive: o.damage(99999.0)

## Damage every enemy in a circle. `skip` was already hit by the blow that caused it.
func blast(at: Vector3, radius: float, amount: float, color: Color, push: float, skip: Shardling = null) -> void:
	for m: Shardling in monsters.duplicate():
		if m == skip or not m.alive or m.pos.distance_to(at) > radius + m.radius: continue
		deal(m, amount, color, "blast", _flat(m.pos - at) * push)

## Returns true when it hurt. Being hit in the middle of a dodge starts flow instead.
func hurt_player(from: Vector3, amount: float) -> bool:
	guarded = ""
	if mode != "playing" or powers.pulling or powers.wall_between(from, hunter.pos): return false
	if hunter.iframes:
		if hunter.state in ["dodge", "air"]: _start_flow()
		return false
	if _grace <= 0.0 and hunter.state == "guard" and _shielded(from, amount): return false
	if _grace > 0.0 or not hunter.hurt(amount * (1.0 + (wave - 1) * 0.08), from): return false
	_grace = 0.7; combo = 0; hud.hurt(); sfx("hurt"); cam.shake(0.45); _freeze = 0.05; fx.spray("shard", hunter.pos + Vector3.UP * 1.1, 8, Color(0.75, 0.08, 0.1, 0.3), {speed = 4.0, size = 0.08, life = 0.7, up = 2.0}); fx.flash(hunter.pos + Vector3.UP * 1.1, Color(1.0, 0.3, 0.25, 0.8), 1.6)
	if hunter.hp <= 0.0: _end(false)
	return true

## A raised shield meets a blow from the front. Raised in the last moment before it lands, it turns the blow back.
func _shielded(from: Vector3, amount: float) -> bool:
	var to := from - hunter.pos; to.y = 0.0; var ahead := Vector3(sin(hunter.heading), 0, cos(hunter.heading))
	if to.length() < 0.2 or to.normalized().dot(ahead) < 0.1: return false
	var at := hunter.pos + Vector3.UP * 1.1 + ahead * 0.6; var color := Color(hunter.arms.color)
	if hunter.state_t < 0.26:
		guarded = "parry"; protect(0.35); _crit = true; score += 80; _freeze = 0.09; cam.shake(0.35); hud.toast("Turned back"); sfx("metal1", 0.9); sfx("hitVital", 1.2)
		resonance = minf(100.0, resonance + 10.0 * hunter.mods.resonance)
		fx.explode(at, 2.0, Color.WHITE); fx.ring(at + Vector3.UP * 0.5, 2.2, color); fx.spray("spark", at, 50, Color("#ffe9b0"), {speed = 14.0, size = 0.09, life = 0.5, dir = ahead})
		return true
	hunter.stamina = maxf(0.0, hunter.stamina - amount * 1.3); hunter.stamina_delay = 0.7
	if hunter.stamina <= 0.0: hud.toast("Guard broken"); sfx("break", 0.8); fx.explode(at, 1.6, color); return false
	guarded = "block"; protect(0.2); hunter.stored = minf(110.0, hunter.stored + amount * 1.6); cam.shake(0.2); sfx("metal1", 0.75); hunter.vel -= ahead * 4.0
	fx.spray("spark", at, 26, Color("#ffd9a0"), {speed = 9.0, size = 0.08, life = 0.4, dir = -to.normalized() * -0.6}); fx.flash(at, color, 1.8); fx.dust(hunter.pos, 5)
	return true

func protect(seconds: float) -> void: _grace = maxf(_grace, seconds)

func _start_flow() -> void:
	if flow_t > 0.0: return
	flow_t = FLOW * hunter.mods.flow; _crit = true; resonance = minf(100.0, resonance + 12.0 * hunter.mods.resonance); score += 60
	hud.toast("Perfect dodge"); sfx("evade"); fx.ring(hunter.pos + Vector3.UP * 0.2, 3.5, Color("#7ff8ff")); fx.spray("ember", hunter.pos + Vector3.UP, 26, Color("#7ff8ff"), {speed = 3.0, size = 0.1, life = 1.1, spread = 0.6})

## A dodge is perfect when it starts just before something would have landed, even if it carries the hunter clear.
func _dodged() -> void:
	sfx("dodge"); fx.dust(hunter.pos, 7, 0.7)
	if near_miss(): _start_flow()

## True when something is about to land on the hunter.
func near_miss() -> bool:
	for m in monsters:
		var near: bool = m.state == "strike" or m.state == "windup" and m.state_t < 0.26
		var reach: float = m.spec.dash * m.spec.dash_t * (0.0 if m.boss and m.move == "slam" else 1.0) + m.radius + 1.6
		if near and m.spec.dash > 0.0 and (not m.boss or m.move in ["slam", "charge"]) and m.pos.distance_to(hunter.pos) < reach: return true
	for s in shots.list: if s.hostile and s.pos.distance_to(hunter.pos) < 3.6: return true
	for z in shots.zones: if z.kind == "mark" and z.delay <= 0.0 and z.t < 0.28 and z.pos.distance_to(hunter.pos) < z.r + 0.4: return true
	for z in shots.zones: if z.kind == "wave" and z.delay <= 0.0 and not z.struck and absf(z.pos.distance_to(hunter.pos) - z.r) < 2.2: return true
	return false

func reward_reflect(at: Vector3) -> void:
	sfx("metal1", 1.3); fx.explode(at, 1.1, Color.WHITE); cam.shake(0.2); _freeze = 0.05; score += 40; hud.toast("Returned")
	resonance = minf(100.0, resonance + 6.0 * hunter.mods.resonance)

func _on_struck(m: Shardling, amount: float) -> void:
	var face := _flat(hunter.pos - m.pos); guarded = ""
	fx.claws(m.mouth + face * 0.3, face, maxf(0.9, m.height * 0.8), Color(m.spec.color).lerp(Color.WHITE, 0.4)); sfx("bite")
	if m.pos.distance_to(hunter.pos) < m.radius + (1.2 if m.boss else 1.3): hurt_player(m.pos, amount)
	if guarded != "parry": return
	# Its own force throws it back.
	if m.boss: m.stun(1.7)
	else: m.stagger(-face * 10.0, 0.9)
	deal(m, 30.0, Color("#ffe9b0"), "power")

func _on_shot(m: Shardling, dir: Vector3) -> void:
	sfx("volley" if m.boss else "splash", 1.1)
	shots.fire(m.aim + dir * m.radius, dir * (13.0 if m.boss else 11.5), Color(m.spec.color), 0.32 if m.boss else 0.24, {hostile = true, damage = m.spec.damage if not m.boss else 14.0, owner = m, life = 2.4})

func _on_slam(m: Shardling) -> void:
	sfx("slam"); cam.shake(0.6); fx.explode(m.pos + Basis(Vector3.UP, m.rotation.y) * Vector3(0, 0.3, m.radius), 3.4, Color("#ffb36b"), "earth")
	if m.state == "stunned": hud.toast("Stunned: strike now"); return
	shots.zone("wave", m.pos, m.radius, 1.25, Color("#ffb36b"), {speed = 12.0, damage = m.spec.damage, look = 1.0})
	if m.pos.distance_to(hunter.pos) < m.radius + 1.6: hurt_player(m.pos, m.spec.damage)

func _on_burst(m: Shardling) -> void:
	sfx("blast"); cam.shake(0.25); fx.explode(m.aim, 2.8, Color("#ff7a45"), "fire")
	blast(m.pos, 2.8, 32.0, Color("#ff7a45"), 6.0)
	if m.pos.distance_to(hunter.pos) < 2.6: hurt_player(m.pos, 14.0)

func _plunge() -> void:
	cam.shake(0.4); fx.explode(hunter.pos + Vector3.UP * 0.3, 2.6, Color("#ffbf66"), "earth"); sfx("stomp")
	blast(hunter.pos, 2.4, hunter.arms.heavy * 0.7, Color("#ffbf66"), 6.0)

# ── weapons ────────────────────────────────────────────────────────────

func _switch(i: int) -> void:
	i = posmod(i, Weapons.LIST.size())
	if i == hunter.weapon or hunter.state in ["attack", "faint"]: return
	hunter.equip(i); hunter.stored = 0.0; shots.recall_discs(); fx.spray("ember", hunter.pos + Vector3.UP * 1.2, 16, Color(hunter.arms.color), {speed = 1.6, size = 0.09, life = 0.8, spread = 0.5}); sfx("zip", 1.2); hud.toast("%s: %s" % [hunter.arms.name, hunter.arms.note])
	if hunter.state in ["charge", "guard"]: hunter._set_state("move")

func _resolve_blade() -> void:
	var arms := hunter.arms; var b := hunter.blade(); var color := Color(arms.color)
	fx.trail_color = color
	hunter.rig._models[4].visible = hunter.weapon == 4 and shots.discs.size() < 2
	if hunter.attack_id == "bash" and hunter.state == "attack":
		# The shield does the hitting, not the spike.
		var f := Vector3(sin(hunter.heading), 0, cos(hunter.heading)); b = PackedVector3Array([hunter.pos + Vector3.UP * 0.7 + f * 0.3, hunter.pos + Vector3.UP * 0.9 + f * 1.3])
	fx.trail(b if hunter.trail_active and not arms.ranged and hunter.attack_id != "bash" else PackedVector3Array())
	if not hunter.swing_active: return
	var heavy := hunter.swing_heavy
	var amount: float = arms.heavy + hunter.swing_level * arms.level if heavy else arms.light
	if hunter.attack_id == "bash": amount += hunter.swing_force
	if arms.id == "saber" and hunter.combo_step >= 3: amount *= 1.4
	if arms.ranged and hunter.attack_id != "plunge":
		if hunter.struck.is_empty():
			hunter.struck.append(null)
			if arms.id == "moon": _throw_moon(amount, heavy)
			else: _fire_bolt(amount, heavy)
		return
	var reach: float = arms.reach + (0.35 if heavy else 0.2)
	for m in monsters:
		if not m.alive or m in hunter.struck: continue
		if Geometry3D.get_closest_point_to_segment(m.aim, b[0], b[1]).distance_to(m.aim) > reach + m.radius: continue
		if hunter.struck.is_empty(): _freeze = 0.075 if heavy or arms.id == "maul" else 0.035; cam.shake(0.32 if heavy else 0.16); sfx("trueSlash" if heavy else "hit", 0.85 if heavy else 1.15)
		hunter.struck.append(m)
		if heavy and (hunter.swing_level >= 2 or hunter.swing_force > 30.0): fx.explode(m.aim, 2.0 + hunter.swing_level * 0.4, color); fx.scar("crack", m.pos, 1.6 + hunter.swing_level * 0.6, color, 1.0)
		fx.cut(m.aim.lerp(b[1], 0.25), Color("#ffbf66") if heavy else color, _flat(m.pos - hunter.pos), heavy)
		var push := _flat(m.pos - hunter.pos) * (9.0 if arms.id == "maul" else 6.0 if heavy else 3.0)
		deal(m, amount, Color("#ffbf66") if heavy else color, "blade", push)
		if arms.id == "fangs": for k in powers.left: powers.left[k] = maxf(0.0, powers.left[k] - 0.25)
	if arms.id == "maul" and hunter.attack_t > Hunter.ATTACKS[hunter.attack_id].active[1] - 0.05 and "quake" not in hunter.struck:
		var at := hunter.pos + Vector3(sin(hunter.heading), 0, cos(hunter.heading)) * 1.5; var r := 2.6 + hunter.swing_level * 0.8
		fx.explode(Arena.grounded(at) + Vector3.UP * 0.25, r, color, "earth"); sfx("stomp"); cam.shake(0.2)
		for m: Shardling in monsters.duplicate(): if m.alive and m not in hunter.struck and m.pos.distance_to(at) < r + m.radius: deal(m, amount * 0.45, color, "blast", _flat(m.pos - at) * 5.0)
		hunter.struck.append("quake")

## Two discs at most. Attacking with both away calls them home early.
func _throw_moon(amount: float, heavy: bool) -> void:
	if shots.discs.size() >= 2: shots.recall_discs(); sfx("whoosh", 1.4); return
	var at := hunter.pos + Vector3.UP * 1.15 + Vector3(sin(hunter.heading), 0, cos(hunter.heading)) * 0.7
	shots.throw_disc(at, (aim_point - at).normalized(), amount, heavy, 0.9 + hunter.swing_level * 0.3); sfx("whoosh", 1.2)

func _fire_bolt(amount: float, heavy: bool) -> void:
	var at := hunter.pos + Vector3.UP * 1.25 + Vector3(sin(hunter.heading), 0, cos(hunter.heading)) * 0.7
	var dir := (aim_point - at).normalized()
	if heavy: fx.explode(at + dir * 0.4, 0.9 + hunter.swing_level * 0.3, Color(hunter.arms.color)); fx.dust(hunter.pos, 6)
	shots.fire(at, dir * (46.0 if heavy else 36.0), Color(hunter.arms.color), 0.26 if heavy else 0.13, {damage = amount, pierce = 1 + hunter.swing_level * 2 if heavy else 0, life = 0.9, mark = focus})
	sfx("volley" if heavy else "zip", 1.5); cam.shake(0.15 if heavy else 0.05)

# ── frame loops ────────────────────────────────────────────────────────

func _unhandled_input(e: InputEvent) -> void:
	if bot: return
	if e is InputEventMouseMotion and mode == "playing": cam.add_look(e.relative * Vector2(1, -1 if Prefs.data.invert_y else 1)); using_pad = false
	elif e is InputEventJoypadButton or e is InputEventJoypadMotion and absf(e.axis_value) > 0.5: using_pad = true
	elif e is InputEventKey: using_pad = false
	if e.is_action_pressed("pause") and mode in ["playing", "paused"]: _pause(mode == "playing")

func _input(e: InputEvent) -> void:
	# Number keys pick an upgrade even while a card has keyboard focus.
	if mode != "boon" or not (e is InputEventKey and e.pressed and not e.echo): return
	var i: int = e.physical_keycode - KEY_1
	if i >= 0 and i < _offer.size(): get_viewport().set_input_as_handled(); _choose("boon:" + _offer[i].id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == "playing" and not bot: _pause(true)

func _physics_process(dt: float) -> void:
	if _warm:
		_warm_frames -= 1
		if _warm_frames <= 0: _warm.queue_free(); _warm = null
	if mode in ["title", "paused", "boon"]: return
	var input := {dir = Vector3.ZERO, aim = Vector3.ZERO, sprint = false, attack = false, heavy = false, heavy_held = false, dodge = false}
	if mode == "playing":
		if bot: bot.call(input)
		else: _read_input(input, dt)
		# A few frames of stillness sell each impact. Presses made meanwhile are kept.
		if _freeze > 0.0:
			_freeze -= dt
			for k in ["attack", "heavy", "dodge"]: if input[k]: _kept[k] = true
			return
		for k in _kept: input[k] = true
		_kept.clear()
		run_time += dt; _grace = maxf(0.0, _grace - dt); _combo_t = maxf(0.0, _combo_t - dt); flow_t = maxf(0.0, flow_t - dt)
		if _combo_t <= 0.0: combo = 0
		_take_aim(); input.aim = assist(input.dir)
	move_dir = input.dir
	hunter.step(dt, input)
	fx.charge(hunter.pos, hunter.charge_level if hunter.state == "charge" else 0, Color(hunter.arms.color), dt)
	if hunter.sprinting and hunter.grounded and randf() < dt * 14.0: fx.dust(hunter.pos, 1, 0.5)
	if mode != "playing": return
	_resolve_blade()
	var slow := dt * (0.22 if flow_t > 0.0 else 1.0)
	_step_enemies(slow)
	if mode != "playing": return
	shots.step(dt, slow)
	if mode != "playing": return
	powers.step(dt)
	if hunter.mods.ember and hunter.state == "dodge":
		_ember_t -= dt
		if _ember_t <= 0.0: _ember_t = 0.11; shots.zone("fire", Arena.grounded(hunter.pos), 0.9, 2.4, Color("#ff8a3c"), {damage = 5.0 * hunter.mods.ember})
	_trample()
	if _reserve and alive() <= 2:
		var a := randf() * TAU
		for i in _reserve.size(): var b := a + float(i) / _reserve.size() * TAU; spawn(_reserve[i][0], CENTER + Vector3(cos(b), 0, sin(b)) * (15 + (i % 3) * 4), _toughness(), _reserve[i][1])
		_reserve.clear(); hud.banner("MORE INCOMING", ""); sfx("banner", 1.2)
	if alive() == 0 and not monsters.any(func(m): return m.state == "fuse"):
		_wave_delay += dt
		if _wave_delay > 1.6: _wave_delay = 0.0; _wave_cleared()

var _kept := {}

func _step_enemies(dt: float) -> void:
	var attackers := 0; var limit := 2 + wave / 3
	for m in monsters: if m.threatening: attackers += 1
	var lure := powers.echo_t > 0.0
	for m: Shardling in monsters.duplicate():
		if m.state == "dead": continue
		var before := m.threatening; var stood := m.pos
		m.step(dt, powers.echo_pos if lure and not m.boss else hunter.pos, run_time, attackers < limit or m.boss)
		powers.meet_wall(m, stood)
		if m.threatening and not before: attackers += 1
		if mode != "playing": return
		if m.boss: _boss_phase(m); _step_elder(m, dt)
		if m.state == "thrown": _bowl(m)
	# Keep bodies apart: enemies from each other, and the hunter out of the big ones.
	for i in monsters.size():
		var a := monsters[i]
		if not a.alive or a.state in ["held", "tethered", "thrown"]: continue
		for j in range(i + 1, monsters.size()):
			var b := monsters[j]
			if not b.alive or b.state in ["held", "tethered", "thrown"]: continue
			var d := b.pos - a.pos; d.y = 0.0; var need := a.radius + b.radius; var len2 := d.length_squared()
			if len2 >= need * need or len2 < 1e-6: continue
			var l := sqrt(len2); var fix := d / l * (need - l)
			if a.boss: b.pos += fix
			elif b.boss: a.pos -= fix
			elif a.state == "stasis": b.pos += fix
			elif b.state == "stasis": a.pos -= fix
			else: a.pos -= fix * 0.5; b.pos += fix * 0.5
		var h := hunter.pos - a.pos; h.y = 0.0; var gap := a.radius * (0.9 if a.boss else 0.7) + 0.3
		if h.length() < gap and h.length() > 1e-3 and hunter.state != "dodge": hunter.pos += h.normalized() * (gap - h.length())

func _boss_phase(m: Shardling) -> void:
	var want := 2 if m.hp < m.max_hp * 0.33 else 1 if m.hp < m.max_hp * 0.66 else 0
	if want <= m.phase or m.state not in ["free", "stunned"]: return
	m.phase = want; m.cooldown = 1.5
	sfx("roar", 0.8); cam.shake(0.8); hud.banner("THE ELDER CALLS", "Its brood answers"); shots.drop(m.pos + Vector3(4, 0, 0)); fx.explode(m.pos + Vector3.UP, 5.0, Color(m.spec.color)); fx.column(m.pos, 1.6, 22.0, Color(m.spec.color), 1.0, 1.0)
	var brood: Array = m.spec.brood
	for i in brood.size(): var a := i * TAU / brood.size() + 0.5; spawn("cinder" if want == 2 and m.kind == "boss" else brood[i], m.pos + Vector3(cos(a), 0, sin(a)) * 5.0, 1.2)

## A hurled shardling hurts whatever it hits.
func _bowl(m: Shardling) -> void:
	for o in monsters:
		if o == m or not o.alive or o.pos.distance_to(m.pos) > o.radius + m.radius + 0.4: continue
		var push := _flat(m.velocity) * 8.0
		m.velocity = Vector3.ZERO; m.state_t = 0.0
		deal(o, 34.0, Color("#ffcf6b"), "power", push); deal(m, 14.0, Color("#ffcf6b"), "power"); sfx("slam", 1.4); cam.shake(0.25); fx.explode(o.aim, 1.8, Color("#ffcf6b"), "earth")
		return

func _read_input(i: Dictionary, dt: float) -> void:
	var v := Input.get_vector("left", "right", "down", "up"); var f := aim_flat()
	i.dir = f * v.y + Vector3(-f.z, 0, f.x) * v.x
	for k in ["attack", "heavy", "dodge"]: i[k] = Input.is_action_just_pressed(k)
	i.sprint = Input.is_action_pressed("sprint"); i.heavy_held = Input.is_action_pressed("heavy")
	move_dir = i.dir
	for k in Powers.LIST: if Input.is_action_just_pressed(k): use(k)
	for w in Weapons.LIST.size(): if Input.is_action_just_pressed("weapon%d" % (w + 1)): _switch(w)
	if Input.is_action_just_pressed("weapon_next"): _switch(hunter.weapon + 1)
	if Input.is_action_just_pressed("weapon_prev"): _switch(hunter.weapon - 1)
	if Input.is_action_just_pressed("lock"): _cycle_lock(); _lock_held = 0.0
	if Input.is_action_pressed("lock"):
		_lock_held += dt
		if _lock_held > 0.35: locked = null

func use(power: String) -> bool: return powers.use(power)

func _footstep() -> void:
	sfx("step")
	var deep := Arena.WATER_LEVEL - hunter.pos.y
	if deep > 0.1 and Arena.in_lake(hunter.pos): fx.spray("spark", hunter.pos + Vector3.UP * deep, 9, Color(0.8, 0.94, 1.0), {speed = 2.5, up = 2.5, size = 0.06, life = 0.5}); fx.ring(hunter.pos + Vector3.UP * deep, 0.9, Color(0.8, 0.93, 1.0))
	elif hunter.sprinting: fx.dust(hunter.pos, 2, 0.45)

## The day darkens for the storm and the elders, and clears afterwards.
func _weather(dt: float) -> void:
	var want := 0.0; var tint := Color("#ffdcaa")
	if mode in ["playing", "paused", "ended"]:
		for m in monsters: if m.boss and m.alive: want = 0.34; tint = Color("#ffdcaa").lerp(Color(m.spec.color), 0.4)
		if powers.storm_t > 0.0: want = 0.72; tint = Color("#b9c8ff")
	_mood = move_toward(_mood, want, dt * 0.9)
	if absf(_mood - _mood_set) < 0.002: return
	_mood_set = _mood
	_sun.light_energy = 3.1 / PI * (1.0 - 0.75 * _mood); _sun.light_color = _sun.light_color.lerp(tint, 0.08) if _mood > 0.0 else Color("#ffdcaa")
	_env.background_energy_multiplier = 1.0 - 0.72 * _mood
	for m: ShaderMaterial in _hazy: if _hazy[m] != null: m.set_shader_parameter("fog_color", _hazy[m] * (1.0 - 0.72 * _mood))

func _trample() -> void:
	var t: Array[Vector4] = [Vector4(hunter.pos.x, hunter.pos.y, hunter.pos.z, 0.7)]
	# Blasts press the grass outward for a moment.
	for g in fx.gusts: if t.size() < 5: t.append(Vector4(g.pos.x, g.pos.y, g.pos.z, g.r * sin(clampf(g.t / 0.45, 0.0, 1.0) * PI)))
	for m in monsters: if m.alive and t.size() < 8: t.append(Vector4(m.pos.x, m.pos.y, m.pos.z, m.radius * 1.6))
	while t.size() < 8: t.append(Vector4.ZERO)
	for m in _grass: m.set_shader_parameter("tramplers", t)

func _process(dt: float) -> void:
	dt = minf(dt, 0.05); _weather(dt)
	# A fallen elder is worth a long look.
	if _slow_until:
		var on := Time.get_ticks_msec() < _slow_until; Engine.time_scale = 0.3 if on else 1.0
		if not on: _slow_until = 0
	if mode == "title": cam.orbit(dt, Arena.grounded(CENTER)); return
	if mode == "paused": return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y) * (-1 if Prefs.data.invert_y else 1))
	if stick.length() > 0.15 and mode == "playing": cam.add_look(stick * stick.length() * 1100.0 * dt)
	var t: Shardling = locked if mode == "playing" and is_instance_valid(locked) and locked.alive else null
	if t == null and mode == "playing" and hunter.arms.ranged and hunter.state in ["attack", "charge"] and is_instance_valid(focus) and Prefs.data.auto_camera and not bot: cam.lean(dt, focus.position)
	var at := hunter.get_global_transform_interpolated().origin
	var roomy := 26.0
	for m in monsters: if m.alive: roomy = minf(roomy, m.pos.distance_to(at) * (0.4 if m.boss else 1.0))
	cam.follow(dt, at, t.get_global_transform_interpolated().origin + Vector3.UP * minf(t.height * 0.5, 2.0) if t else null, roomy, hunter.sprinting, hunter.charge_progress, hunter.vel if Prefs.data.auto_camera and not bot else Vector3.ZERO)
