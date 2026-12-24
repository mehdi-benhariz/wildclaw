extends Node
## `-- --bench [--shots=DIR] [--seconds=N]`: a bot plays, then prints performance and exits.

var game: Node
var shots := ""
var seconds := 25.0
var _t := 0.0
var _frames := PackedFloat32Array()
var _gpu := PackedFloat32Array()
var probe := FrameProbe.new()
var _taken := 0
var _tick := 0

func _ready() -> void:
	game = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.trim_prefix("--shots=")
		if a.begins_with("--seconds="): seconds = float(a.trim_prefix("--seconds="))
	if "--vsync" not in OS.get_cmdline_user_args(): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	game.bot = _bot
	if "--fullscreen" in OS.get_cmdline_user_args():
		get_window().mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		get_viewport().scaling_3d_scale = 1280.0 / get_window().size.x
		await get_tree().create_timer(2.0).timeout
	await _shot("title")
	game.start()
	add_child(probe)

func _shot(name: String) -> void:
	if not shots: return
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, name])

func _bot(i: Dictionary) -> void:
	_tick += 1
	var t: Shardling = game.target()
	if t == null:
		for m in game.monsters: if m.alive and (t == null or m.pos.distance_to(game.hunter.pos) < t.pos.distance_to(game.hunter.pos)): t = m
	if t == null: return
	var d: Vector3 = t.pos - game.hunter.pos; d.y = 0
	i.dir = d.normalized() if d.length() > 1.2 else d.normalized() * 0.05
	i.sprint = d.length() > 7.0
	i.attack = d.length() < 2.4 and _tick % 9 == 0
	if _tick % 400 == 100: i.dodge = true
	if _tick % 330 == 50: game.use("stasis")
	if _tick % 330 == 160: game.use("kinetic")
	if _tick % 330 == 270: game.use("cable")
	if _tick % 700 == 400: game.use("well")
	if _tick % 900 == 600: game.use("echo")
	if game.resonance >= 100.0: game.use("storm")
	if _tick % 500 == 0: game._switch(game.hunter.weapon + 1)
	i.heavy = _tick % 240 == 0; i.heavy_held = _tick % 240 < 60

func _process(dt: float) -> void:
	if game.mode == "title": return
	_t += dt
	if game.mode == "boon": game._choose("boon:" + game._offer[0].id)
	if _t > 2.0:
		_frames.append(dt * 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if shots and _taken < 6 and _t > 1.0 + _taken * 2.3: _taken += 1; _shot("play%d" % _taken)
	if _t >= seconds or game.mode == "ended": _report()

func _report() -> void:
	set_process(false)
	await _shot("end")
	_frames.sort()
	print("BENCH ", JSON.stringify({
		mode = game.mode, wave = game.wave, kills = game.kills, hp = game.hunter.hp, score = game.score, seconds = _t,
		resolution = str(get_window().size), fps_avg = 1000.0 / _avg(_frames), frame_p99_ms = _frames[int(_frames.size() * 0.99)] if _frames else 0,
		focused = get_window().has_focus(), probe = probe.report(), gpu_ms = _avg(_gpu), refresh_hz = DisplayServer.screen_get_refresh_rate(get_window().current_screen),
		draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), tris = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		texture_mb = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, buffer_mb = Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, video_mb = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}))
	get_tree().quit()

func _avg(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a: s += v
	return s / maxf(1.0, a.size())
