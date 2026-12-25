class_name Board
extends Control
## The in-play display, drawn directly each frame: vitals, powers, weapons, enemy bars, threat arrows and damage numbers.

const KEYS := {cable = "E", stasis = "R", kinetic = "F", well = "G", echo = "Q", blink = "V", icewall = "T", storm = "X"}
const PAD_KEYS := {cable = "RB", stasis = "D-up", kinetic = "B", well = "D-down", echo = "LT", blink = "RT", icewall = "Back", storm = "LS"}
const INK := Color(0.02, 0.06, 0.08, 0.62)
var game: Node
var numbers := []        # {at, text, color, t, x}
var font: Font
var bold: Font
var _hp := 150.0
var _aim_at := Vector2.ZERO
var _aim_r := 11.0

func number(at: Vector3, text: String, color: Color, big := false) -> void:
	if numbers.size() > 24: numbers.pop_front()
	numbers.append({at = at, text = text, color = color, t = 0.0, x = randf_range(-14, 14), big = big})

func _process(dt: float) -> void:
	if not visible: return
	for n in numbers: n.t += dt
	numbers = numbers.filter(func(n): return n.t < 0.8)
	_hp = lerpf(_hp, game.hunter.hp, 1.0 - exp(-5.0 * dt))
	queue_redraw()

func _text(at: Vector2, s: String, px: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, f: Font = null) -> void:
	f = f if f else font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == HORIZONTAL_ALIGNMENT_CENTER: at.x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT: at.x -= w
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5 if px > 17 else 3, Color(0, 0, 0, 0.65 * color.a))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _bar(r: Rect2, k: float, color: Color, ghost := 0.0) -> void:
	draw_rect(r.grow(2), INK)
	if ghost > k: draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ghost, 0, 1), r.size.y)), Color(1, 0.85, 0.7, 0.65))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0, 1), r.size.y)), color)

## For ranged weapons: a crosshair that slides onto the beast the next shot goes for, and the path of that shot.
func _aim(cam: Camera3D) -> void:
	var h: Hunter = game.hunter; var f: Shardling = game.focus if is_instance_valid(game.focus) and game.focus.alive else null
	var spot: Vector3 = f.get_global_transform_interpolated().origin + Vector3.UP * (f.aim.y - f.pos.y) if f else game.aim_point
	if cam.is_position_behind(spot): return
	var to := cam.unproject_position(spot); var want := 11.0
	if f: want = clampf(cam.unproject_position(spot + cam.global_basis.x * f.height * 0.55).distance_to(to), 16.0, 170.0)
	var k := 1.0 - exp(-18.0 * get_process_delta_time())
	_aim_at = to if _aim_at == Vector2.ZERO else _aim_at.lerp(to, k); _aim_r = lerpf(_aim_r, want, k)
	var busy := h.state in ["charge", "attack"]
	var c := Color.WHITE if f == null else Color("#ffd36b") if game.locked == f else Color(h.arms.color).lerp(Color.WHITE, 0.15)
	# The path, in dashes that thin out with distance.
	var from: Vector3 = h.get_global_transform_interpolated().origin + Vector3.UP * 1.25; var n := clampi(int(from.distance_to(spot) * 1.2), 4, 26)
	for i in range(1, n):
		var a := from.lerp(spot, (i + 0.0) / n); var b := from.lerp(spot, (i + 0.45) / n)
		if not cam.is_position_behind(a) and not cam.is_position_behind(b): draw_line(cam.unproject_position(a), cam.unproject_position(b), Color(c, 0.9 if busy else 0.5), lerpf(4.0, 2.0, float(i) / n), true)
	for pass_i in 2:
		var ink := Color(0, 0, 0, 0.55) if pass_i == 0 else c; var w := 5.0 if pass_i == 0 else 2.5
		if f:
			# Corner brackets, which close in as a shot charges.
			var r := _aim_r * (1.0 - 0.25 * h.charge_progress); var e := maxf(6.0, r * 0.35)
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var q := _aim_at + s * r; draw_polyline([q - Vector2(s.x * e, 0), q, q - Vector2(0, s.y * e)], ink, w, true)
		else:
			for s: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: draw_line(_aim_at + s * 6.0, _aim_at + s * 14.0, ink, w, true)
		draw_circle(_aim_at, 3.5 if pass_i == 0 else 2.2, ink)

