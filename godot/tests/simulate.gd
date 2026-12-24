extends SceneTree
## Plays whole runs faster than real time to check difficulty and look for crashes and dead ends:
## Godot --headless --path godot -s res://tests/simulate.gd -- [--runs=3] [--skill=0.6] [--seed=1] [--weapon=-1]
## skill is the chance that the bot reacts to an attack; a weapon of -1 rotates through all six.

const DT := 1.0 / 60.0
var game: Node
var skill := 0.6
var weapon := -1
var tick := 0
var _seen := {}
var _guard := 0

func _arg(name: String, fallback: float) -> float:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % name): return float(a.get_slice("=", 1))
	return fallback

func _bot(i: Dictionary) -> void:
	tick += 1
	var h: Hunter = game.hunter; var t: Shardling = null
	for m: Shardling in game.monsters: if m.alive and (t == null or m.pos.distance_to(h.pos) < t.pos.distance_to(h.pos)): t = m
	if t == null: return
	var to: Vector3 = game._flat(t.pos - h.pos); var gap := t.pos.distance_to(h.pos) - t.radius
	game.cam.yaw = lerp_angle(game.cam.yaw, atan2(to.x, to.z), 0.12)
	var ranged: bool = h.arms.ranged
	i.dir = to if gap > (10.0 if ranged else 0.9) else -to * 0.7 if ranged and gap < 6.0 else Vector3.ZERO
	i.sprint = gap > 9.0 and h.stamina > 40.0
	i.attack = gap < (16.0 if ranged else 1.7) and tick % 8 == 0
	for m: Shardling in game.monsters:
		if m.state == "windup" and m.state_t < 0.2 and m.pos.distance_to(h.pos) < 9.0 and _seen.get(m, 0) < tick:
			_seen[m] = tick + 40
			if h.arms.id == "aegis" and randf() < skill * 0.8: _guard = tick + 28; i.heavy = true
			elif randf() < skill: i.dodge = true; i.dir = to.cross(Vector3.UP) * (1 if randf() < 0.5 else -1)
	for z in game.shots.zones: if z.kind == "mark" and z.delay <= 0.0 and z.t < 0.3 and z.pos.distance_to(h.pos) < z.r and _seen.get(z.node, 0) < tick: _seen[z.node] = tick + 40; i.dodge = i.dodge or randf() < skill
	for z in game.shots.zones: if z.kind == "wave" and z.delay <= 0.0 and absf(z.pos.distance_to(h.pos) - z.r) < 1.4 and _seen.get(z.node, 0) < tick: _seen[z.node] = tick + 80; i.dodge = i.dodge or randf() < skill
	for z in game.shots.zones: if z.kind == "scorch" and z.pos.distance_to(h.pos) < z.r + 0.3 and randf() < skill: i.dir = game._flat(h.pos - z.pos + Vector3(0.01, 0, 0)); i.attack = false
	if _guard > tick: i.heavy_held = true; i.dodge = false; i.attack = false
	if tick % 60 == 0 and randf() < 0.5: game.use(["stasis", "kinetic", "well", "echo", "cable", "blink", "icewall"].pick_random())
	if game.resonance >= 100.0: game.use("storm")
	if tick % 900 == 1: game._switch(weapon if weapon >= 0 else randi() % Weapons.LIST.size())

func _initialize() -> void:
	Prefs.saves = false
	skill = _arg("skill", 0.6); weapon = int(_arg("weapon", -1)); seed(int(_arg("seed", 1)))
	game = load("res://main.tscn").instantiate(); root.add_child(game)
	await process_frame
	game.set_physics_process(false); game.set_process(false); game.bot = _bot
	for r in int(_arg("runs", 3)):
		game.start(); var log := []; var wave := 1; var began := 0.0; var worst := 0; var slow := []
		for n in 60 * 900:
			var t0 := Time.get_ticks_usec()
			game._physics_process(DT)
			var us := Time.get_ticks_usec() - t0
			worst = maxi(worst, us)
			if us > 4000 and slow.size() < 12: slow.append("%.0fms at %.1fs, %d alive" % [us / 1000.0, game.run_time, game.alive()])
			game.cam.follow(DT, game.hunter.pos, null, 20.0, false, 0.0)
			if game.mode == "boon": log.append("%d:%.0fs/%.0fhp" % [wave, game.run_time - began, game.hunter.hp]); began = game.run_time; game._choose("boon:" + game._offer.pick_random().id); wave = game.wave
			if game.mode == "ended": break
		var boss: Array = game.monsters.filter(func(m): return m.boss)
		print("RUN skill %.1f weapon %2d: %s wave %d in %.0fs, kills %d, best combo %d, waves [%s]%s, slowest step %.1f ms" % [skill, weapon, "WON " if game.hunter.state == "victory" else "lost" if game.mode == "ended" else "STUCK", game.wave, game.run_time, game.kills, game.peak, " ".join(log), " boss at %.0f%%" % (boss[0].hp / boss[0].max_hp * 100) if boss else "", worst / 1000.0])
		if slow: print("  SLOW ", slow)
	quit()
