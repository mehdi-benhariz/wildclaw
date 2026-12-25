class_name Hud
extends CanvasLayer
## Menus, banners and the settings and help pages. The in-play display lives in board.gd.

signal chosen(id: String)

const HELP := [
	["Move / look", "WASD, mouse", "Sticks"], ["Attack", "Left click", "X"], ["Charged attack (shield: block)", "Hold right click", "Y"],
	["Dodge / leap", "Space (while sprinting: leap)", "A"], ["Sprint", "Shift", "LB"], ["Weapons", "1 to 6, mouse wheel", "D-pad left / right"],
	["Lock on", "Tab (again: next, hold: off)", "RS"], ["Cable, Stasis, Kinetic", "E, R, F", "RB, D-up, B"], ["Gravity well, Echo, Storm", "G, Q, X", "D-down, LT, LS"], ["Blink, Ice Wall", "V, T", "RT, Back"],
]
const TIPS := [
	"Dodge just as a blow lands to slow time. Your next hit then strikes twice as hard.",
	"A hit may leave a shardling reeling and break off its attack. Charged hits do it most.",
	"Freeze a shardling, then hit it: it shatters and wounds its neighbours.",
	"With the Arc Caster, brackets show the beast your bolt will go for. Turn to pick another, or lock on.",
	"Swing a melee weapon at an orb to send it back.",
	"Cinderbits explode when they die. Finish them inside a crowd.",
	"Raise the shield just before a blow lands to turn it back on its owner.",
	"An elder that charges into a boulder, or your ice wall, stuns itself.",
	"Water puts out the Cinderwing. Stasis freezes the Tidehorn's shell, ready to break.",
]
var game: Node
var board := Board.new()
var _banner := Label.new()
var _toast := Label.new()
var _sub := Label.new()
var _fps := Label.new()
var _hurt := ColorRect.new()
var _shade := ColorRect.new()
var _panel := VBoxContainer.new()
var _back: Callable
var _tw := {}

func _ready() -> void:
	var font: Font = load("res://assets/fonts/Figtree-VF.subset.woff2"); var bold := FontVariation.new()
	bold.base_font = load("res://assets/fonts/Sora-VF.subset.woff2"); bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = _theme(font, bold); add_child(root)
	board.game = game; board.font = font; board.bold = bold
	for c: Control in [board, _hurt, _shade]: c.set_anchors_preset(Control.PRESET_FULL_RECT); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(c)
	_hurt.color = Color(1, 0.1, 0.2, 0); _shade.color = Color(0.02, 0.05, 0.06, 0.62)
	for l in [[_banner, 0.0, 92.0, 28], [_sub, 0.0, 128.0, 17], [_toast, 1.0, -142.0, 18]]:
		var lab: Label = l[0]
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lab.anchor_right = 1.0; lab.anchor_top = l[1]; lab.anchor_bottom = l[1]; lab.offset_top = l[2]
		lab.add_theme_font_size_override("font_size", l[3]); lab.add_theme_constant_override("outline_size", 6); lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		lab.modulate.a = 0.0; lab.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(lab)
	_banner.add_theme_font_override("font", bold)
	_fps.anchor_left = 0.5; _fps.offset_top = 4; _fps.add_theme_font_size_override("font_size", 12); root.add_child(_fps)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER); _panel.grow_horizontal = Control.GROW_DIRECTION_BOTH; _panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.alignment = BoxContainer.ALIGNMENT_CENTER; _panel.add_theme_constant_override("separation", 10); root.add_child(_panel)

func _theme(font: Font, bold: Font) -> Theme:
	var t := Theme.new(); t.default_font = font; t.default_font_size = 17
	for s in [["normal", Color(0.05, 0.12, 0.14, 0.88), Color(1, 1, 1, 0.14)], ["hover", Color(0.09, 0.24, 0.27, 0.95), Color("#35e9ff")], ["pressed", Color(0.05, 0.3, 0.34, 1), Color("#35e9ff")], ["focus", Color(0, 0, 0, 0), Color("#35e9ff")]]:
		var b := StyleBoxFlat.new(); b.bg_color = s[1]; b.border_color = s[2]; b.set_border_width_all(2 if s[0] == "focus" else 1); b.set_corner_radius_all(6); b.set_content_margin_all(10); b.content_margin_left = 18; b.content_margin_right = 18
		t.set_stylebox(s[0], "Button", b)
	for s in ["normal", "hover", "pressed", "hover_pressed"]: t.set_stylebox(s, "CheckButton", StyleBoxEmpty.new())
	t.set_font("font", "Button", bold); t.set_font_size("font_size", "Button", 16)
	return t

func _process(_dt: float) -> void:
	_fps.visible = Prefs.data.show_fps
	if _fps.visible: _fps.text = "%d fps" % Engine.get_frames_per_second()

# ── pages ──────────────────────────────────────────────────────────────

func _page(title: String, sub := "", dim := true) -> void:
	for c in _panel.get_children(): _panel.remove_child(c); c.queue_free()
	_panel.show(); _shade.visible = dim; _banner.modulate.a = 0.0; _sub.modulate.a = 0.0
	for t in [_banner, _sub]: if _tw.has(t): _tw[t].kill()
	if title: _line(title, 46, true)
	if sub: _line(sub, 17)

