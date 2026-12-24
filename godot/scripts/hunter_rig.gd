class_name HunterRig
extends Node3D
## Hunter animation: catalog clips blended by hand, then spine and arm layers that put the blade
## on the authored stance. All maths happens in model space (feet at the origin, facing +Z).

const SCALE := 0.83
const LOCO := {"Walk_Loop": 1.7, "Jog_Fwd_Loop": 4.4, "Sprint_Loop": 7.0}
const SCRUBBED := ["Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Roll", "Hit_Chest", "Hit_Head", "Death01"]

var sword := Node3D.new()
var shield: Node3D
var _shield_w := 0.0
var _held := 0          # the weapon in hand
var _light := 0.3       # how brightly it glows
var offhand: MeshInstance3D
var _fingers: Array[Vector2i] = [] # left bone, right bone
var skel: Skeleton3D
var launcher := Vector3.ZERO
var _to_model: Transform3D
var _clips := {}      # name -> {anim, rot: [Vector2i(track, bone)], pos: track, still: [bone], len}
var _weight := {}
var _time := {}
var _order := PackedInt32Array()
var _upper := PackedInt32Array()
var _parent := PackedInt32Array()
var _lq: Array[Quaternion] = []
var _rest: Array[Quaternion] = []
var _lp := PackedVector3Array()
var _gq: Array[Quaternion] = []
var _gp := PackedVector3Array()
var _acc := PackedFloat32Array()
var _b := {}
var _hand_rest := {}
var _pelvis_rest := Vector3.ZERO
var _phase := 0.0
var _drawn := 0.0
var _models: Array[Node3D] = []
var _to_model_q: Quaternion

func _ready() -> void:
	var body: Node3D = load("res://baked/hunter.scn").instantiate()
	add_child(body)
	skel = body.get_node("Skeleton")
	# A thin light edge keeps the dark armour readable against the ground.
	var armour: StandardMaterial3D = (skel.get_node("Skin") as MeshInstance3D).mesh.surface_get_material(0)
	armour.rim_enabled = true; armour.rim = 0.7; armour.rim_tint = 0.2; armour.albedo_color = Color(1.25, 1.25, 1.3)
	_to_model = skel.transform
	_to_model_q = _to_model.basis.get_rotation_quaternion()
	var n := skel.get_bone_count()
	_lq.resize(n); _lp.resize(n); _gq.resize(n); _gp.resize(n); _acc.resize(n); _parent.resize(n)
	for i in n: _parent[i] = skel.get_bone_parent(i)
	var queue := Array(skel.get_parentless_bones())
	while queue:
		var i: int = queue.pop_front()
		_order.append(i); queue.append_array(skel.get_bone_children(i))
	for key in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]:
		_b[key] = skel.find_bone(key)
		if key != "pelvis": _upper.append(_b[key])
	for finger in ["index", "middle", "ring", "pinky", "thumb"]: for k in 3: var bone := "%s_%02d_" % [finger, k + 1]; _fingers.append(Vector2i(skel.find_bone(bone + "l"), skel.find_bone(bone + "r")))
	_reset_pose()
	_rest = _lq.duplicate()
	_fk(_order)
	_pelvis_rest = _gp[_b.pelvis]
	_hand_rest = {"r": _gq[_b.hand_r], "l": _gq[_b.hand_l]}
	var lib: AnimationLibrary = body.get_meta("clips")
	for name in lib.get_animation_list():
		var a := lib.get_animation(name)
		var c := {anim = a, rot = [], pos = -1, still = [], len = a.length}
		var animated := {}
		for t in a.get_track_count():
			var bone := skel.find_bone(a.track_get_path(t).get_concatenated_subnames())
			if bone < 0: continue
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D: c.rot.append(Vector2i(t, bone)); animated[bone] = true
			elif a.track_get_type(t) == Animation.TYPE_POSITION_3D and bone == _b.pelvis: c.pos = t
		# The importer drops tracks that never change, so those bones must return to their rest pose.
		for i in n: if not animated.has(i): c.still.append(i)
		_clips[String(name)] = c
		_weight[String(name)] = 1.0 if name == &"Idle_Loop" else 0.0
		_time[String(name)] = 0.0
	_build_sword()

