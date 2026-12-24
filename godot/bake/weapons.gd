extends SceneTree
## Turns the scanned weapons in tools/weapons/ into baked/weapons/*.res, with the grip at the origin and the blade along +Y,
## and shapes the crossbow and the ring blade, for which there is no scan.
## Run: Godot --headless --path godot -s res://bake/weapons.gd

var st: SurfaceTool

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://baked/weapons")
	# id, file, parts to keep -> surface order, transform. A cutting edge lies along Z, as the swings expect.
	var turn := Basis(Vector3.UP, PI / 2)
	_scan("saber", "wooden_handle_saber", [["wooden_handle_saber"]], Transform3D(Basis.from_scale(Vector3(2.2, 1.9, 2.2)), Vector3(0, 0.02, 0)))
	_scan("dagger", "ornate_medieval_dagger", [["ornate_medieval_dagger"]], Transform3D(Basis.from_scale(Vector3(3.4, 3.3, 3.4)) * turn, Vector3(0, 0.08, 0)))
	_scan("hammer", "ornate_war_hammer", [["ornate_war_hammer"]], Transform3D(Basis.from_scale(Vector3(5.2, 2.75, 4.0)) * turn, Vector3(0, 0.06, 0)))
	_scan("estoc", "antique_estoc", [["antique_estoc"]], Transform3D(Basis.from_scale(Vector3(1.35, 1.08, 1.35)), Vector3(0, 0.03, 0)))
	_scan("shield", "kite_shield", [["kite_shield_body"], ["kite_shield_metal_trim", "kite_shield_clamps_and_bolts"]], Transform3D(Basis.from_scale(Vector3.ONE * 0.9), Vector3(0, 0.03, 0)))
	_crossbow(); _ring_blade()
	print("WEAPONS OK"); quit()

func _all(n: Node, xf: Transform3D, out: Array) -> void:
	var x := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MeshInstance3D: out.append([String(n.name), n.mesh, x])
	for c in n.get_children(): _all(c, x, out)

func _scan(id: String, file: String, groups: Array, xf: Transform3D) -> void:
	var doc := GLTFDocument.new(); var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path("res://tools/weapons/%s.gltf" % file), state) != OK: push_error("no scan: " + file); return
	var scene := doc.generate_scene(state); var found := []; _all(scene, Transform3D.IDENTITY, found)
	var surfaces := []
	for g: Array in groups:
		st = SurfaceTool.new()
		for f in found: if f[0] in g: st.append_from(f[1], 0, xf * f[2])
		var a := st.commit_to_arrays()
		if id == "hammer":
			# The head is made heavier than life; the shaft must still fit a fist.
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i in v.size(): var k := lerpf(0.58, 1.0, smoothstep(1.02, 1.2, v[i].y)); v[i].x *= k; v[i].z *= k
			a[Mesh.ARRAY_VERTEX] = v
		surfaces.append(a)
	scene.free(); _store(id, surfaces)

func _store(id: String, surfaces: Array) -> void:
	var im := ImporterMesh.new(); var n := 0
	for a: Array in surfaces:
		# Drop what the shader does not read, then make tangents for the normal map.
		for k in Mesh.ARRAY_MAX: if k not in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]: a[k] = null
		var s := SurfaceTool.new(); s.create_from_arrays(a); s.index(); s.generate_tangents(); a = s.commit_to_arrays()
		n += a[Mesh.ARRAY_INDEX].size() / 3; im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh(); print(id, " ", n, " triangles ", mesh.get_aabb()); ResourceSaver.save(mesh, "res://baked/weapons/%s.res" % id, ResourceSaver.FLAG_COMPRESS)

# ── shaped parts ───────────────────────────────────────────────────────

func _begin() -> void: st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
func _end() -> Array: st.generate_normals(); return st.commit_to_arrays()

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_smooth_group(0xFFFFFFFF)
	for k in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]: st.set_uv(k[1]); st.add_vertex(k[0])

## A bar through `path`: [point, half width, half depth], with `side` as its width direction and flat faces.
func _bar(path: Array, side: Vector3, grain := 1.6) -> void:
	var rings := []; var run := 0.0
	for i in path.size():
		var p: Vector3 = path[i][0]; var d: Vector3 = (path[mini(i + 1, path.size() - 1)][0] - path[maxi(i - 1, 0)][0]).normalized()
		var s := (side - d * side.dot(d)).normalized(); var t := d.cross(s)
		if i: run += p.distance_to(path[i - 1][0])
		var w: float = path[i][1]; var h: float = path[i][2]; var c := 0.35; var pts := []
		# Eight corners: a rectangle with its edges planed off.
		for q in [[1, c], [c, 1], [-c, 1], [-1, c], [-1, -c], [-c, -1], [c, -1], [1, -c]]:
			pts.append(p + s * w * signf(q[0]) * (absf(q[0]) if absf(q[0]) == 1.0 else 0.6) + t * h * signf(q[1]) * (absf(q[1]) if absf(q[1]) == 1.0 else 0.6))
		rings.append([pts, run])
	for i in rings.size() - 1:
		var girth := 0.0
		for k in 8:
			var n := (k + 1) % 8; var a: Vector3 = rings[i][0][k]; var b: Vector3 = rings[i][0][n]; var step := a.distance_to(b)
			var u0: float = rings[i][1] * grain; var u1: float = rings[i + 1][1] * grain
			_quad(a, rings[i + 1][0][k], rings[i + 1][0][n], b, Vector2(girth * grain, u0), Vector2(girth * grain, u1), Vector2((girth + step) * grain, u1), Vector2((girth + step) * grain, u0)); girth += step
	for e in [0, rings.size() - 1]:
		var pts: Array = rings[e][0]; var mid: Vector3 = path[e][0]
		for k in 8:
			var a: Vector3 = pts[k]; var b: Vector3 = pts[(k + 1) % 8]; st.set_smooth_group(0xFFFFFFFF)
			for v: Vector3 in ([mid, a, b] if e == 0 else [mid, b, a]): st.set_uv(Vector2((v - mid).dot(side), (v - mid).length()) * grain); st.add_vertex(v)

