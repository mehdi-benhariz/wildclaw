extends SceneTree
## Sends real key and mouse events through the running game:  Godot --headless --path godot -s res://tests/test_input.gd

var game: Node
var h: Hunter
var failed := 0

func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	if not ok: failed += 1

## On a busy computer several physics steps share one drawn frame, and keys arrive only between those, so wait for one too.
func frames(n: int) -> void:
	await process_frame
	for i in n: await physics_frame

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)

func tap(k: Key) -> void: key(k, true); await frames(3); key(k, false); await frames(3)

func click(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; Input.parse_input_event(e)

## Press a menu button by its label.
func press(text: String) -> bool:
	for b: Button in game.hud.find_children("*", "Button", true, false):
		if b.text.begins_with(text) and b.is_visible_in_tree(): b.pressed.emit(); await frames(3); return true
	return false

func calm() -> void:
	for m in game.monsters: m.cooldown = 99.0
	h.hp = 150.0

func _initialize() -> void:
	Prefs.saves = false
	game = load("res://main.tscn").instantiate(); root.add_child(game); h = game.hunter
	await frames(20)
	check(await press("How to play") and await press("Back") and await press("Settings") and await press("Back"), "title pages open and return")
	check(await press("Enter the basin") and game.mode == "playing", "the start button starts a run")
	calm()
	var z := h.pos.z
	key(KEY_W, true); await frames(30); check(h.pos.z < z - 1.0, "W runs forward")
	key(KEY_SHIFT, true); await frames(20); check(h.sprinting, "Shift sprints"); key(KEY_SHIFT, false)
	key(KEY_W, false); await frames(20)
	var x := h.pos.x; key(KEY_D, true); await frames(25); key(KEY_D, false); check(h.pos.x > x + 0.5, "D runs right (facing north)"); await frames(20)
	await tap(KEY_SPACE); check(h.state == "dodge", "Space dodges"); await frames(50)
	click(MOUSE_BUTTON_LEFT, true); await frames(2); click(MOUSE_BUTTON_LEFT, false); await frames(2); check(h.state == "attack", "left click attacks"); await frames(80)
	click(MOUSE_BUTTON_RIGHT, true); await frames(50); var charging := h.state == "charge" and h.charge_level >= 1
	click(MOUSE_BUTTON_RIGHT, false); await frames(3); check(charging and h.attack_id == "charged", "right click charges and releases"); await frames(80)
	for w in 6: await tap([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6][w]); check(h.weapon == w, "%d takes the %s" % [w + 1, Weapons.LIST[w].name])
	click(MOUSE_BUTTON_WHEEL_DOWN, true); click(MOUSE_BUTTON_WHEEL_DOWN, false); await frames(3); check(h.weapon == 0, "the wheel goes to the next weapon")
	for p in [["stasis", KEY_R], ["kinetic", KEY_F], ["cable", KEY_E], ["well", KEY_G], ["echo", KEY_Q], ["blink", KEY_V], ["icewall", KEY_T]]:
		calm(); game.monsters[0].pos = h.pos + game.aim_flat() * 6.0; await tap(p[1])
		check(game.powers.left[p[0]] > 0.0, "%s works from its key" % p[0]); await frames(70)
	game.resonance = 100.0; await tap(KEY_X); check(game.powers.storm_t > 0.0, "X unleashes the storm")
	# The storm would go on killing whatever Tab picks.
	game.powers.reset(); calm()
	if game.alive() == 0: game.spawn("moss", h.pos + Vector3(0, 0, -6))
	await tap(KEY_TAB); check(game.locked != null, "Tab locks on")
	key(KEY_TAB, true); await frames(30); key(KEY_TAB, false); await frames(2); check(game.locked == null, "holding Tab lets go")
	var yaw: float = game.cam.yaw; var mm := InputEventMouseMotion.new(); mm.relative = Vector2(200, 0); Input.parse_input_event(mm); await frames(4)
	check(absf(angle_difference(yaw, game.cam.yaw)) > 0.2, "the mouse turns the camera")
	await tap(KEY_ESCAPE); check(game.mode == "paused" and paused, "Esc pauses")
	check(await press("Settings") and await press("Back") and await press("Resume") and game.mode == "playing" and not paused, "settings from pause, then resume")
	await tap(KEY_ESCAPE); await tap(KEY_ESCAPE); check(game.mode == "playing", "Esc again resumes")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT); await frames(2); check(game.mode == "paused", "leaving the window pauses"); await press("Resume")
	game.powers.reset(); game.shots.clear(); game._reserve.clear()
	for m in game.monsters.duplicate(): m.damage(99999)
	await frames(150); check(game.mode == "boon", "clearing the wave offers upgrades")
	await tap(KEY_2); check(game.mode == "playing" and game.wave == 2 and game.boons.size() == 1, "2 picks the second and the next wave starts")
	game._grace = 0.0; h._set_state("move"); h.hp = 1.0; game.powers.reset(); game.hurt_player(h.pos + Vector3.RIGHT, 50.0); await frames(5)
	check(game.mode == "ended" and await press("Try again") and game.wave == 1 and game.mode == "playing", "defeat, then try again")
	await tap(KEY_ESCAPE); check(await press("Leave run") and game.mode == "title", "leaving a run returns to the title")
	print("FAILED: %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)
