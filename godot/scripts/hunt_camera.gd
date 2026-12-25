class_name HuntCamera
extends Camera3D
## Over-the-shoulder orbit camera with soft lock-on, collision, shake and FOV kicks.

var yaw := PI
var pitch := 0.2
var sensitivity := 1.0
var shake_scale := 1.0
var _rested := 0.0
var _look := Vector2.ZERO
var _dist := 5.8
var _boom := 5.8
var _boom_v := 0.0
var _floor := -100.0
var _focus := Vector3.ZERO
var _look_at := Vector3.ZERO
var _trauma := 0.0
var _lock := 0.0
var _time := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.1; far = 1200.0; fov = 60.0

func add_look(v: Vector2) -> void: _look += v
func shake(a: float) -> void: _trauma = minf(1.0, _trauma + a)

## Drift toward something being shot at, unless the player is steering.
func lean(dt: float, at: Vector3) -> void:
	var d := at - global_position
	if _rested > 0.25: yaw = lerp_angle(yaw, atan2(d.x, d.z), 1.0 - exp(-2.5 * dt))

func snap(target: Vector3, y: float) -> void:
	yaw = y; pitch = 0.2; _focus = target; _look_at = Vector3.ZERO; _dist = 5.8; _boom = 5.8; _boom_v = 0.0; _floor = Arena.height(target.x, target.z)

func follow(dt: float, target: Vector3, lock: Variant, lock_dist: float, sprinting: bool, charge: float, travel := Vector3.ZERO) -> void:
	_time += dt
	yaw -= _look.x * 0.0022 * sensitivity
	pitch += _look.y * 0.0022 * sensitivity
	_rested = 0.0 if _look != Vector2.ZERO else _rested + dt
	_look = Vector2.ZERO
	# With the mouse at rest, swing gently behind a hunter who runs sideways. Never turn for one running at the camera.
	if lock == null and _rested > 1.0 and travel.length() > 3.0:
		var off := angle_difference(yaw, atan2(travel.x, travel.z))
		if absf(off) < 2.4: yaw += sin(off) * 1.3 * dt
	_lock = lerpf(_lock, 1.0 if lock != null else 0.0, 1.0 - exp(-6.0 * dt))
	if lock != null:
		var d: Vector3 = lock - target
		yaw = lerp_angle(yaw, atan2(d.x, d.z), (1.0 - exp(-4.0 * dt)) * _lock)
		var want := clampf(-atan2(lock.y - (target.y + 1.6), maxf(5.0, Vector2(d.x, d.z).length())) + 0.2, -0.45, 1.05)
		pitch += (want - pitch) * (1.0 - exp(-2.5 * dt)) * _lock
	pitch = clampf(pitch, -0.45, 1.05)
	_dist = lerpf(_dist, 5.8 + clampf((26.0 - lock_dist) / 26.0, 0, 1) * 2.2, 1.0 - exp(-3.0 * dt))
	_focus = _focus.lerp(target, 1.0 - exp(-12.0 * dt))
	var dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	var f := _focus + Vector3(-cos(yaw) * 0.85, 1.6, sin(yaw) * 0.85)
	# Find where the view is blocked, narrow it down exactly, then glide there: in quickly, out slowly.
	# Snapping between a few fixed distances is what used to make the camera stutter near rocks and slopes.
	var clear := _dist
	for i in range(1, 17):
		if not Arena.blocks(f - dir * _dist * i / 16.0): continue
		var lo := _dist * (i - 1) / 16.0; var hi := _dist * i / 16.0
		for k in 6:
			var mid := (lo + hi) * 0.5
			if Arena.blocks(f - dir * mid): hi = mid
			else: lo = mid
		clear = maxf(1.2, lo - 0.1); break
	# Critically damped spring: no sudden change of speed in either direction.
	var w := 14.0 if clear < _boom else 4.0
	var x := _boom - clear; var k := (_boom_v + w * x) * dt; var e := exp(-w * dt)
	_boom_v = (_boom_v - w * k) * e; _boom = clampf(clear + (x + k) * e, 1.0, 9.0)
	var p := f - dir * _boom
	_floor = lerpf(_floor, Arena.height(p.x, p.z) + 0.45, 1.0 - exp(-14.0 * dt))
	p.y = maxf(p.y, maxf(_floor, Arena.height(p.x, p.z) + 0.2))
	var look := f + dir * 4.0
	if lock != null: look = look.lerp(lock, 0.25 * _lock)
	_look_at = look if _look_at == Vector3.ZERO else _look_at.lerp(look, 1.0 - exp(-18.0 * dt))
	_trauma = maxf(0.0, _trauma - dt * 1.4)
	var s := _trauma * _trauma * shake_scale; var t := _time * 38.0
	p += Vector3((sin(t * 1.1) + sin(t * 2.3) * 0.5) * 0.35, (sin(t * 1.7 + 1.0) + sin(t * 3.1) * 0.5) * 0.3, 0) * s
	look_at_from_position(p, _look_at)
	fov = lerpf(fov, 60.0 + (5.0 if sprinting else 0.0) - charge * 4.0, 1.0 - exp(-6.0 * dt))

func orbit(dt: float, center: Vector3) -> void:
	_time += dt
	var a := _time * 0.08
	var p := center + Vector3(sin(a) * 20.0, 0, cos(a) * 20.0)
	p.y = maxf(Arena.height(p.x, p.z) + 2.0, center.y + 7.4)
	look_at_from_position(p, center)
