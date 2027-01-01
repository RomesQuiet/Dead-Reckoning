extends RefCounted
## Props made in code (developer, 2026-12-14: "don't want assets, want building code"): barrels of real staves with
## iron hoops, crates of boards with a frame, sacks, buckets, carts with spoked wheels, lanterns, benches and market
## stalls with a canvas awning. Real PBR wood/iron/canvas (prop.gdshader on the surface arrays). Asset slots name
## them with "make": [kinds] (data/assets.json); Assets.dress builds one, picked by the seed. Each kind + variant is
## made once and shared. Sizes in metres, the foot at y = 0, facing +Z.

const KINDS := ["barrel", "crate", "sack", "bucket", "cart", "lantern", "bench", "stall"]

static var _meshes := {}
static var _mats := {}


## Kinds we have scanned models of (src/view/props.gd): the made ones stand in only where a file is missing.
const Props := preload("res://src/view/props.gd")
const REAL := {"barrel": ["barrel_a", "barrel_b", "barrel_c"], "crate": ["crate_a", "crate_b", "crate_open"], "bucket": ["bucket_a", "tub", "basket_b"], "bench": ["bench"], "cannon": ["cannon"], "chest": ["chest"], "basket": ["basket_a", "basket_open", "basket_b"], "stump": ["stump"], "log": ["log", "log_big"], "ladder": ["ladder"]}


const TRADE_KINDS := ["fish_rack", "net_rack", "firewood", "laundry", "flower_pots", "pot_stack", "hive", "herb_rack", "coal_heap", "anchor", "trough", "bolt_rack", "hay_heap", "alarm_bell", "grave"]  ## built by place_maker.gd


static func make(kind: String, seed: int) -> Node3D:
	if REAL.has(kind):
		var name: String = REAL[kind][posmod(seed / 3, REAL[kind].size())]
		if Props.has(name):
			var it := Props.make(name)
			it.name = "Model"
			it.set_meta("prop", name)
			return it
	if kind == "lantern" and Props.has("lantern"):  # a post with a real lantern on its arm
		var post := Node3D.new()
		post.name = "Model"
		if not _meshes.has("post"):
			var pm := Maker.new(1)
			pm.box("dark", Vector3(0, 1.3, 0), Vector3(0.11, 2.6, 0.11))
			pm.box("dark", Vector3(0, 0.06, 0), Vector3(0.18, 0.12, 0.18))
			pm.box("dark", Vector3(0, 2.48, 0.22), Vector3(0.07, 0.07, 0.5))
			_meshes["post"] = pm.commit()
		var stick := MeshInstance3D.new()
		stick.name = "Post"
		stick.mesh = _meshes["post"]
		post.add_child(stick)
		Props.lantern(post, Vector3(0, 2.43, 0.4))
		return post
	var v := posmod(seed, 3)
	var key := kind + str(v)
	if not _meshes.has(key):
		var m: Maker = Maker.new(v + 1) if not kind in TRADE_KINDS else load("res://src/view/place_maker.gd").new(hash([kind, v]))
		m.call(kind)
		_meshes[key] = m.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Model"
	mi.mesh = _meshes[key]
	return mi


