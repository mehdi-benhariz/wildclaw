class_name FrameProbe
extends Node
## Splits every frame into physics, process, draw and "outside" (waiting for the display or the OS).
## The first/last pair brackets every other node by running at the extreme priorities.

class Edge extends Node:
	var on_process: Callable
	var on_physics: Callable
	func _init(priority: int) -> void: process_priority = priority; process_physics_priority = priority
	func _process(_dt: float) -> void: on_process.call()
	func _physics_process(_dt: float) -> void: on_physics.call()

var rows := []          # [frame ms, physics ms, process ms, draw ms, pipelines compiled, second]
var _phys := 0
var _proc := 0
var _draw := 0
var _mark := 0
var _last := 0
var _pipes := 0
var _began := Time.get_ticks_usec()

func _ready() -> void:
	var a := Edge.new(-100000); var b := Edge.new(100000)
	a.on_physics = func(): _mark = Time.get_ticks_usec()
	b.on_physics = func(): _phys += Time.get_ticks_usec() - _mark
	a.on_process = func(): _frame(); _mark = Time.get_ticks_usec()
	b.on_process = func(): _proc = Time.get_ticks_usec() - _mark
	add_child(a); add_child(b)
	RenderingServer.frame_pre_draw.connect(func(): _draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): _draw = Time.get_ticks_usec() - _draw)

func _frame() -> void:
	var now := Time.get_ticks_usec(); var pipes := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW]:
		pipes += RenderingServer.get_rendering_info(k)
	if _last: rows.append([(now - _last) / 1000.0, _phys / 1000.0, _proc / 1000.0, _draw / 1000.0, pipes - _pipes, (now - _began) / 1e6])
	_last = now; _pipes = pipes; _phys = 0

func report() -> Dictionary:
	var out := {}
	var names := ["frame", "physics", "process", "draw"]
	for c in 4:
		var v := rows.map(func(r): return r[c]); v.sort()
		out[names[c]] = "p50 %.2f p99 %.2f max %.1f" % [v[v.size() / 2], v[int(v.size() * 0.99)], v[-1]]
	var slow := rows.filter(func(r): return r[0] > 12.5)
	out.slow = "%d of %d" % [slow.size(), rows.size()]
	out.worst = slow.slice(0, 24).map(func(r): return "%.1fs f%.0f phy%.1f pro%.1f draw%.1f pipe%d" % [r[5], r[0], r[1], r[2], r[3], r[4]])
	return out