func _draw() -> void:
	if game == null: return
	_world()
	var h: Hunter = game.hunter
	var top: float = h.mods.max_hp
	_bar(Rect2(24, 24, top * 2.0, 14), h.hp / top, Color("#ff5f6d"), maxf(_hp, h.hp + h.red) / top)
	_text(Vector2(30 + top * 2.0, 37), "%d" % ceili(h.hp), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, bold)
	_bar(Rect2(24, 44, 240, 7), h.stamina / 100.0, Color("#7a8a88") if h.exhausted else Color("#4fe3c1"))
	if h.hp < top * 0.3: _edges(Color(1, 0.1, 0.2, 0.16 + 0.1 * sin(Time.get_ticks_msec() * 0.008)))
	if game.flow_t > 0.0: _edges(Color(0.4, 0.9, 1.0, 0.22 * minf(1.0, game.flow_t * 3.0)))
	_text(Vector2(size.x - 24, 40), "%06d" % game.score, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, bold)
	_text(Vector2(size.x - 24, 62), ("Wave %d" % game.wave) + ("" if game.endless else " of %d" % game.WAVES) + "   %d left" % game.left(), 15, Color("#cfe5e2"), HORIZONTAL_ALIGNMENT_RIGHT)
	if game.combo > 1:
		_text(Vector2(size.x - 24, 104), "x%d" % game.combo, 34, Color("#ffd36b"), HORIZONTAL_ALIGNMENT_RIGHT, bold)
		draw_rect(Rect2(size.x - 104, 112, 80 * game.combo_left(), 3), Color("#ffd36b"))
	for m: Shardling in game.monsters:
		if m.boss and m.alive:
			var w := 520.0
			_text(Vector2(size.x * 0.5, 38), m.spec.name, 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bold)
			_bar(Rect2(size.x * 0.5 - w * 0.5, 48, w, 10), m.hp / m.max_hp, Color("#ffe27a") if m.state == "stunned" else Color(m.spec.color) if not m.ward else Color(m.spec.color).lerp(Color("#5b6b70"), 0.55))
			if m.ward: _text(Vector2(size.x * 0.5, 78), "Burning: lure it into the lake" if m.kind == "fireboss" else "Shell frozen: hit it" if m.ward_frozen else "Water shell: freeze it (%s) or send its orbs back" % (PAD_KEYS if game.using_pad else KEYS).stasis, 15, Color(m.spec.color).lerp(Color.WHITE, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
			if m.ward and m.kind == "fireboss": _lake()
			for k in [0.66, 0.33]: draw_rect(Rect2(size.x * 0.5 - w * 0.5 + w * k, 48, 2, 10), Color(0, 0, 0, 0.7))
	if h.arms.id == "aegis" and (h.stored > 0.0 or h.state == "guard"):
		var c := Vector2(size.x * 0.5 - 70, size.y - 112); _bar(Rect2(c, Vector2(140, 5)), h.stored / 110.0, Color(h.arms.color)); _text(c + Vector2(70, -6), "Stored force", 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_weapons(h); _powers()

## Shows the way to the lake: over it when in view, else at the edge of the screen.
func _lake() -> void:
	var cam: Camera3D = game.cam; var at := Arena.LAKE + Vector3.UP * 2.0; var p := cam.unproject_position(at); var behind := cam.is_position_behind(at)
	var c := Color("#5fd4ff"); var mid := size * 0.5
	if behind or not Rect2(Vector2(40, 100), size - Vector2(80, 220)).has_point(p):
		var d := (mid - p if behind else p - mid).normalized(); p = mid + d * Vector2(size.x * 0.44, size.y * 0.3)
	draw_circle(p, 6, c); draw_colored_polygon([p + Vector2(0, -15), p + Vector2(-5.4, -2.5), p + Vector2(5.4, -2.5)], c)
	_text(p + Vector2(0, 24), "Lake %dm" % int(Arena.LAKE.distance_to(game.hunter.pos)), 13, c, HORIZONTAL_ALIGNMENT_CENTER, bold)

func _edges(c: Color) -> void:
	var clear := Color(c, 0.0); var d := 130.0; var s := size
	draw_polygon([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x - d, d), Vector2(d, d)], [c, c, clear, clear])
	draw_polygon([Vector2(0, s.y), Vector2(s.x, s.y), Vector2(s.x - d, s.y - d), Vector2(d, s.y - d)], [c, c, clear, clear])
	draw_polygon([Vector2.ZERO, Vector2(0, s.y), Vector2(d, s.y - d), Vector2(d, d)], [c, c, clear, clear])
	draw_polygon([Vector2(s.x, 0), s, Vector2(s.x - d, s.y - d), Vector2(s.x - d, d)], [c, c, clear, clear])

func _weapons(h: Hunter) -> void:
	for i in Weapons.LIST.size():
		var w: Dictionary = Weapons.LIST[i]; var on := i == h.weapon
		var y := size.y - 30.0 - (Weapons.LIST.size() - 1 - i) * 24.0
		if on: draw_rect(Rect2(20, y - 17, 170, 23), INK); draw_rect(Rect2(20, y - 17, 3, 23), Color(w.color))
		_text(Vector2(32, y), "%d" % (i + 1), 14, Color(w.color), HORIZONTAL_ALIGNMENT_LEFT, bold)
		_text(Vector2(52, y), w.name, 15, Color.WHITE if on else Color(1, 1, 1, 0.8))

func _powers() -> void:
	var names: Array = Powers.LIST.keys(); var gap := 62.0
	var x := size.x * 0.5 - gap * (names.size() - 1) * 0.5
	for i in names.size():
		var k: String = names[i]; var c := Vector2(x + i * gap, size.y - 52.0); var p: Dictionary = Powers.LIST[k]
		var color := Color(p.color); var full: float = 1.0
		if k == "storm": full = game.resonance / 100.0
		elif game.powers.left[k] > 0.0: full = 1.0 - game.powers.left[k] / maxf(0.01, game.powers.cooldown(k))
		var ready: bool = full >= 0.999
		draw_circle(c, 25, INK)
		if ready: draw_circle(c, 22, Color(color, 0.22 + (0.18 * absf(sin(Time.get_ticks_msec() * 0.005)) if k == "storm" else 0.0)))
		draw_arc(c, 24, -PI / 2, -PI / 2 + TAU * clampf(full, 0, 1), 36, color if ready else Color(color, 0.6), 3.0, true)
		_glyph(k, c, color if ready else Color(1, 1, 1, 0.35))
		_text(c + Vector2(0, 41), (PAD_KEYS if game.using_pad else KEYS)[k], 13, Color.WHITE if ready else Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, bold)

func _glyph(k: String, c: Vector2, col: Color) -> void:
	match k:
		"cable": draw_line(c + Vector2(-9, 9), c + Vector2(4, -4), col, 2.5, true); draw_arc(c + Vector2(5, -5), 6, PI * 0.9, PI * 2.4, 14, col, 2.5, true)
		"stasis": for i in 3: var d := Vector2.from_angle(i * PI / 3 + PI / 6) * 11; draw_line(c - d, c + d, col, 2.5, true)
		"kinetic": draw_line(c + Vector2(-10, 0), c + Vector2(7, 0), col, 2.5, true); draw_colored_polygon([c + Vector2(11, 0), c + Vector2(3, -7), c + Vector2(3, 7)], col)
		"well": for r in [4.0, 8.0, 12.0]: draw_arc(c, r, r * 0.5, r * 0.5 + 4.6, 20, col, 2.0, true)
		"echo": for o in [[-4.0, 0.45], [4.0, 1.0]]: draw_circle(c + Vector2(o[0], -6), 4, Color(col, col.a * o[1])); draw_line(c + Vector2(o[0], -1), c + Vector2(o[0], 10), Color(col, col.a * o[1]), 5, true)
		"blink":
			for o in [[-9.0, 0.35], [-2.0, 0.65], [5.0, 1.0]]: draw_polyline([c + Vector2(o[0] - 2, -8), c + Vector2(o[0] + 6, 0), c + Vector2(o[0] - 2, 8)], Color(col, col.a * o[1]), 2.5, true)
		"icewall":
			for o in [[-8.0, 5.0], [0.0, 11.0], [8.0, 7.0]]: draw_colored_polygon([c + Vector2(o[0], -o[1]), c + Vector2(o[0] + 4, -o[1] + 6), c + Vector2(o[0] + 3.5, 10), c + Vector2(o[0] - 3.5, 10), c + Vector2(o[0] - 4, -o[1] + 6)], col)
		"storm": draw_colored_polygon([c + Vector2(3, -12), c + Vector2(-7, 2), c + Vector2(-1, 2), c + Vector2(-3, 12), c + Vector2(7, -2), c + Vector2(1, -2)], col)

func _world() -> void:
	var cam: Camera3D = game.cam; var mid := size * 0.5
	var aimed: Shardling = game.target() if game.mode == "playing" else null
	for m: Shardling in game.monsters:
		if not m.alive: continue
		var at := m.get_global_transform_interpolated().origin + Vector3.UP * (m.height * 1.35 + 0.15)
		var behind := cam.is_position_behind(at); var p := cam.unproject_position(at)
		var seen := not behind and Rect2(Vector2.ZERO, size).has_point(p)
		if seen and not m.boss:
			var w := 58.0 if m.elite else 40.0
			if m.hurt_t > 0.0 or m == aimed or m.elite: _bar(Rect2(p - Vector2(w * 0.5, 0), Vector2(w, 4)), m.hp / m.max_hp, Color(m.spec.color) if not m.elite else Color("#c79bff"))
			if m == aimed:
				var c := Color("#ffd36b") if game.locked == m else Color(1, 1, 1, 0.85); var q := p - Vector2(0, 13)
				draw_colored_polygon([q + Vector2(0, 6), q + Vector2(-6, -3), q + Vector2(6, -3)], c)
				if game.locked == m: _text(q - Vector2(0, 8), "LOCKED", 11, c, HORIZONTAL_ALIGNMENT_CENTER, bold)
			if m.state == "windup": _text(p - Vector2(0, 16), "!", 26, Color("#ff5a4e"), HORIZONTAL_ALIGNMENT_CENTER, bold)
		elif not seen and (m.threatening or game.left() <= 3):
			# Point at attackers outside the view, and at the last few stragglers.
			var d := (mid - p if behind else p - mid).normalized()
			var e := mid + d * Vector2(size.x * 0.42, size.y * 0.36); var s := d.orthogonal() * 9.0
			draw_colored_polygon([e + d * 16, e + s, e - s], Color("#ff5a4e") if m.threatening else Color(1, 1, 1, 0.45))
	if game.mode == "playing" and game.hunter.arms.ranged: _aim(cam)
	for n in numbers:
		if cam.is_position_behind(n.at): continue
		var a := clampf((0.8 - n.t) * 3.0, 0, 1)
		_text(cam.unproject_position(n.at) + Vector2(n.x, -n.t * 46.0), n.text, 28 if n.big else 18, Color(n.color, a), HORIZONTAL_ALIGNMENT_CENTER, bold)