## It shoots along +Y; the bow lies across, along Z.
func _crossbow() -> void:
	_begin()
	var across := Vector3.BACK
	_bar([[Vector3(0.04, -0.26, 0), 0.042, 0.07], [Vector3(0.025, -0.16, 0), 0.04, 0.058], [Vector3(0, -0.04, 0), 0.036, 0.045], [Vector3(0, 0.12, 0), 0.04, 0.05], [Vector3(-0.01, 0.3, 0), 0.05, 0.065], [Vector3(-0.01, 0.8, 0), 0.042, 0.055], [Vector3(-0.01, 0.98, 0), 0.036, 0.045]], across)
	var wood := _end()
	_begin()
	for s in [-1.0, 1.0]:
		var limb := []
		for i in 9: var k := i / 8.0; limb.append([Vector3(-0.02, 0.92 - 0.3 * k * k + 0.05 * smoothstep(0.8, 1.0, k), s * (0.03 + 0.5 * k)), lerpf(0.05, 0.022, k), lerpf(0.022, 0.011, k)])
		_bar(limb, Vector3.RIGHT, 2.5)
		_bar([[Vector3(-0.06, 0.645, s * 0.515), 0.006, 0.006], [Vector3(-0.075, 0.42, 0), 0.006, 0.006]], Vector3.RIGHT, 3.0)
		_bar([[Vector3(-0.03, 0.86, s * 0.052), 0.05, 0.008], [Vector3(-0.03, 0.98, s * 0.05), 0.05, 0.008]], Vector3.RIGHT, 3.0)
	# Bow plate, stirrup, nut, trigger, bolt.
	_bar([[Vector3(-0.02, 0.86, 0), 0.062, 0.058], [Vector3(-0.02, 0.98, 0), 0.062, 0.058]], across, 2.5)
	var loop := []
	for i in 9: var a := PI * i / 8.0; loop.append([Vector3(0, 0.98 + sin(a) * 0.16, cos(a) * 0.075), 0.012, 0.012])
	_bar(loop, Vector3.RIGHT, 3.0)
	_bar([[Vector3(-0.09, 0.38, 0), 0.022, 0.02], [Vector3(-0.09, 0.43, 0), 0.022, 0.02]], across, 3.0)
	_bar([[Vector3(0.05, 0.3, 0), 0.01, 0.012], [Vector3(0.12, 0.2, 0), 0.009, 0.012], [Vector3(0.13, 0.02, 0), 0.007, 0.009]], across, 3.0)
	_bar([[Vector3(-0.085, 0.43, 0), 0.011, 0.011], [Vector3(-0.085, 1.0, 0), 0.011, 0.011]], across, 3.0)
	_bar([[Vector3(-0.085, 1.0, 0), 0.032, 0.014], [Vector3(-0.085, 1.06, 0), 0.02, 0.012], [Vector3(-0.085, 1.16, 0), 0.001, 0.001]], across, 3.0)
	var steel := _end(); _store("crossbow", [wood, steel])

## A flat steel ring with six hooked teeth ground to an edge, in the XZ plane, and a wooden grip across it.
func _ring_blade() -> void:
	_begin()
	var n := 120; var rings := []
	for i in n + 1:
		var a := TAU * i / n; var f := fposmod(a / TAU * 6.0, 1.0); var hook := pow(f, 2.2) * 0.15 * smoothstep(1.0, 0.94, f)
		var d := Vector3(cos(a), 0, sin(a)); var row := []
		for p in [[0.355, 0.0], [0.365, 0.02], [0.43, 0.024], [0.455, 0.018], [0.505 + hook, 0.0]]: row.append([d * p[0] + Vector3.UP * p[1], Vector2(a * 0.9, p[0] * 2.2)])
		rings.append(row)
	for i in n:
		for k in 4:
			var a: Array = rings[i][k]; var b: Array = rings[i][k + 1]; var c: Array = rings[i + 1][k + 1]; var d: Array = rings[i + 1][k]; var m := Vector3(1, -1, 1)
			_quad(a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1]); _quad(d[0] * m, c[0] * m, b[0] * m, a[0] * m, d[1], c[1], b[1], a[1])
	for s in [-1.0, 1.0]: _bar([[Vector3(0, 0, s * 0.2), 0.04, 0.03], [Vector3(0, 0, s * 0.37), 0.055, 0.018]], Vector3.RIGHT, 3.0)
	var steel := _end(); _begin()
	_bar([[Vector3(0, 0, -0.22), 0.034, 0.03], [Vector3(0, 0, -0.1), 0.042, 0.038], [Vector3(0, 0, 0.1), 0.042, 0.038], [Vector3(0, 0, 0.22), 0.034, 0.03]], Vector3.RIGHT, 3.0)
	_store("ring", [steel, _end()])
