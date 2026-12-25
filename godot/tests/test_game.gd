extends SceneTree
## Rule checks, no window needed:  Godot --headless --path godot -s res://tests/test_game.gd

const DT := 1.0 / 60.0
var game: Node
var h: Hunter
var failed := 0
var plan := {}

func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok: failed += 1

func run(seconds: float, input := {}) -> void:
	plan = input
	for i in roundi(seconds / DT):
		game._physics_process(DT); game.cam.follow(DT, h.pos, null, 20.0, false, 0.0)
		if game._freeze <= 0.0: plan = {dir = input.get("dir", Vector3.ZERO), heavy_held = input.get("heavy_held", false), sprint = input.get("sprint", false)}

func fresh() -> void:
	game.daze_luck = 0.0; game.start(); game.cam.follow(DT, h.pos, null, 20.0, false, 0.0)

## An otherwise empty arena with these enemies standing at the given distances straight ahead, unable to attack.
func only(list: Array) -> Array:
	fresh()
	for m in game.monsters: m.free()
	game.monsters.clear(); game._reserve.clear()
	var out := []
	for e in list:
		var m: Shardling = game.spawn(e[0], h.pos + Vector3(e[2] if e.size() > 2 else 0.0, 0, -e[1])); m.cooldown = 99.0
		out.append(m)
	return out

## Make an enemy start its attack now.
func provoke(m: Shardling, move := "") -> void:
	m.move = move; m._dir = game._flat(h.pos - m.pos); m._enter("windup", 0.02)