func _reset_pose() -> void:
	for i in _lq.size():
		var r := skel.get_bone_rest(i)
		_lq[i] = r.basis.get_rotation_quaternion(); _lp[i] = r.origin

func _fk(bones: PackedInt32Array) -> void:
	for i in bones:
		var p := _parent[i]
		if p < 0:
			_gq[i] = _to_model_q * _lq[i]; _gp[i] = _to_model * _lp[i]
		else:
			_gq[i] = _gq[p] * _lq[i]; _gp[i] = _gp[p] + _gq[p] * _lp[i]

func _set_model_rot(i: int, q: Quaternion) -> void:
	_lq[i] = (_gq[_parent[i]].inverse() * q).normalized()

func equip(i: int) -> void:
	for k in _models.size(): _models[k].visible = k == i
	_held = i; shield.visible = Weapons.LIST[i].id == "aegis"

func _build_sword() -> void:
	add_child(sword); shield = Weapons.shield(); add_child(shield); offhand = Weapons.offhand(); add_child(offhand)
	for i in Weapons.LIST.size():
		var m := Weapons.build(i)
		sword.add_child(m); _models.append(m)
	equip(0)

func _tri(a: float, b: float, c: float, x: float) -> float:
	return 0.0 if x <= a or x >= c else smoothstep(a, b, x) if x < b else 1.0 - smoothstep(b, c, x)