func _line(text: String, px: int, heavy := false, color := Color.WHITE) -> Label:
	var l := Label.new(); l.text = text; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_font_size_override("font_size", px); l.add_theme_color_override("font_color", color)
	if heavy: l.add_theme_font_override("font", board.bold)
	_panel.add_child(l)
	return l

func _button(text: String, act: Callable, focus := false) -> Button:
	var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(280, 0); b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): game.sfx("uiConfirm"); act.call())
	b.mouse_entered.connect(b.grab_focus); _panel.add_child(b)
	if focus: b.grab_focus()
	return b

func _menu(items: Array) -> void:
	for i in items.size(): _button(items[i][1], chosen.emit.bind(items[i][0]), i == 0)

func title() -> void:
	board.hide(); _back = title
	_page("WILDCLAW", "Shardbound" + ("     Best %06d, wave %d" % [Prefs.data.best, Prefs.data.best_wave] if Prefs.data.best else ""))
	_menu([["start", "Enter the basin"]]); _button("How to play", help); _button("Settings", settings); _menu_quit()

func _menu_quit() -> void: _button("Quit", chosen.emit.bind("quit"))

func pause() -> void:
	_back = pause
	_page("PAUSED"); _menu([["resume", "Resume"]]); _button("How to play", help); _button("Settings", settings)
	_button("Restart run", chosen.emit.bind("start")); _button("Leave run", chosen.emit.bind("title"))

func over(won: bool, lines: String, best: bool) -> void:
	_page("THE BASIN IS QUIET" if won else "SIGNAL LOST", lines)
	if best: _line("New best score", 18, true, Color("#ffd36b"))
	if not won: _line(TIPS.pick_random(), 15, false, Color("#cfe5e2"))
	if won: _menu([["endless", "Keep going: endless waves"], ["start", "New run"], ["title", "Title screen"]])
	else: _menu([["start", "Try again"], ["title", "Title screen"]])

func help() -> void:
	_page("HOW TO PLAY")
	var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 34); g.add_theme_constant_override("v_separation", 3); g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; _panel.add_child(g)
	for row in [["", "Keyboard and mouse", "Gamepad"]] + HELP:
		for i in 3: var l := Label.new(); l.text = row[i]; l.add_theme_font_size_override("font_size", 15); l.modulate.a = 1.0 if i or not row[0] else 0.75; g.add_child(l)
	for t in TIPS: _line(t, 15, false, Color("#a9e8df"))
	_button("Back", _back, true)

func settings() -> void:
	_page("SETTINGS")
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 30); g.add_theme_constant_override("v_separation", 8); g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; _panel.add_child(g)
	for s in [["sensitivity", "Look sensitivity", 0.2, 3.0], ["music", "Music", 0.0, 1.0], ["sound", "Sound effects", 0.0, 1.0], ["shake", "Screen shake", 0.0, 1.0], ["sharpness", "3D resolution", 0.5, 1.0]]:
		var l := Label.new(); l.text = s[1]; g.add_child(l)
		var v := HSlider.new(); v.min_value = s[2]; v.max_value = s[3]; v.step = 0.05; v.value = Prefs.data[s[0]]; v.custom_minimum_size = Vector2(240, 24); g.add_child(v)
		v.value_changed.connect(func(x: float): Prefs.data[s[0]] = x; game.apply_prefs())
	for s in [["invert_y", "Invert vertical look"], ["auto_camera", "Camera turns with you when the mouse rests"], ["fullscreen", "Full screen"], ["glow", "Glow around bright effects"], ["show_fps", "Show frame rate"]]:
		var l := Label.new(); l.text = s[1]; g.add_child(l)
		var c := CheckButton.new(); c.button_pressed = Prefs.data[s[0]]; g.add_child(c)
		c.toggled.connect(func(on: bool): Prefs.data[s[0]] = on; game.apply_prefs())
	_button("Back", func(): Prefs.save(); _back.call(), true)

## Three upgrade cards; emits "boon:<id>".
func boons(offer: Array, taken: Dictionary) -> void:
	_page("CHOOSE A SHARD", "Click one, or press 1, 2 or 3")
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); _panel.add_child(row)
	for i in offer.size():
		var b: Dictionary = offer[i]; var have: int = taken.get(b.id, 0)
		var c := Button.new(); c.custom_minimum_size = Vector2(250, 150); c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.add_theme_font_override("font", board.font); c.add_theme_font_size_override("font_size", 18)
		c.text = "%d.  %s%s\n\n%s" % [i + 1, b.name, "  (have %d)" % have if have else "", b.text]
		c.pressed.connect(func(): chosen.emit("boon:" + b.id)); c.mouse_entered.connect(c.grab_focus); row.add_child(c)
		if i == 0: c.grab_focus()

func play() -> void: _panel.hide(); _shade.hide(); board.show()

func _fade(l: Label, text: String, hold: float) -> void:
	if _tw.has(l): _tw[l].kill()
	l.text = text; l.modulate.a = 1.0
	_tw[l] = l.create_tween(); _tw[l].tween_interval(hold); _tw[l].tween_property(l, "modulate:a", 0.0, 0.5)

func banner(head: String, sub: String) -> void: _fade(_banner, head, 2.4); _fade(_sub, sub, 2.4)
func toast(text: String) -> void: _fade(_toast, text, 1.8)
func number(at: Vector3, text: String, color: Color, big := false) -> void: board.number(at, text, color, big)
func hurt() -> void: _hurt.color.a = 0.32; create_tween().tween_property(_hurt, "color:a", 0.0, 0.35)