func _initialize() -> void:
	Prefs.saves = false
	game = load("res://main.tscn").instantiate(); root.add_child(game)
	await process_frame
	game.set_physics_process(false); game.set_process(false)
	game.bot = func(i: Dictionary): for k in plan: i[k] = plan[k]
	h = game.hunter
	_weapons(); _powers(); _defence(); _enemies(); _daze(); _boss(); _elders(); _flow()
	print("FAILED: %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)

func _weapons() -> void:
	var lost := []
	for w in 6:
		var m: Shardling = only([["moss", 7.0 if w in [3, 4] else 1.7]])[0]
		h.equip(w); m.hp = 500.0; m.max_hp = 500.0
		run(1.5, {attack = true}); lost.append(500.0 - m.hp)
	check(lost == [28.0, 15.0, 46.0, 15.0, 30.0, 20.0], "each weapon's light hit lands once for its own damage, the disc twice %s" % [lost])
	var pack := only([["moss", 1.8, -0.5], ["moss", 1.8, 0.5]])
	for o in pack: o.state = "tethered"
	run(0.6, {attack = true}); run(0.8, {attack = true})
	check(pack.all(func(o): return o.hp < o.max_hp), "a combo can cut two neighbours")
	var m: Shardling = only([["moss", 2.6]])[0]
	m.hp = 500.0; m.max_hp = 500.0
	run(1.9, {heavy = true, heavy_held = true}); run(0.6)
	check(is_equal_approx(500.0 - m.hp, 94.0), "a full charge hits for 94 (dealt %.0f)" % (500.0 - m.hp))
	var line := only([["moss", 5.0], ["moss", 8.0]]); h.equip(3)
	for o in line: o.hp = 500.0; o.state = "tethered"
	run(1.9, {heavy = true, heavy_held = true}); run(1.0)
	check(line[0].hp < 500.0 and line[1].hp < 500.0, "a charged bolt pierces")
	# Aiming the Arc Caster
	var two := only([["moss", 12.0, 3.0], ["moss", 9.0, -9.0]]); h.equip(3); for o in two: o.hp = 500.0; o.state = "tethered"
	run(0.05); check(game.focus == two[0], "it marks the beast nearest the crosshair")
	run(1.0, {attack = true}); check(two[0].hp < 500.0 and two[1].hp == 500.0, "and hits it, though the camera looks past it")
	game.locked = two[1]; run(0.05); check(game.focus == two[1], "a lock comes first"); run(1.0, {attack = true}); check(two[1].hp < 500.0, "and is hit"); game.locked = null
	run(0.6); two[0].hp = 500.0; run(0.25, {attack = true})
	for i in 40: two[0].pos.x += 0.06; run(DT)
	check(two[0].hp < 500.0, "a bolt follows a beast that moves")
	only([]); h.equip(3); run(0.05); check(game.focus == null and game._flat(game.aim_point - h.pos).dot(game.aim_flat()) > 0.95, "with nobody there it aims where the camera looks")
	# Moon Disc
	var row := only([["moss", 4.0], ["moss", 7.0], ["moss", 10.0]]); h.equip(4)
	for o in row: o.hp = 500.0; o.state = "tethered"
	run(2.2, {attack = true})
	check(row.all(func(o): return is_equal_approx(o.hp, 470.0)) and game.shots.discs.is_empty(), "the disc cuts all three on the way out and again on the way back %s" % [row.map(func(o): return 500.0 - o.hp)])
	m = only([["moss", 9.0]])[0]; h.equip(4); m.hp = 500.0; m.state = "tethered"
	run(1.9, {heavy = true, heavy_held = true}); run(2.6)
	check(500.0 - m.hp > 100.0 and game.shots.discs.is_empty(), "held, it hovers and cuts many times, then returns (%.0f)" % (500.0 - m.hp))
	# Shield and Spike
	m = only([["moss", 1.6]])[0]; h.equip(5); run(0.6, {heavy = true, heavy_held = true}); provoke(m); run(0.3, {heavy_held = true})
	check(h.hp == 150.0 and h.stamina < 100.0 and h.stored > 0.0, "a raised shield stops a bite, for stamina")
	var force := h.stored; m.hp = 500.0; m.state = "tethered"; m.pos = h.pos + Vector3(0, 0, -1.5); run(0.6)
	check(absf(500.0 - m.hp - 34.0 - force) < 0.5 and h.stored == 0.0, "lowering it gives the force back (%.0f)" % (500.0 - m.hp))
	m = only([["moss", 1.4]])[0]; h.equip(5); m.hp = 500.0; provoke(m); run(0.3, {heavy = true, heavy_held = true})
	check(h.hp == 150.0 and m.hp <= 470.0 and m.state == "stagger", "raised just in time it turns the bite back (%s, %.0f)" % [m.state, 500.0 - m.hp])
	m = only([["moss", 1.6]])[0]; h.equip(5); run(0.6, {heavy = true, heavy_held = true}); h.heading += PI; game._grace = 0.0; game.hurt_player(m.pos, 12.0)
	check(h.hp < 150.0, "it does not cover the back")
	m = only([["tide", 9.0]])[0]; h.equip(5); m.hp = 500.0; provoke(m); run(0.1)
	var orb: Dictionary = game.shots.list[0]
	while orb.pos.distance_to(h.pos) > 2.2: run(DT)
	run(1.2, {heavy = true, heavy_held = true}); check(h.hp == 150.0 and m.hp <= 454.0, "a well-timed shield returns an orb")
	var b: Shardling = only([["boss", 6.0]])[0]; h.equip(5); b.move = "charge"; b._dir = Vector3(0, 0, 1); b._enter("strike", 1.15); run(0.05)
	while b.pos.distance_to(h.pos) > b.radius + 1.6: run(DT)
	run(0.2, {heavy = true, heavy_held = true}); check(h.hp == 150.0 and b.state == "stunned", "and even stops an elder's charge (%s)" % b.state)

func _powers() -> void:
	var m: Shardling = only([["moss", 12.0]])[0]
	game.use("cable"); run(1.2)
	check(m.pos.distance_to(h.pos) < 3.2, "cable pulls the target into reach (%.1f m)" % m.pos.distance_to(h.pos))
	var two := only([["moss", 1.7], ["moss", 3.4]])
	for o in two: o.hp = 500.0; o.max_hp = 500.0
	game.use("stasis"); var frozen: Shardling = two[0] if two[0].state == "stasis" else two[1]; var other: Shardling = two[1] if frozen == two[0] else two[0]
	var at := frozen.pos
	run(1.0); check(frozen.pos.distance_to(at) < 0.01 and frozen.state == "stasis", "stasis freezes the target")
	frozen.pos = h.pos + Vector3(0, 0, -1.7); game.locked = frozen
	run(0.8, {attack = true})
	check(500.0 - frozen.hp > 44.0 and other.hp < 500.0, "hitting it shatters: extra damage and a blast (%.0f, %.0f)" % [500.0 - frozen.hp, 500.0 - other.hp])
	two = only([["moss", 3.0], ["moss", 9.0]])
	for o in two: o.hp = 500.0; o.max_hp = 500.0
	game.locked = two[0]; game.use("kinetic"); run(2.0)
	check(two[0].hp < 500.0 and two[1].hp < 500.0, "a hurled shardling hurts the one it hits")
	check(not game.use("kinetic"), "a power on cooldown does nothing")
	var pack := only([["moss", 5.0, -4.0], ["moss", 5.0, 4.0], ["moss", 9.0, 0.0]])
	for o in pack: o.hp = 500.0
	game.use("well"); run(1.8)
	check(pack[0].pos.distance_to(pack[1].pos) < 2.5, "a gravity well gathers the pack (%.1f m apart)" % pack[0].pos.distance_to(pack[1].pos))
	run(1.0); check(pack.all(func(o): return o.hp < 500.0), "and implodes on all of them")
	m = only([["moss", 5.0]])[0]; m.hp = 500.0
	game.use("echo"); var spot := h.pos
	run(3.8, {dir = Vector3(0, 0, 1), sprint = true})
	check(m.pos.distance_to(spot) < 4.0, "shardlings chase the echo, not the hunter")
	run(0.5); check(m.hp <= 456.1, "the echo explodes")
	m = only([["moss", 3.0]])[0]; m.hp = 5000.0
	check(not game.use("storm"), "the storm needs full resonance")
	game.resonance = 100.0; game.use("storm"); run(3.0)
	check(m.hp < 4850.0 and game.resonance == 0.0, "the storm strikes on its own")
	m = only([["moss", 4.0]])[0]; m.hp = 500.0; m.max_hp = 500.0; var z := h.pos.z
	game.move_dir = Vector3.ZERO; game.use("blink"); run(0.05)
	check(z - h.pos.z > 7.0 and m.hp <= 470.0 and h.pos.z < m.pos.z, "blink passes through a shardling and cuts it (%.1f m, %.0f)" % [z - h.pos.z, 500.0 - m.hp])
	m = only([["moss", 1.4]])[0]; provoke(m); run(0.02); game.use("blink"); run(0.3); check(h.hp == 150.0 and game.flow_t > 0.0, "blinking out of a bite at the last moment slows time")
	m = only([["tide", 12.0]])[0]; game.use("icewall"); check(game.powers.wall_t > 0.0, "the ice wall rises"); provoke(m); run(1.5)
	check(h.hp == 150.0 and game.shots.list.is_empty(), "it stops an orb")
	m = only([["moss", 8.0]])[0]; game.use("icewall"); var least := INF
	for i in 120: m.cooldown = 9.0; run(DT); m.pos.z = minf(m.pos.z + 0.1, 99.0); least = minf(least, h.pos.z - m.pos.z)
	check(least > 2.6, "nothing walks through it (%.1f m)" % least)
	var elder: Shardling = only([["boss", 12.0]])[0]; game.use("icewall"); elder.move = "charge"; elder._dir = Vector3(0, 0, 1); elder._enter("strike", 1.15); run(1.0)
	check(elder.state == "stunned" and game.powers.wall_t == 0.0 and h.hp == 150.0, "a charging elder breaks the wall and itself (%s)" % elder.state)
	elder = only([["boss", 9.0]])[0]; game.use("icewall"); provoke(elder, "slam"); run(1.5); check(h.hp == 150.0, "the wall shelters from a shock ring")
	only([["moss", 30.0]]); game.use("icewall"); run(6.0); check(game.powers.wall_t == 0.0 and not game.powers._wall.visible, "the wall melts in time")

func _defence() -> void:
	var m: Shardling = only([["moss", 1.4]])[0]
	provoke(m); run(0.4)
	check(h.hp >= 138.0 and h.hp < 141.0, "an unavoided bite does 12 (hp %.0f)" % h.hp)
	m = only([["moss", 1.6]])[0]
	run(0.1, {dodge = true}); check(game.flow_t == 0.0, "dodging at nothing earns nothing")
	m = only([["moss", 1.6]])[0]; provoke(m); run(0.15, {dodge = true, dir = Vector3.RIGHT})
	check(h.hp == 150.0 and game.flow_t > 0.0, "a dodge at the last moment avoids it and slows time")
	check(absf(h.stamina - 78.0) < 0.5, "a dodge costs 22 stamina")
	run(0.5); m.hp = 500.0; m._enter("stasis", 9.0); m.pos = h.pos + Vector3(0, 0, -1.7); m.state = "tethered"; game.locked = m; run(1.1, {attack = true})
	check(500.0 - m.hp >= 56.0, "the next hit lands twice as hard (%.0f)" % (500.0 - m.hp))
	m = only([["tide", 9.0]])[0]; m.hp = 500.0; provoke(m); run(0.1)
	var orb: Dictionary = game.shots.list[0]
	while orb.pos.distance_to(h.pos) > 6.2: run(DT)
	run(1.6, {attack = true})
	check(m.hp <= 454.0 and h.hp == 150.0, "swinging at an orb sends it back (enemy lost %.0f)" % (500.0 - m.hp))
	only([["moss", 30.0]])
	var farthest := 0.0; var tired := false
	for i in 200:
		run(0.1, {dir = Vector3.RIGHT, sprint = true})
		farthest = maxf(farthest, Vector2(h.pos.x, h.pos.z).length()); tired = tired or h.exhausted
	check(farthest <= Arena.ARENA_RADIUS + 0.01 and farthest > 80.0 and tired, "the arena edge holds and sprinting tires (%.1f m)" % farthest)

func _enemies() -> void:
	var two := only([["cinder", 8.0], ["moss", 9.5]])
	two[1].hp = 500.0; game.deal(two[0], 999.0, Color.WHITE, "power"); run(0.8)
	check(not two[0].alive and two[1].hp < 500.0, "a dying cinderbit explodes on its neighbours")
	var pack := only([["moss", 2.0], ["moss", 2.0, 1.0], ["moss", 2.0, -1.0], ["moss", 2.0, 2.0], ["moss", 2.0, -2.0]])
	for m in pack: m.cooldown = 0.0
	var most := 0
	for i in 240: h.hp = 150.0; run(DT); most = maxi(most, pack.filter(func(m): return m.threatening).size())
	check(most == 2, "no more than two attack at once in wave 1 (%d)" % most)
	var apart := INF
	for i in 5: for j in range(i + 1, 5): apart = minf(apart, pack[i].pos.distance_to(pack[j].pos))
	check(apart > 0.6, "bodies do not overlap (%.2f m)" % apart)

func _daze() -> void:
	print("dazed")
	var m: Shardling = only([["moss", 3.0]])[0]; m.hp = 9999.0; m._enter("windup", 0.5); game.daze_luck = 99.0
	game.deal(m, 5.0, Color.WHITE, "blade", Vector3.FORWARD * 3.0); check(m.state == "dazed" and not m.threatening, "a hit can break off an attack (%s)" % m.state)
	game.deal(m, 5.0, Color.WHITE, "blade", Vector3.FORWARD * 3.0); check(m.state == "dazed", "more hits do not wake it")
	run(1.3); check(m.state == "free", "it recovers (%s)" % m.state)
	game.deal(m, 5.0, Color.WHITE, "blade"); check(m.state != "dazed", "and cannot be dazed again at once")
	run(3.0); game.deal(m, 5.0, Color.WHITE, "burn"); check(m.state != "dazed", "fire does not daze")
	game.deal(m, 5.0, Color.WHITE, "blade"); check(m.state == "dazed", "later it can be")
	var b: Shardling = only([["boss", 6.0]])[0]; game.daze_luck = 99.0; b._enter("windup", 0.5); game.deal(b, 5.0, Color.WHITE, "blade", Vector3.FORWARD * 9.0); check(b.state == "windup", "elders shrug it off")
	m = only([["moss", 3.0]])[0]; m.hp = 1e9; game.daze_luck = 1.0; h.equip(0); var n := 0
	for i in 2000: m._steady = 0.0; m._enter("free"); game.deal(m, 5.0, Color.WHITE, "blade"); n += int(m.state == "dazed")
	check(n > 660 and n < 860, "well over a third of light saber hits do it (%d of 2000)" % n); game.daze_luck = 0.0

func _boss() -> void:
	var b: Shardling = only([["boss", 9.0]])[0]
	provoke(b, "slam"); run(1.5)
	check(h.hp >= 126.0 and h.hp < 131.0, "the slam's ring reaches a hunter who stands still (hp %.0f)" % h.hp)
	b = only([["boss", 9.0]])[0]; game.use("cable"); run(1.0)
	check(h.pos.distance_to(b.pos) < 4.5 and b.state != "tethered", "cable pulls the hunter to the boss (%.1f m)" % h.pos.distance_to(b.pos))
	b = only([["boss", 20.0]])[0]
	# Find a solid boulder and charge it.
	var rock := Vector3.ZERO
	for k in range(0, Arena._obs.size(), 4):
		if Arena._obs[k + 2] > 1.2 and Vector2(Arena._obs[k], Arena._obs[k + 1]).length() < 45.0: rock = Vector3(Arena._obs[k], 0, Arena._obs[k + 1]); break
	b.pos = Arena.grounded(rock + Vector3(9, 0, 0)); b.move = "charge"; b._dir = Vector3.LEFT; b._enter("strike", 1.15); run(1.0)
	check(rock != Vector3.ZERO and b.state == "stunned", "charging into a boulder stuns the boss (%s)" % b.state)
	b.phase = 0; b.hp = b.max_hp * 0.5; run(0.1)
	check(game.alive() == 4, "it calls three helpers when hurt")
	b.hp = 1.0; game.deal(b, 5.0, Color.WHITE, "blade")
	check(game.alive() == 0, "its brood falls with it")

func _elders() -> void:
	var f: Shardling = only([["fireboss", 9.0]])[0]
	game.deal(f, 100.0, Color.WHITE, "blade"); check(is_equal_approx(f.max_hp - f.hp, 55.0), "flames turn aside part of a blow (%.0f of 100)" % (f.max_hp - f.hp))
	check(Arena.in_lake(Arena.LAKE) and not Arena.in_lake(game.START), "the lake is wet and the start is dry")
	f.pos = Arena.grounded(Arena.LAKE); run(0.1)
	check(not f.ward and f.state == "stunned", "the lake puts the fire elder out and stuns it")
	f.pos = Arena.grounded(Vector3(0, 0, -20)); f.cooldown = 99.0; run(20.0); f.cooldown = 99.0; check(f.ward, "it catches fire again later")
	f = only([["fireboss", 14.0]])[0]; provoke(f, "meteor"); run(0.1)
	check(game.shots.zones.filter(func(z): return z.kind == "mark").size() == 6, "it calls down six meteors")
	run(1.3); check(h.hp < 150.0, "standing under one hurts (hp %.0f)" % h.hp)
	run(2.0); check(game.shots.zones.any(func(z): return z.kind == "scorch"), "and the ground keeps burning")
	f = only([["fireboss", 14.0]])[0]; provoke(f, "charge"); run(0.7)
	check(game.shots.zones.filter(func(z): return z.kind == "scorch").size() >= 3, "its charge leaves a trail of fire")
	var t: Shardling = only([["tideboss", 9.0]])[0]
	game.deal(t, 100.0, Color.WHITE, "blade"); check(is_equal_approx(t.max_hp - t.hp, 20.0), "the shell stops most of a blow")
	game.use("stasis"); check(t.ward_frozen, "stasis freezes the shell")
	game.deal(t, 30.0, Color.WHITE, "blade"); check(not t.ward and t.state == "stunned", "the next blow breaks it")
	t = only([["tideboss", 9.0]])[0]
	for i in 2: game.deal(t, 46.0, Color.WHITE, "returned")
	check(not t.ward, "two returned orbs break it too")
	t = only([["tideboss", 9.0]])[0]; provoke(t, "tide"); run(1.6)
	check(h.hp < 150.0, "its rings reach a hunter who stands still (hp %.0f)" % h.hp)
	t = only([["tideboss", 14.0]])[0]; provoke(t, "geyser"); run(1.2)
	check(h.hp < 150.0, "geysers rise under a hunter who stands still (hp %.0f)" % h.hp)
	game.powers.reset(); t.phase = 0; t.ward = false; t.hp = t.max_hp * 0.5; t._enter("free"); run(0.1); check(game.alive() == 3, "it calls its brood")

func _flow() -> void:
	fresh()
	var counts := []; var picks := 0
	for w in 12:
		if game.mode != "playing": break
		counts.append(game.alive())
		counts[-1] = game.left()
		for half in 2:
			for s: Shardling in game.monsters.duplicate(): s.damage(99999)
			run(1.0)
		run(2.0)
		if game.mode == "boon": picks += 1; game._choose("boon:" + game._offer[0].id)
	check(counts == [4, 12, 3, 14, 18, 3, 22, 22, 3] and picks == 8 and game.mode == "ended" and h.state == "victory", "nine waves %s, eight upgrades, then victory" % [counts])
	game._choose("endless"); check(game.mode == "playing" and game.wave == 10 and game.alive() > 0, "endless waves follow")
	h.hp = 5.0; h._set_state("move"); game._grace = 0.0; game.hurt_player(h.pos + Vector3.RIGHT, 12.0)
	check(game.mode == "ended" and h.state == "faint", "running out of health ends the run")
	fresh(); check(game.mode == "playing" and h.hp == 150.0 and game.alive() == 4 and game.boons.is_empty() and h.mods.damage == 1.0, "a new run resets everything")
	for b in Boons.LIST: Boons.apply(b.id, h.mods)
	check(h.mods.keys().filter(func(k): return h.mods[k] == Boons.BASE[k]).is_empty(), "every upgrade changes something")
	game._pause(true); var t: float = game.run_time; run(0.5); game._pause(false)
	check(game.run_time == t and game.mode == "playing", "pausing stops the clock and resuming returns to play")