## st: {grip, q, twist, bend, crouch}
func update(dt: float, state: String, state_t: float, speed: float, knock: String, dodge_k: float, st: Dictionary, glow_level: float) -> void:
	var want := {}
	var rate := 12.0
	match state:
		"move", "guard":
			var walk := _tri(0.12, 1.7, 4.2, speed)
			var jog := 0.0 if speed < 1.7 else smoothstep(1.7, 4.2, speed) if speed < 4.2 else 1.0 - smoothstep(6.0, 8.2, speed)
			var sprint := smoothstep(6.0, 8.2, speed)
			want = {"Sword_Idle" if _drawn > 0.5 else "Idle_Loop": 1.0 - smoothstep(0.12, 0.9, speed), "Walk_Loop": walk, "Jog_Fwd_Loop": jog, "Sprint_Loop": sprint}
			var sum := walk + jog + sprint
			if sum > 1e-3:
				var stride := 0.0
				for c in LOCO: stride += want[c] * LOCO[c] * _clips[c].len
				_phase = fposmod(_phase + dt * speed / (stride / sum), 1.0)
			for c in LOCO: _time[c] = _phase * _clips[c].len
		"attack", "charge", "victory":
			var cr := clampf(st.crouch * 1.8, 0.0, 1.0)
			want = {"Sword_Idle": 1.0 - cr, "Crouch_Idle_Loop": cr}
		"dodge":
			rate = 30.0; want = {"Roll": 1.0}; _time["Roll"] = 0.1 + dodge_k * 1.22
		"hit":
			rate = 30.0
			var c := "Hit_Head" if knock == "back" else "Hit_Chest"
			want = {c: 1.0}; _time[c] = state_t * (0.9 if knock == "back" else 1.0)
		"faint":
			rate = 20.0; want = {"Death01": 1.0}; _time["Death01"] = minf(state_t, 2.35)
		"air": want = {"Jump_Loop": 1.0}
		_: want = {"Idle_Loop": 1.0}

	var total := 0.0
	var k := 1.0 - exp(-rate * dt)
	for c: String in _clips:
		_weight[c] = lerpf(_weight[c], want.get(c, 0.0), k)
		if _weight[c] < 1e-3: _weight[c] = 0.0
		total += _weight[c]
		if c not in SCRUBBED: _time[c] = fposmod(_time[c] + dt, _clips[c].len)
	_sample(total)
	_fk(_order)

	# The simulation owns displacement: pin the pelvis over the origin.
	var pel: int = _b.pelvis
	var shift := Vector3(_pelvis_rest.x - _gp[pel].x, 0, _pelvis_rest.z - _gp[pel].z)
	_lp[pel] += _gq[_parent[pel]].inverse() * shift
	for i in _gp.size(): _gp[i] += shift

	# Spine takes the stance bend and twist over three vertebrae; the head counter-rotates.
	var part := Quaternion(Basis.from_euler(Vector3(st.bend / 3.0, st.twist / 3.0, 0)))
	for s in ["spine_01", "spine_02", "spine_03"]:
		var i: int = _b[s]
		_gq[i] = _gq[_parent[i]] * _lq[i]
		_set_model_rot(i, part * _gq[i])
		_gq[i] = _gq[_parent[i]] * _lq[i]
	_fk(_upper)
	_set_model_rot(_b.Head, Quaternion(Basis.from_euler(Vector3(-st.bend * 0.45, -st.twist * 0.55, 0))) * _gq[_b.Head])
	_fk(PackedInt32Array([_b.Head]))

	var frame := Quaternion(Basis.from_euler(Vector3(st.bend, st.twist, 0)))
	var origin := (_gp[_b.upperarm_l] + _gp[_b.upperarm_r]) * 0.5 + frame * Vector3(0, -0.5 * SCALE, 0)
	var target := 1.0 if state in ["attack", "charge", "guard"] else 0.0
	_drawn = lerpf(_drawn, target, 1.0 - exp(-(24.0 if target > _drawn else 18.0) * dt))
	var grip: Vector3 = origin + frame * (st.grip * SCALE)
	var sq: Quaternion = (frame * st.q).normalized()
	sword.transform = Transform3D(Basis(sq), grip)
	sword.visible = _drawn > 0.06
	if _drawn > 0.01: _solve_arm(grip, sq * Vector3.UP, _drawn)
	if shield.visible: _hold_shield(origin, frame, st.shield, dt)
	_light = lerpf(_light, glow_level, 1.0 - exp(-14.0 * dt)); Weapons.charge(_models[_held], _light)
	offhand.visible = sword.visible and Weapons.LIST[_held].id == "fangs"
	if offhand.visible: _hold_offhand(origin, frame, st); Weapons.charge(offhand, _light)
	# The left fist closes like the right one.
	if offhand.visible or shield.visible:
		for f: Vector2i in _fingers: var q := _lq[f.y]; _lq[f.x] = _lq[f.x].slerp(Quaternion(q.x, -q.y, -q.z, q.w), 1.0 if shield.visible else _drawn)
	launcher = _gp[_b.lowerarm_l].lerp(_gp[_b.hand_l], 0.9)

	for i in _order: skel.set_bone_pose_rotation(i, _lq[i])
	skel.set_bone_pose_position(pel, _lp[pel])

func _sample(total: float) -> void:
	_acc.fill(0.0)
	var pel: int = _b.pelvis
	var pos := Vector3.ZERO
	for c: String in _clips:
		var w: float = _weight[c] / maxf(total, 1e-4)
		if w <= 0.0: continue
		var clip: Dictionary = _clips[c]
		var a: Animation = clip.anim
		var t: float = clampf(_time[c], 0.0, clip.len - 1e-3)
		for tr: Vector2i in clip.rot:
			var i := tr.y
			var q := a.rotation_track_interpolate(tr.x, t)
			_acc[i] += w
			_lq[i] = q if _acc[i] <= w else _lq[i].slerp(q, w / _acc[i])
		for i: int in clip.still:
			_acc[i] += w
			_lq[i] = _rest[i] if _acc[i] <= w else _lq[i].slerp(_rest[i], w / _acc[i])
		pos += (a.position_track_interpolate(clip.pos, t) if clip.pos >= 0 else skel.get_bone_rest(pel).origin) * w
	_lp[pel] = pos

