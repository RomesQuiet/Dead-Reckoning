extends RefCounted
## Cloth that moves in the wind (developer, 2026-12-10): sails, flags, banners, valances and capes. One shader
## (cloth.gdshader) in a few modes; blow() hands every cloth material the wind each frame.

const SHADER := preload("res://src/view/cloth.gdshader")
const SAIL := 0  ## canvas laced to its spars: UV.x is how free each point is (and the colour is the vertex's)
const FLAG := 1  ## streams downwind from its hoist (UV.x = 1), whatever way its owner points
const HANG := 2  ## hangs from its top edge (UV.y = 0): banners, valances, capes

static var _all: Array[WeakRef] = []  ## (weak: a flag that's taken down takes its material with it)
static var _plain := {}  ## [mode, colour] -> material
static var wind := Vector2(0.5, 0.0)


static func material(mode: int, texture: Texture2D = null, color := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("wind", wind)
	if texture:
		m.set_shader_parameter("image", texture)
		m.set_shader_parameter("textured", true)
	_all.append(weakref(m))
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


static func blow(now: Vector2) -> void:
	wind = now
	for i in range(_all.size() - 1, -1, -1):
		var m: ShaderMaterial = _all[i].get_ref()
		if m:
			m.set_shader_parameter("wind", wind)
		else:
			_all.remove_at(i)


## A subdivided sheet hanging down from its origin, flat in x/y.
static func sheet(width: float, drop: float, color: Color, taper: float = 1.0) -> MeshInstance3D:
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
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = plain(HANG, color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
