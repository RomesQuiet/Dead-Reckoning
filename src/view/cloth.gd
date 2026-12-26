extends RefCounted
## Cloth that moves in the wind (developer, 2026-12-10): sails, flags, banners, valances and capes. One shader
## (cloth.gdshader) in a few modes; blow() hands every cloth material the wind each frame.

const SHADER := preload("res://src/view/cloth.gdshader")
const SAIL := 0  ## canvas laced to its spars: UV.x is how free each point is (and the colour is the vertex's)
const FLAG := 1  ## streams downwind from its hoist (UV.x = 1), whatever way its owner points
const HANG := 2  ## hangs from its top edge (UV.y = 0): banners, valances, capes

static var _plain := {}  ## [mode, colour] -> material
static var wind := Vector2(0.5, 0.0)
static var _air := Vector3.ZERO  ## how far the air has come (x, z metres) and the flutter clock
static var _noise: ImageTexture


static func material(mode: int, texture: Texture2D = null, color := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("tint", color)
	if texture:
		m.set_shader_parameter("image", texture)
		m.set_shader_parameter("textured", true)
	return m


## One shared material per (mode, colour), for the many small pieces.
static func plain(mode: int, color: Color) -> ShaderMaterial:
	if not _plain.has([mode, color]):
		_plain[[mode, color]] = material(mode, null, color)
	return _plain[[mode, color]]


## A hanging cloth with a band down its middle (the Marines' banners).
static func striped(color: Color, stripe: Color) -> ShaderMaterial:
	var key := [HANG, color, stripe]
	if not _plain.has(key):
		_plain[key] = material(HANG, null, color)
		(_plain[key] as ShaderMaterial).set_shader_parameter("stripe", stripe)
	return _plain[key]


## The sail canvas: fine thread weave, a seam and its stitching every half metre (tile = 1 m), near-white so livery leads.
static var _weave: ImageTexture


static func weave_texture() -> ImageTexture:
	if _weave == null:
		var n := 256
		var img := Image.create(n, n, true, Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for y in n:
			for x in n:
				var thread := 0.93 + 0.05 * float(((x / 3) + (y / 3)) % 2) + rng.randf_range(-0.035, 0.035)
				var slub := 0.010 * sin(x * 0.21 + sin(y * 0.07) * 2.0)  # uneven yarn
				var v := thread + slub
				var sx := x % 128
				if sx < 2:
					v *= 0.66  # the seam
				elif (sx == 5 or sx == 123) and y % 8 < 5:
					v *= 0.8  # its stitching
				elif sx > 125:
					v *= 0.9
				img.set_pixel(x, y, Color(v, v * 0.985, v * 0.95))
		img.generate_mipmaps()
		_weave = ImageTexture.create_from_image(img)
	return _weave


## The world's air, once a frame: the wind here, and how far it has carried its gusts since (air.gdshaderinc). `feet` = who
## parts the grass (you).
static func blow(now: Vector2, delta: float, feet := Vector3(0, -1000, 0)) -> void:
	wind = now
	if _noise == null:
		_noise = _make_noise()
		RenderingServer.global_shader_parameter_set("air_noise", _noise.get_rid())
	_air.x = fposmod(_air.x + now.x * 12.0 * delta, 384.0)
	_air.y = fposmod(_air.y + now.y * 12.0 * delta, 384.0)
	_air.z = fposmod(_air.z + delta * (0.9 + 7.0 * now.length()), 256.0)
	RenderingServer.global_shader_parameter_set("wind", now)
	RenderingServer.global_shader_parameter_set("air", Vector4(_air.x, _air.y, _air.z, 0.0))
	RenderingServer.global_shader_parameter_set("feet", Vector4(feet.x, feet.y, feet.z, 0.75))


## Four smooth noises that repeat without a seam, some six bumps across each.
static func _make_noise() -> ImageTexture:
	const N := 128
	var four: Array[PackedByteArray] = []
	for k in 4:
		var f := FastNoiseLite.new()
		f.seed = 11 + k * 7
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = 6.0 / N
		f.fractal_type = FastNoiseLite.FRACTAL_FBM
		f.fractal_octaves = 2
		f.fractal_gain = 0.35
		var img := f.get_seamless_image(N, N, false, false, 0.3)
		img.convert(Image.FORMAT_L8)
		four.append(img.get_data())
	var all := PackedByteArray()
	all.resize(N * N * 4)
	for i in N * N:
		for k in 4:
			all[i * 4 + k] = four[k][i]
	return ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, all))


## A subdivided sheet hanging down from its origin, flat in x/y.
static func sheet(width: float, drop: float, color: Color, taper: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = plain(HANG, color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var key := "%.3f_%.3f_%.3f" % [width, drop, taper]
	if not _sheets.has(key):
		_sheets[key] = _sew(width, drop, taper)
	mi.mesh = _sheets[key]
	return mi


static var _sheets := {}  ## one mesh per size: each stall sewed its seven flaps anew


static func _sew(width: float, drop: float, taper: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const COLS := 12
	const ROWS := 8
	var point := func(i: int, j: int) -> void:
		var u := i / float(COLS)
		var v := j / float(ROWS)
		st.set_uv(Vector2(u, v))
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3((u - 0.5) * width * lerpf(1.0, taper, v), -drop * v, 0.0))
	for i in COLS:
		for j in ROWS:
			for c: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				point.call(c[0], c[1])
	return st.commit()
