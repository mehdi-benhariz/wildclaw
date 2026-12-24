class_name Arena
## Ground height and obstacle collision, sampled from the grid baked out of the web game.

const ARENA_RADIUS := 84.0
const WATER_LEVEL := -0.4
static var _h: PackedFloat32Array
static var _obs: PackedFloat32Array
static var _n := 0
static var _half := 0.0
static var _step := 1.0

static func setup(scene: Node) -> void:
	_h = scene.get_meta("height"); _n = scene.get_meta("height_n")
	_half = scene.get_meta("height_half"); _step = scene.get_meta("height_step")
	_obs = scene.get_meta("obstacles")

## The same grid as a texture, for effects that lie on the ground.
static var _tex: ImageTexture
static func height_texture() -> ImageTexture:
	if _tex == null:
		var img := Image.create_from_data(_n, _n, false, Image.FORMAT_RF, _h.to_byte_array()); img.convert(Image.FORMAT_RH); _tex = ImageTexture.create_from_image(img)
	return _tex

static func height(x: float, z: float) -> float:
	var fx := clampf((x + _half) / _step, 0.0, _n - 1.001)
	var fz := clampf((z + _half) / _step, 0.0, _n - 1.001)
	var i := int(fx); var j := int(fz)
	var k := j * _n + i
	return lerpf(lerpf(_h[k], _h[k + 1], fx - i), lerpf(_h[k + _n], _h[k + _n + 1], fx - i), fz - j)

## Deep enough water in the lake under the waterfall. Elsewhere the basin floor is low but dry.
const LAKE := Vector3(38, 0, -42)
static func in_lake(p: Vector3) -> bool:
	return p.x > 24.0 and p.z < -28.0 and height(p.x, p.z) < WATER_LEVEL - 0.12

static func grounded(p: Vector3) -> Vector3:
	return Vector3(p.x, height(p.x, p.z), p.z)

## Push a circle out of rocks and trees, then keep it inside the arena.
static func resolve(p: Vector3, r: float) -> Vector3:
	for k in range(0, _obs.size(), 4):
		var dx := p.x - _obs[k]; var dz := p.z - _obs[k + 1]
		var m := _obs[k + 2] + r
		var d2 := dx * dx + dz * dz
		if d2 < m * m and d2 > 1e-8:
			var s := m / sqrt(d2)
			p.x = _obs[k] + dx * s; p.z = _obs[k + 1] + dz * s
	var d := Vector2(p.x, p.z).length()
	if d > ARENA_RADIUS: p.x *= ARENA_RADIUS / d; p.z *= ARENA_RADIUS / d
	return p

## True when a camera point is inside terrain or solid rock.
static func blocks(p: Vector3) -> bool:
	if p.y < height(p.x, p.z) - 0.15: return true
	for k in range(0, _obs.size(), 4):
		if _obs[k + 3] <= 0.0: continue
		var dx := p.x - _obs[k]; var dz := p.z - _obs[k + 1]; var r := _obs[k + 2] + 0.4
		if dx * dx + dz * dz < r * r and p.y < height(_obs[k], _obs[k + 1]) + _obs[k + 3]: return true
	return false