## One of the made things by itself (a bolt of cloth on a counter), shared.
static func ware(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var m := Maker.new(1)
		m.call(kind)
		_meshes[kind] = m.commit()
	return _meshes[kind]


static func material(what: String) -> ShaderMaterial:
	if not _mats.has(what):
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/prop.gdshader")
		m.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/surface_albedo.webp"))
		m.set_shader_parameter("nrao_tex", load("res://assets/textures/baked/surface_nrao.webp"))
		match what:
			"wood":  # planks (surface layer 7)
				m.set_shader_parameter("layer", 7.0)
				m.set_shader_parameter("span", 1.6)
				m.set_shader_parameter("tint_amount", 0.15)
			"dark":  # old beams (layer 8)
				m.set_shader_parameter("layer", 8.0)
				m.set_shader_parameter("span", 1.2)
				m.set_shader_parameter("tint", Color(0.55, 0.45, 0.38))
				m.set_shader_parameter("tint_amount", 0.6)
			"stone":  # dressed stone (layer 3)
				m.set_shader_parameter("layer", 3.0)
				m.set_shader_parameter("span", 2.4)
				m.set_shader_parameter("tint", Color("#a8a090"))
				m.set_shader_parameter("tint_amount", 0.5)
			"pale":  # limestone
				m.set_shader_parameter("layer", 3.0)
				m.set_shader_parameter("span", 2.4)
				m.set_shader_parameter("tint", Color("#cfc4a8"))
				m.set_shader_parameter("tint_amount", 0.65)
			"granite":
				m.set_shader_parameter("layer", 3.0)
				m.set_shader_parameter("span", 2.0)
				m.set_shader_parameter("tint", Color("#74757a"))
				m.set_shader_parameter("tint_amount", 0.65)
			"plaster":
				m.set_shader_parameter("layer", 0.0)
				m.set_shader_parameter("span", 2.4)
				m.set_shader_parameter("tint", Color("#d9d0ba"))
				m.set_shader_parameter("tint_amount", 0.6)
			"tile":  # glazed tiles
				m.set_shader_parameter("layer", 3.0)
				m.set_shader_parameter("span", 0.8)
				m.set_shader_parameter("tint", Color("#3f6f7c"))
				m.set_shader_parameter("tint_amount", 0.85)
				m.set_shader_parameter("gloss", 0.5)
			"brass":
				m.set_shader_parameter("tint", Color("#8a6a34"))
				m.set_shader_parameter("metal", 0.8)
			"iron":
				m.set_shader_parameter("tint", Color("#2e2a26"))
				m.set_shader_parameter("metal", 0.85)
			"burlap":  # (2026-12-16) sacks: the weave, brown and dull (canvas white read as a plaster jug)
				m.set_shader_parameter("layer", 18.0)
				m.set_shader_parameter("span", 0.3)
				m.set_shader_parameter("tint", Color(0.55, 0.43, 0.28))
				m.set_shader_parameter("tint_amount", 1.0)
			"canvas":  # woven cloth (layer 18), tinted like sailcloth
				m.set_shader_parameter("layer", 18.0)
				m.set_shader_parameter("span", 0.6)
				m.set_shader_parameter("tint", Color(0.82, 0.74, 0.6))
				m.set_shader_parameter("tint_amount", 0.9)
			"stripe":
				m.set_shader_parameter("layer", 18.0)
				m.set_shader_parameter("span", 0.6)
				m.set_shader_parameter("tint", Color(0.62, 0.18, 0.14))
				m.set_shader_parameter("tint_amount", 0.9)
			"bone":  # bleached
				m.set_shader_parameter("layer", 0.0)
				m.set_shader_parameter("span", 1.4)
				m.set_shader_parameter("tint", Color("#d8cfb8"))
				m.set_shader_parameter("tint_amount", 0.8)
			"hay":  # straw (thatch, layer 12)
				m.set_shader_parameter("layer", 12.0)
				m.set_shader_parameter("span", 1.3)
				m.set_shader_parameter("tint", Color("#b39a58"))
				m.set_shader_parameter("tint_amount", 0.5)
			"straw":  # hay of this summer
				m.set_shader_parameter("layer", 12.0)
				m.set_shader_parameter("span", 0.9)
				m.set_shader_parameter("tint", Color("#e0c67c"))
				m.set_shader_parameter("tint_amount", 0.82)
			"rubble":
				m.set_shader_parameter("layer", 13.0)
				m.set_shader_parameter("span", 2.4)
				m.set_shader_parameter("tint", Color("#8d8878"))
				m.set_shader_parameter("tint_amount", 0.3)
			"char":  # burnt earth and soot
				m.set_shader_parameter("layer", 13.0)
				m.set_shader_parameter("span", 1.6)
				m.set_shader_parameter("tint", Color("#2b2723"))
				m.set_shader_parameter("tint_amount", 0.85)
			"dirt":  # dug earth
				m.set_shader_parameter("layer", 13.0)
				m.set_shader_parameter("span", 1.4)
				m.set_shader_parameter("tint", Color("#5a4632"))
				m.set_shader_parameter("tint_amount", 0.85)
			"turf":
				m.set_shader_parameter("layer", 12.0)
				m.set_shader_parameter("span", 0.8)
				m.set_shader_parameter("tint", Color("#5d6638"))
				m.set_shader_parameter("tint_amount", 0.85)
			"glass":
				m.set_shader_parameter("tint", Color(1.0, 0.78, 0.45))
				m.set_shader_parameter("gloss", 1.0)
		if what.begins_with("cloth_"):  # canvas dyed (street_props.gd)
			m.set_shader_parameter("layer", 18.0)
			m.set_shader_parameter("span", 0.6)
			m.set_shader_parameter("tint", Color(what.trim_prefix("cloth_")))
			m.set_shader_parameter("tint_amount", 0.9)
		_mats[what] = m
	return _mats[what]


## Collects one SurfaceTool per material.
class Maker:
	var st := {}
	var rng := RandomNumberGenerator.new()

	func _init(seed: int) -> void:
		rng.seed = seed

	func _tool(what: String) -> SurfaceTool:
		if not st.has(what):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			st[what] = s
		return st[what]

	func commit() -> ArrayMesh:
		var m := ArrayMesh.new()
		var kept: Array = []  # (its collider and the far house ask for the triangles again)
		for what: String in st:
			var s: SurfaceTool = st[what]
			s.generate_normals()
			kept.append(s.commit_to_arrays())
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kept[-1])
			m.surface_set_material(m.get_surface_count() - 1, load("res://src/view/prop_maker.gd").material(what))
		preload("res://src/view/mesh_arrays.gd").keep(m, kept)
		return m

	## A box (centre, size), turned by `b`.
	func box(what: String, c: Vector3, size: Vector3, b := Basis()) -> void:
		var s := _tool(what)
		s.set_smooth_group(4294967295)  # sharp corners: a plank is not a pillow
		var h := size / 2.0
		var corners := []
		for i in 8:
			corners.append(c + b * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
		for f: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
			var p: Array = f.map(func(i: int) -> Vector3: return corners[i])
			var out: Vector3 = ((p[0] + p[2]) / 2.0 - c).normalized()
			_quad(s, p[0], p[1], p[2], p[3], out)

	## A turned shape round the y axis: profile = [[radius, y], ...] bottom to top, `sides` round.
	func lathe(what: String, c: Vector3, profile: Array, sides: int, cap := true, b := Basis()) -> void:
		var s := _tool(what)
		s.set_smooth_group(0 if sides > 9 else 4294967295)  # (an eight-sided basin has corners)
		for k in profile.size() - 1:
			for i in sides:
				var a0 := TAU * i / sides
				var a1 := TAU * (i + 1) / sides
				var r0: float = profile[k][0]
				var r1: float = profile[k + 1][0]
				var y0: float = profile[k][1]
				var y1: float = profile[k + 1][1]
				var p0 := c + b * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
				var p1 := c + b * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
				var p2 := c + b * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
				var p3 := c + b * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
				_quad(s, p0, p1, p2, p3, b * Vector3(cos((a0 + a1) / 2.0), 0, sin((a0 + a1) / 2.0)))
		if cap:
			var top: Array = profile[-1]
			for i in sides:
				var a0 := TAU * i / sides
				var a1 := TAU * (i + 1) / sides
				var tc := c + b * Vector3(0, top[1], 0)
				_tri(s, tc, c + b * Vector3(cos(a0) * top[0], top[1], sin(a0) * top[0]), c + b * Vector3(cos(a1) * top[0], top[1], sin(a1) * top[0]), b * Vector3.UP)
				var low: Array = profile[0]
				if b != Basis() and low[0] > 0.0:  # lying down, its other end shows too
					_tri(s, c + b * Vector3(0, low[1], 0), c + b * Vector3(cos(a0) * low[0], low[1], sin(a0) * low[0]), c + b * Vector3(cos(a1) * low[0], low[1], sin(a1) * low[0]), b * Vector3.DOWN)

	func _quad(s: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, facing: Vector3) -> void:
		_tri(s, p0, p1, p2, facing)
		_tri(s, p0, p2, p3, facing)

	func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3) -> void:
		if (b - a).cross(c - a).dot(facing) > 0.0:  # (Godot: clockwise from the front)
			s.add_vertex(a)
			s.add_vertex(c)
			s.add_vertex(b)
		else:
			s.add_vertex(a)
			s.add_vertex(b)
			s.add_vertex(c)

	# ------------------------------------------------------------------ kinds

	func barrel(at := Vector3.ZERO, scale := 1.0) -> void:
		var prof := []
		for k in 7:  # the staves bulge in the middle
			var t := float(k) / 6.0
			prof.append([(0.27 + 0.06 * sin(t * PI)) * scale, t * 0.9 * scale])
		lathe("wood", at, prof, 14)
		for y: float in [0.1, 0.32, 0.58, 0.8]:  # iron hoops
			var r := (0.28 + 0.06 * sin(y / 0.9 * PI)) * scale + 0.006
			lathe("iron", at, [[r, (y - 0.025) * scale], [r, (y + 0.025) * scale]], 14, false)

	func crate(at := Vector3.ZERO, size := 0.7) -> void:
		box("wood", at + Vector3(0, size / 2.0, 0), Vector3.ONE * size * 0.96)
		var e := size * 0.08
		for x: float in [-1.0, 1.0]:  # the frame: dark battens on every edge
			for z: float in [-1.0, 1.0]:
				box("dark", at + Vector3(x * (size / 2.0 - e / 2.0), size / 2.0, z * (size / 2.0 - e / 2.0)), Vector3(e, size, e))
			for y: float in [0.0, 1.0]:
				box("dark", at + Vector3(x * (size / 2.0 - e / 2.0), y * size + (e / 2.0 if y == 0.0 else -e / 2.0), 0), Vector3(e, e, size))
				box("dark", at + Vector3(0, y * size + (e / 2.0 if y == 0.0 else -e / 2.0), x * (size / 2.0 - e / 2.0)), Vector3(size, e, e))
		box("dark", at + Vector3(0, size / 2.0, size / 2.0), Vector3(size * 1.1, e, e), Basis(Vector3.BACK, 0.78))  # a brace across

	func sack(at := Vector3.ZERO) -> void:
		# (2026-12-16) a fuller, slumped sack with its neck tied off by a cord
		var prof := [[0.0, 0.0], [0.2, 0.01], [0.28, 0.06], [0.31, 0.16], [0.31, 0.28], [0.28, 0.4], [0.2, 0.5], [0.1, 0.56], [0.06, 0.6], [0.075, 0.66], [0.05, 0.72], [0.0, 0.74]]
		var turn := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, 0.92, 0.82))
		lathe("burlap", at, prof, 18, true, turn)
		lathe("dark", at, [[0.068, 0.585], [0.068, 0.615]], 12, false, turn)  # the cord

	func scroll(at := Vector3.ZERO) -> void:  # a rolled chart, tied
		var lie := Basis(Vector3.BACK, PI / 2.0)
		lathe("canvas", at + Vector3(0.32, 0.06, 0), [[0.0, 0.0], [0.045, 0.0], [0.05, 0.01], [0.05, 0.63], [0.045, 0.64], [0.0, 0.64]], 14, true, lie)
		lathe("stripe", at + Vector3(0.32, 0.06, 0), [[0.053, 0.30], [0.053, 0.335]], 14, false, lie)

	func bolt(at := Vector3.ZERO) -> void:  # a bolt of cloth on its board
		var lie := Basis(Vector3.BACK, PI / 2.0)
		for k in 2:
			lathe("stripe" if k == 0 else "canvas", at + Vector3(0.5, 0.13, -0.14 + 0.28 * k), [[0.0, 0.0], [0.11, 0.0], [0.13, 0.03], [0.13, 0.97], [0.11, 1.0], [0.0, 1.0]], 18, true, lie)

	func bucket(at := Vector3.ZERO) -> void:
		lathe("wood", at, [[0.15, 0.0], [0.19, 0.32]], 12)
		for y: float in [0.06, 0.26]:
			lathe("iron", at, [[0.16 + y * 0.12 + 0.006, y - 0.02], [0.16 + y * 0.12 + 0.006, y + 0.02]], 12, false)

	func cart(at := Vector3.ZERO) -> void:
		box("wood", at + Vector3(0, 0.75, 0), Vector3(1.3, 0.08, 2.0))  # the bed
		for x: float in [-1.0, 1.0]:  # its sides
			box("wood", at + Vector3(x * 0.63, 0.95, 0), Vector3(0.05, 0.35, 2.0))
			box("dark", at + Vector3(x * 0.34, 0.66, 1.75), Vector3(0.07, 0.07, 2.2))  # shafts
			var wheel := Basis(Vector3.FORWARD, PI / 2.0)  # a wheel on its side, turning about x
			var hub := at + Vector3(x * 0.78, 0.55, -0.2)
			lathe("dark", hub - Vector3(0.05, 0, 0) * x, [[0.55, -0.04], [0.55, 0.04]], 18, false, wheel)
			lathe("dark", hub - Vector3(0.05, 0, 0) * x, [[0.48, 0.04], [0.48, -0.04]], 18, false, wheel)
			lathe("iron", hub - Vector3(0.05, 0, 0) * x, [[0.565, -0.045], [0.565, 0.045]], 18, false, wheel)
			for k in 8:  # spokes
				box("dark", hub, Vector3(0.04, 1.0, 0.05), Basis(Vector3.RIGHT, k * PI / 8.0))
			lathe("dark", hub - Vector3(0.09, 0, 0) * x, [[0.08, 0.0], [0.08, 0.18]], 10, true, wheel)
		if rng.randf() < 0.7:  # a load
			barrel(at + Vector3(-0.3, 0.79, 0.4), 0.8)
			sack(at + Vector3(0.3, 0.79, -0.3))
			crate(at + Vector3(0.25, 0.79, 0.5), 0.5)

	func lantern(at := Vector3.ZERO) -> void:
		box("dark", at + Vector3(0, 1.3, 0), Vector3(0.1, 2.6, 0.1))
		box("dark", at + Vector3(0, 2.55, 0.25), Vector3(0.06, 0.06, 0.5))
		box("glass", at + Vector3(0, 2.35, 0.45), Vector3(0.2, 0.28, 0.2))
		box("iron", at + Vector3(0, 2.52, 0.45), Vector3(0.26, 0.05, 0.26))
		box("iron", at + Vector3(0, 2.2, 0.45), Vector3(0.24, 0.04, 0.24))

	func bench(at := Vector3.ZERO) -> void:
		for k in 3:
			box("wood", at + Vector3(0, 0.46, -0.15 + k * 0.15), Vector3(1.8, 0.05, 0.13))
		for x: float in [-0.75, 0.75]:
			box("dark", at + Vector3(x, 0.22, 0), Vector3(0.08, 0.44, 0.42))

	func stall_bare(at := Vector3.ZERO) -> void:  # (under a roof of its own: street_props.gd)
		stall(at, false)

	func stall(at := Vector3.ZERO, awning := true) -> void:
		for x: float in [-1.5, 1.5]:  # four posts
			for z: float in [-0.9, 0.9]:
				box("dark", at + Vector3(x, 1.2, z), Vector3(0.12, 2.4 + (0.3 if z < 0.0 else 0.0), 0.12))
		box("wood", at + Vector3(0, 0.9, 0.6), Vector3(3.2, 0.08, 0.7))  # the counter
		box("wood", at + Vector3(0, 0.45, 0.93), Vector3(3.2, 0.85, 0.05))
		# a sloped canvas awning, in stripes
		for k in 8 if awning else 0:
			var x := -1.6 + 0.4 * k + 0.2
			box("canvas" if k % 2 == 0 else "stripe", at + Vector3(x, 2.55, 0.0), Vector3(0.4, 0.03, 2.3), Basis(Vector3.RIGHT, -0.22))
		# (what is for sale: site_style.gd stall)
		sack(at + Vector3(-1.9, 0.0, -0.35))