## The second dagger does what the first does, mirrored, so both cut together.
func _hold_offhand(origin: Vector3, frame: Quaternion, st: Dictionary) -> void:
	var q: Quaternion = st.q; var g: Vector3 = st.grip
	var turn := (frame * Quaternion(q.x, -q.y, -q.z, q.w)).normalized(); var at := origin + frame * (Vector3(maxf(-g.x, 0.12), g.y - 0.08, g.z + 0.04) * SCALE)
	_solve_arm(at, turn * Vector3.UP, _drawn, "l"); offhand.transform = Transform3D(Basis(turn), at)

## Strapped along the forearm at rest; `want` 1 brings it across the body, 2 punches it forward.
func _hold_shield(origin: Vector3, frame: Quaternion, want: float, dt: float) -> void:
	_shield_w = lerpf(_shield_w, want, 1.0 - exp(-30.0 * dt)); var w := clampf(_shield_w, 0.0, 1.0)
	var face := Quaternion(Vector3.UP, 0.12)
	var front := Transform3D(Basis(face), origin + face * Vector3(0.1, 0.34 * SCALE, 0.44 + 0.34 * clampf(_shield_w - 1.0, 0.0, 1.0)))
	if w > 0.01: _solve_arm(front.origin - front.basis.z * 0.12, front.basis * Vector3(0.35, 0.94, 0), w, "l")
	var elbow := _gp[_b.lowerarm_l]; var hand := _gp[_b.hand_l]; var y := (elbow - hand).normalized(); var z := Vector3(1, 0, 0.25)
	z = (z - y * z.dot(y)).normalized()
	shield.transform = Transform3D(Basis(y.cross(z), y, z), elbow.lerp(hand, 0.55) + z * 0.13).interpolate_with(front, w)
	var halo: StandardMaterial3D = shield.get_meta("halo"); halo.albedo_color.a = lerpf(halo.albedo_color.a, 0.12 if want >= 1.0 else 0.0, 1.0 - exp(-12.0 * dt))

## Two-bone IK for an arm, blended against the clip by w.
func _solve_arm(target: Vector3, handle: Vector3, w: float, s := "r") -> void:
	var out := -1.0 if s == "r" else 1.0
	var up: int = _b["upperarm_" + s]; var lo: int = _b["lowerarm_" + s]; var ha: int = _b["hand_" + s]
	var clip := [_lq[up], _lq[lo], _lq[ha]]
	var a := _gp[up]
	var f := target - a
	f -= handle * f.dot(handle)
	f = f.normalized() if f.length_squared() > 1e-6 else Vector3.BACK
	var wrist := target - f * 0.075
	var la := _gp[lo].distance_to(a); var lb := _gp[ha].distance_to(_gp[lo])
	var d := clampf(wrist.distance_to(a), 0.05, (la + lb) * 0.999)
	var dir := (wrist - a).normalized()
	var ca := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var pole := Vector3(0.35 * out, -0.55, -0.5)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var elbow := a + dir * ca * la + pole * sqrt(1.0 - ca * ca) * la
	_set_model_rot(up, Quaternion((_gp[lo] - a).normalized(), (elbow - a).normalized()) * _gq[up])
	_fk(PackedInt32Array([up, lo, ha]))
	_set_model_rot(lo, Quaternion((_gp[ha] - _gp[lo]).normalized(), (a + dir * d - _gp[lo]).normalized()) * _gq[lo])
	_fk(PackedInt32Array([lo, ha]))
	# Map the rest hand (fingers outward along X, thumb +Z) onto (reach, handle).
	var t := (handle - f * handle.dot(f)).normalized()
	var b0 := Basis(Vector3(out, 0, 0), Vector3.BACK, Vector3(out, 0, 0).cross(Vector3.BACK))
	var b1 := Basis(f, t, f.cross(t))
	_set_model_rot(ha, Quaternion((b1 * b0.transposed()).orthonormalized()) * (_hand_rest[s] as Quaternion))
	if w < 0.999:
		_lq[up] = clip[0].slerp(_lq[up], w); _lq[lo] = clip[1].slerp(_lq[lo], w); _lq[ha] = clip[2].slerp(_lq[ha], w)
