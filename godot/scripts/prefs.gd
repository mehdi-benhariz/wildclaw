class_name Prefs
## Player settings and best scores, kept in user://wildclaw.cfg.

const FILE := "user://wildclaw.cfg"
static var data := {sensitivity = 1.0, invert_y = false, music = 0.7, sound = 0.9, shake = 1.0, auto_camera = true, fullscreen = false, sharpness = 1.0, show_fps = false, glow = true, best = 0, best_wave = 0, seen_help = false}
static var saves := true

static func load_all() -> void:
	var f := ConfigFile.new()
	if f.load(FILE) != OK: return
	for k: String in data:
		var v: Variant = f.get_value("game", k, data[k])
		if typeof(v) == typeof(data[k]): data[k] = v

static func save() -> void:
	if not saves: return
	var f := ConfigFile.new()
	for k: String in data: f.set_value("game", k, data[k])
	f.save(FILE)
