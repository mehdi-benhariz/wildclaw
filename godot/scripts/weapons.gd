class_name Weapons
## The six shard weapons. All share the hunter's stances; speed, reach and rules make them differ.
## The saber, daggers, hammer, estoc and shield are scans of real ones; the crossbow and the ring blade are shaped and wear real steel and wood.
## daze: the chance that a light hit leaves a small beast reeling; charged hits have 2.5 times that.
## light / heavy / level: damage of a light hit, a charged hit, and what each charge level adds.

const LIST := [
	{id = "saber", name = "Tide Saber", color = "#35e9ff", note = "Balanced. The third hit of a combo cuts deeper.", light = 28.0, heavy = 52.0, level = 14.0, daze = 0.38, speed = 1.0, lunge = 1.0, base = 0.42, tip = 1.64, reach = 0.42, ranged = false},
	{id = "fangs", name = "Twin Fangs", color = "#c77dff", note = "Very fast. Each hit cools your powers down.", light = 15.0, heavy = 34.0, level = 11.0, daze = 0.22, speed = 1.65, lunge = 1.35, base = 0.2, tip = 1.05, reach = 0.5, ranged = false},
	{id = "maul", name = "Quake Maul", color = "#ffb14a", note = "Slow. Every blow shakes the ground and staggers.", light = 46.0, heavy = 84.0, level = 26.0, daze = 0.70, speed = 0.7, lunge = 1.1, base = 0.7, tip = 1.5, reach = 0.7, ranged = false},
	{id = "arc", name = "Arc Caster", color = "#7dff9b", note = "Bolts curve to the marked beast. Charge for a shot that pierces.", light = 15.0, heavy = 40.0, level = 22.0, daze = 0.30, speed = 1.25, lunge = -0.35, base = 0.3, tip = 1.2, reach = 0.0, ranged = true},
	{id = "moon", name = "Moon Disc", color = "#dfe8ff", note = "Cuts going out and coming back. Hold to make it hover.", light = 15.0, heavy = 11.0, level = 4.0, daze = 0.20, speed = 1.05, lunge = 0.2, base = 0.1, tip = 1.0, reach = 0.4, ranged = true, opener = "sweep"},
	{id = "aegis", name = "Shield and Spike", color = "#ff8fb0", note = "Hold to block. Raise it just in time to turn the blow back.", light = 20.0, heavy = 34.0, level = 0.0, daze = 0.40, speed = 1.0, lunge = 1.0, base = 0.3, tip = 1.45, reach = 0.4, ranged = false, opener = "poke"},
]

## Mesh in baked/weapons, a photo set per surface, and where along it the glow begins and is full.
const LOOKS := {
	saber = ["saber", ["saber"], Vector2(0.4, 0.9)], fangs = ["dagger", ["dagger"], Vector2(0.25, 0.5)], maul = ["hammer", ["hammer"], Vector2(1.05, 1.25)],
	arc = ["crossbow", ["wood", "steel"], Vector2(0.3, 1.0)], moon = ["ring", ["steel", "wood"], Vector2(-0.5, 1.0)], aegis = ["estoc", ["estoc"], Vector2(0.25, 0.8)], shield = ["shield", ["shield", "trim"], Vector2(-2.0, -1.0)],
}

static func _skin(set_name: String, color: Color, blade: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/weapon.gdshader")
	for k in [["albedo", "d"], ["normals", "n"], ["orm", "orm"]]: m.set_shader_parameter(k[0], load("res://assets/tex/weapon_%s_%s.webp" % [set_name, k[1]]))
	m.set_shader_parameter("tint", color); m.set_shader_parameter("blade", blade)
	return m

static func _model(look: String, color: Color) -> MeshInstance3D:
	var l: Array = LOOKS[look]; var m := MeshInstance3D.new(); m.mesh = load("res://baked/weapons/%s.res" % l[0])
	for i in l[1].size(): m.set_surface_override_material(i, _skin(l[1][i], color, l[2]))
	return m

## Brightens the weapon's light; 0 is bare steel.
static func charge(model: MeshInstance3D, energy: float) -> void:
	for i in model.get_surface_override_material_count(): (model.get_surface_override_material(i) as ShaderMaterial).set_shader_parameter("energy", energy)

## The weapon for the right hand: grip at the origin, blade along +Y.
static func build(i: int) -> MeshInstance3D:
	var w: Dictionary = LIST[i]; var m := _model(w.id, Color(w.color))
	# The ring blade is held by its rim and swings edge first.
	if w.id == "moon": m.position = Vector3(0, 0.42, 0); m.rotation.z = PI / 2
	return m

## The second dagger, for the left hand.
static func offhand() -> MeshInstance3D: return _model("fangs", Color(LIST[1].color))

## The shield for the left arm. It faces +Z; its "halo" is the light that shows while blocking.
static func shield() -> MeshInstance3D:
	var root := _model("shield", Color(LIST[5].color)); var halo := StandardMaterial3D.new()
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; halo.albedo_color = Color(LIST[5].color, 0.0); halo.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := CylinderMesh.new(); c.top_radius = 0.8; c.bottom_radius = 0.72; c.height = 0.02; c.radial_segments = 24; c.rings = 1; c.material = halo
	var pane := MeshInstance3D.new(); pane.mesh = c; pane.position.z = 0.12; pane.rotation.x = PI / 2; pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane); root.set_meta("halo", halo); charge(root, 0.15)
	return root
