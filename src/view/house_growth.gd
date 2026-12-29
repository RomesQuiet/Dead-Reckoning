extends "res://src/view/litter_maker.gd"
## What grows on a house and hangs on its walls (developer, 2026-12-29: "work on the detail diversity"): climbers by the kind of
## land (ivy, red creeper, bougainvillea, roses, jasmine), weeds along the foot of the walls, flower boxes under the windows,
## and by the people who live there nets and floats, strings of fish, chillies or garlic, oars, antlers, a wreath, a rug.
## Every piece is made once and shared; the copies on one house are one MultiMesh. Looks only. Chosen by the house's name.

const RANGE := 48.0
static var lands: Array = []  ## [[middle, radius, biome]] of every island (world_gen.build_seed)
static var _meshes := {}
static var _mat: ShaderMaterial

## biome -> [how many houses in ten carry a climber, kinds of climber, how thick the weeds stand 0..1, flower boxes in ten, flowers]
const GROWS := {
	"tropical": [5, ["bougainvillea", "jasmine", "ivy"], 0.7, 4, "hot"], "temperate": [5, ["ivy", "roses", "ivy"], 0.9, 5, "mixed"], "autumn": [5, ["creeper", "ivy"], 0.8, 3, "gold"],
	"snowy": [1, ["bare"], 0.35, 1, "gold"], "desert": [2, ["bougainvillea", "bare"], 0.2, 2, "hot"], "volcanic": [1, ["bare"], 0.3, 2, "hot"], "swamp": [7, ["ivy", "ivy", "bare"], 1.0, 2, "white"],
	"savanna": [2, ["bougainvillea", "bare"], 0.6, 2, "gold"], "highland": [3, ["ivy", "roses"], 0.7, 4, "mixed"], "blossom": [6, ["roses", "jasmine", "bougainvillea"], 0.9, 7, "pink"],
	"badlands": [1, ["bare"], 0.2, 1, "hot"], "jungle": [8, ["ivy", "bougainvillea", "ivy"], 1.0, 3, "hot"]}
const HANGS := {"harbour": ["net", "oars", "rope", "fish", "horseshoe", "wreath"], "whitewash": ["net", "garlic", "plates", "chillies", "rug"], "thatch": ["fish", "basketry", "net", "garlic"],
	"northern": ["antlers", "wreath", "horseshoe", "fish", "rope"], "adobe": ["chillies", "rug", "garlic", "plates", "chillies"], "blackstone": ["horseshoe", "antlers", "wreath", "rope"]}


static func biome_at(at: Vector2) -> String:
	var best := INF
	var out := ""
	for l: Array in lands:
		var d := at.distance_to(l[0]) - float(l[1])
		if d < best:
			best = d
			out = l[2]
	return out


static func mesh(kind: String, v: int) -> ArrayMesh:
	var key := "%s#%d" % [kind, v]
	if not _meshes.has(key):
		var m := new()
		m.rng.seed = hash(["growth", kind, v])
		m.call("_" + kind.get_slice(":", 0), kind.get_slice(":", 1) if kind.contains(":") else "")
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = m.p
		a[Mesh.ARRAY_NORMAL] = m.n
		a[Mesh.ARRAY_COLOR] = m.c
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_meshes[key] = out
	return _meshes[key]


static func warm_houses() -> void:
	for b: String in GROWS:
		for k: String in GROWS[b][1]:
			for v in 3:
				mesh("climb:" + k, v)
		for v in 3:
			mesh("weeds:" + b, v)
		mesh("box:" + str(GROWS[b][4]), 0)
		mesh("box:" + str(GROWS[b][4]), 1)
	for c: String in HANGS:
		for k: String in HANGS[c]:
			mesh("hang:" + k, 0)
			mesh("hang:" + k, 1)
	mesh("vine:", 0)


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/litter.gdshader")
		_mat.set_shader_parameter("gone", 9999.0)
	return _mat


static func _put(parent: Node3D, called: String, m: ArrayMesh, at: Array) -> void:
	if at.is_empty():
		return
	var node: GeometryInstance3D
	if at.size() == 1:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = at[0]
		node = mi
	else:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = at.size()
		for i in at.size():
			mm.set_instance_transform(i, at[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		node = mmi
	node.name = called
	node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = RANGE
	parent.add_child(node)


## `panes`: the ground floor's windows (facade.gd); `busy`: the front beside the door is taken (a shop, a sign).
static func dress(body: Node3D, p: Dictionary, half: Vector3, panes: Array, culture: String, busy: bool) -> void:
	var grows: Array = GROWS.get(biome_at(Vector2(p.pos[0], p.pos[1])), GROWS.temperate)
	var d := RandomNumberGenerator.new()
	d.seed = hash([String(p.get("name", "")), "growth"])
	var biome := biome_at(Vector2(p.pos[0], p.pos[1]))
	var ground := float(p.get("plinth", 0.0)) < 0.3  # (a house on a high footing has no weeds at its floor's level)
	var walls := [[Vector3(0, 0, half.z), 0.0, half.x], [Vector3(half.x, 0, 0), PI / 2.0, half.z], [Vector3(0, 0, -half.z), PI, half.x], [Vector3(-half.x, 0, 0), -PI / 2.0, half.z]]
	var weeds: Array = [[], [], []]
	var free: Array = []  # places on the walls with no window: [wall, u]
	for w in 4:
		var turn := Basis(Vector3.UP, walls[w][1])
		var wide: float = walls[w][2]
		var u := -wide + 0.35
		while u < wide - 0.3:
			if ground and not (w == 0 and absf(u) < 1.35) and d.randf() < float(grows[2]):
				weeds[d.randi() % 3].append(Transform3D(turn * Basis(Vector3.UP, PI if d.randf() < 0.5 else 0.0).scaled(Vector3.ONE * d.randf_range(0.7, 1.25)), walls[w][0] + turn * Vector3(u, 0.0, 0.16)))
			u += d.randf_range(0.5, 1.0)
		for k in 5:
			u = lerpf(-wide + 0.7, wide - 0.7, k / 4.0)
			var at: Vector3 = walls[w][0] + turn * Vector3(u, 0, 0)
			if w == 0 and absf(u) < 1.7:
				continue
			if panes.all(func(q: Array) -> bool: return Vector2(q[0].x - at.x, q[0].z - at.z).length() > 0.75 + float(q[2]) * 0.5):
				free.append([w, u])
	for v in 3:
		_put(body, "Weeds%d" % v, mesh("weeds:" + (biome if GROWS.has(biome) else "temperate"), v), weeds[v])
	if d.randi() % 10 < int(grows[0]) and not free.is_empty():
		var many := 1 + d.randi() % 2
		for k in mini(many, free.size()):
			var f: Array = free.pop_at(d.randi() % free.size())
			var turn := Basis(Vector3.UP, walls[f[0]][1])
			var tall := clampf(half.y * 2.0 / 3.0, 0.8, 1.9) * d.randf_range(0.75, 1.0)
			_put(body, "Climber%d" % k, mesh("climb:" + str(grows[1][d.randi() % grows[1].size()]), d.randi() % 3), [Transform3D(turn.scaled_local(Vector3(d.randf_range(0.85, 1.2) * (1.0 if d.randf() < 0.5 else -1.0), tall, 1.0)), walls[f[0]][0] + turn * Vector3(f[1], 0, 0.03))])
	if d.randi() % 10 < int(grows[3]) and not busy:
		var boxes: Array = []
		for q: Array in panes:
			if q[1].z > 0.5 and float(q[2]) < 1.5:
				boxes.append(Transform3D(Basis.from_scale(Vector3(float(q[2]) + 0.12, 1.0, 1.0)), Vector3(q[0].x, q[0].y - float(q[3]) * 0.5 - 0.09, half.z + 0.15)))
		_put(body, "FlowerBoxes", mesh("box:" + str(grows[4]), d.randi() % 2), boxes)
	if d.randi() % 10 < 6 and not busy:
		var hangs: Array = HANGS.get(culture, HANGS.harbour)
		var side := 1.0 if d.randf() < 0.5 else -1.0
		for x: float in [side * 1.5, -side * 1.5]:
			if absf(x) < half.x - 0.4 and panes.all(func(q: Array) -> bool: return q[1].z < 0.5 or absf(q[0].x - x) > float(q[2]) * 0.5 + 0.42):
				_put(body, "Hung", mesh("hang:" + str(hangs[d.randi() % hangs.size()]), d.randi() % 2), [Transform3D(Basis(), Vector3(x, 1.62, half.z + 0.035))])
				break


# ---------------------------------------------------------------- the pieces (they stand on z = 0, the wall, and come toward +z)

const CLIMB := {"ivy": [["#456332", "#54743a", "#3a562c", "#688442"], []], "creeper": [["#8f3420", "#a84a24", "#77281c", "#b8702c", "#5f5a2c"], []], "bougainvillea": [["#4a6430", "#3f5829"], ["#94385a", "#a94a6c", "#7f2f4e", "#b86a72"]],
	"roses": [["#41582c", "#4e6834"], ["#a8433c", "#c78a86", "#d8c0b0"]], "jasmine": [["#46602f", "#557038"], ["#ddd8c8", "#d2ccba"]], "bare": [["#6a5a42", "#7a6a4e"], []]}


func _climb(what: String) -> void:  # some 2 m wide and 3 m high
	var cols: Array = CLIMB[what][0]
	var bloom: Array = CLIMB[what][1]
	var tips: Array = []
	for k in 5:
		var x := r(-0.18, 0.18)
		var pts: Array = [Vector3(x, 0, 0.03)]
		var lean := (k - 2) * 0.13
		for i in 6:
			x += lean * r(0.4, 1.5) + r(-0.09, 0.09)
			pts.append(Vector3(x, 3.0 * (i + 1) / 6.0 * r(0.92, 1.0) * (1.0 - absf(k - 2) * 0.10), 0.03))
		rod(pts, 0.022, 0.006, 4, Color("#4a3a28", 0.0))
		tips.append(pts)
	soft = Vector3(0, 0.45, 0.8)
	var many := 420 if what != "bare" else 60
	for k in many:
		var pts: Array = tips[rng.randi() % 5]
		var t := sqrt(rng.randf()) * 5.999
		var on: Vector3 = (pts[int(t)] as Vector3).lerp(pts[int(t) + 1], fmod(t, 1.0))
		var at := on + Vector3(r(-0.26, 0.26), r(-0.18, 0.18), r(0.01, 0.10))
		var s := r(0.11, 0.19)
		var flower := not bloom.is_empty() and rng.randf() < (0.45 if what == "bougainvillea" else 0.16)
		var col := pick(bloom if flower else cols)
		var lit := 0.80 + 3.2 * at.z  # (deeper in = darker)
		leaf(at, Vector3(r(-0.7, 0.7), r(-0.9, 0.1), r(0.25, 0.7)).normalized(), s, s * (0.95 if not flower else 0.8), 0.2, Color(col.r * lit, col.g * lit, col.b * lit, 0.0), 1, r(0.0, 0.5), 0.22)


const WEEDS := {"desert": ["#a08a56", "#8c7a4c"], "badlands": ["#96744c", "#a5835a"], "savanna": ["#a39352", "#8c8246"], "volcanic": ["#5c6040", "#6e6a48"], "snowy": ["#6f7a56", "#8a8460"], "autumn": ["#8a8444", "#6f7038", "#a07a3a"]}


func _weeds(biome: String) -> void:  # a tuft or two against the wall, some 60 cm along
	var cols: Array = WEEDS.get(biome, ["#566c30", "#66793a", "#475c2a"])
	for k in 26:
		var a := r(-0.2, PI + 0.2)
		var col := pick(cols)
		leaf(Vector3(r(-0.32, 0.32), 0, r(-0.1, 0.06)), Vector3(cos(a) * 0.5, r(0.7, 1.3), sin(a) * 0.5).normalized(), r(0.12, 0.42), r(0.012, 0.03), r(0.1, 0.5), col, 2, 0.3, 0.5)
	for k in 7:  # broad ones at the root: docks and nettles
		leaf(Vector3(r(-0.3, 0.3), 0.01, r(-0.05, 0.1)), out(r(0.1, PI - 0.1), r(0.2, 0.9)), r(0.09, 0.2), r(0.05, 0.08), 0.3, pick(cols), 2, 0.3)
	if biome in ["temperate", "blossom", "highland", "tropical", "jungle"]:
		_bloom(3, 0.25, Vector2(0.2, 0.45), 6, 0.03, ["#b5642f", "#a03a34", "#d9d2c0", "#8a6aa0"], "#b58a2a", 0.4)


const FLOWERS := {"hot": ["#a8322a", "#c2632c", "#b84a5a"], "mixed": ["#a83a34", "#d6cdb8", "#7a6aa0", "#c7962f"], "gold": ["#c2922c", "#a8621f", "#8f3a24"], "white": ["#d8d3c4", "#c8c4b2"], "pink": ["#c98a96", "#dcc4c2", "#a85a70"]}


func block(at: Vector3, size: Vector3, col: Color) -> void:
	for f: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.BACK, Vector3.LEFT], [Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
		var o: Vector3 = at + f[0] * size / 2.0
		var u: Vector3 = f[1] * size / 2.0
		var v: Vector3 = f[2] * size / 2.0
		var k := col * (1.0 if f[0].y >= 0.0 else 0.7)
		k.a = 0.0
		tri(o - u - v, o + u - v, o + u + v, k, k, k, f[0])
		tri(o - u - v, o + u + v, o - u + v, k, k, k, f[0])


func _box(cols: String) -> void:  # one metre long (stretched to the window)
	block(Vector3(0, -0.07, 0.0), Vector3(1.0, 0.17, 0.2), Color("#5a4028"))
	soft = Vector3(0, 0.7, 0.5)
	for k in 90:
		var at := Vector3(r(-0.47, 0.47), 0.01, r(-0.07, 0.09))
		leaf(at, Vector3(r(-0.5, 0.5), r(0.3, 1.0), r(-0.1, 0.8)).normalized(), r(0.12, 0.26), 0.075, r(0.2, 0.8), pick(["#46602f", "#557038", "#3c5228"]), 2, 0.3, 0.3)
	for k in 30:
		var top := Vector3(r(-0.47, 0.47), r(0.05, 0.27), r(0.02, 0.2))
		var col := pick(FLOWERS[cols])
		for i in 5:
			leaf(top, Vector3(cos(TAU * i / 5.0), sin(TAU * i / 5.0) * 0.85, 0.3 - sin(TAU * i / 5.0) * 0.4).normalized(), 0.05, 0.05, 0.1, col, 1, 0.2, 0.4)


func _vine(_w: String) -> void:  # lies over a pergola's beams: 2 m by 1.3 m, tendrils hanging down
	soft = Vector3(0, 0.9, 0.25)
	for k in 420:
		var at := Vector3(r(-1.1, 1.1), r(-0.06, 0.12), r(0.0, 1.35))
		if k % 6 == 0:
			at.y -= r(0.1, 0.45)
		leaf(at, Vector3(r(-1, 1), r(-0.8, 0.3), r(-1, 1)).normalized(), r(0.09, 0.16), r(0.08, 0.13), 0.2, pick(["#4f6a30", "#5f7a38", "#42582a", "#6d7a3a"]), 1, 0.3, 0.25)
	for k in 5:
		var top := Vector3(r(-0.9, 0.9), -0.12, r(0.2, 1.2))
		for i in 14:
			lump(top + Vector3(r(-0.04, 0.04), -i * 0.013, r(-0.04, 0.04)), Vector3.ONE * 0.028, 5, 3, 0.0, pick(["#4a2f48", "#5a3a50", "#3c2a40"]))


func _hang(what: String) -> void:
	match what:
		"net":
			var col := pick(["#7a6a4c", "#5f6a5c"])
			var w := 0.9
			for i in 11:  # draped from two pegs
				var t := i / 10.0
				var x := lerpf(-w / 2.0, w / 2.0, t)
				var sag := 0.20 * sin(PI * t)
				rod([Vector3(x, 0.35 - sag, 0.03), Vector3(x * 0.92, -0.1 - sag * 0.5, 0.06), Vector3(x * 0.75, -0.6 + r(-0.06, 0.06), 0.04)], 0.004, 0.004, 3, col)
			for j in 9:
				var pts: Array = []
				for i in 7:
					var t := i / 6.0
					pts.append(Vector3(lerpf(-w / 2.0, w / 2.0, t) * lerpf(1.0, 0.77, j / 8.0), 0.35 - 0.20 * sin(PI * t) * (1.0 - j / 12.0) - j * 0.105, 0.04 + 0.02 * sin(j + i)))
				rod(pts, 0.004, 0.004, 3, col)
			for k in 4:
				lump(Vector3(r(-0.4, 0.4), r(-0.3, 0.2), 0.1), Vector3.ONE * r(0.09, 0.14), 8, 6, 0.0, pick(["#8a4a2c", "#a8803c", "#5f7a78"]))
		"oars":
			for s: float in [-1.0, 1.0]:
				rod([Vector3(s * 0.38, -0.85, 0.05 + 0.03 * s), Vector3(-s * 0.38, 0.75, 0.05 + 0.03 * s)], 0.022, 0.018, 6, Color("#8a6d48", 0.0))
				var d := Vector3(s * 0.76, -1.6, 0).normalized()
				leaf(Vector3(s * 0.26, -0.6, 0.05 + 0.03 * s), d, 0.5, 0.17, 0.0, Color("#93805f", 0.0), 3, 0.05)
		"rope":
			for k in 4:
				var pts: Array = []
				var rad := 0.13 + k * 0.022
				for i in 15:
					pts.append(Vector3(cos(TAU * i / 14.0) * rad, sin(TAU * i / 14.0) * rad * 1.25 - 0.1, 0.03 + 0.014 * (k % 2)))
				rod(pts, 0.014, 0.014, 5, pick(["#77654a", "#695840"]))
		"fish":
			rod([Vector3(-0.42, 0.25, 0.08), Vector3(0, 0.2, 0.1), Vector3(0.42, 0.25, 0.08)], 0.006, 0.006, 4, Color("#6a5a42", 0.0))
			for k in 6:
				var x := -0.35 + k * 0.14
				var h := r(0.24, 0.34)
				lump(Vector3(x, 0.18 - h / 2.0, 0.08), Vector3(0.05, h, 0.09), 7, 6, 0.0, pick(["#8f8a7a", "#a39a82", "#7a7568"]))
				leaf(Vector3(x, 0.18 - h, 0.08), Vector3(0, -1, 0.1).normalized(), 0.07, 0.07, 0.0, Color("#7a7060", 0.0), 1, 0.1)
		"chillies":
			for s: float in [-0.22, 0.0, 0.22]:
				rod([Vector3(s, 0.45, 0.05), Vector3(s, -0.4, 0.05)], 0.004, 0.004, 3, Color("#7a6a48", 0.0))
				for k in 34:
					var a := r(0, TAU)
					leaf(Vector3(s + cos(a) * 0.02, 0.4 - k * 0.023, 0.06 + absf(sin(a)) * 0.02), Vector3(cos(a), -0.9, 0.3 + absf(sin(a)) * 0.6).normalized(), r(0.07, 0.11), 0.026, 0.2, pick(["#8f2318", "#a5321c", "#7a1c14", "#b0502a"]), 2, 0.6)
		"garlic":
			for s: float in [-0.15, 0.13]:
				rod([Vector3(s, 0.4, 0.05), Vector3(s, -0.3, 0.05)], 0.012, 0.008, 4, Color("#a89a72", 0.0))
				for k in 11:
					lump(Vector3(s + (0.035 if k % 2 == 0 else -0.035), 0.32 - k * 0.058, 0.07), Vector3(0.062, 0.058, 0.06), 6, 4, 0.03, pick(["#cfc3ae", "#d8cfbf", "#b89a94"]))
		"plates":
			for k in 4:
				var at := Vector3([-0.17, 0.17, -0.12, 0.2][k], [0.28, 0.22, -0.12, -0.2][k], 0.03)
				var rad := r(0.10, 0.15)
				var col := pick(["#4f6a8a", "#a8683c", "#c9bda2", "#5f7a5a"])
				for i in 14:
					var a := Vector3(cos(TAU * i / 14.0), sin(TAU * i / 14.0), 0) * rad
					var b := Vector3(cos(TAU * (i + 1) / 14.0), sin(TAU * (i + 1) / 14.0), 0) * rad
					tri(at + a + Vector3(0, 0, 0.03), at + b + Vector3(0, 0, 0.03), at + b * 0.6, col, col, col, Vector3(0, 0, 1))
					tri(at + a + Vector3(0, 0, 0.03), at + b * 0.6, at + a * 0.6, col, col, col, Vector3(0, 0, 1))
					var pale := Color("#d6ccb8", 0.0) if i % 2 == 0 else Color(col.r * 1.2, col.g * 1.2, col.b * 1.2, 0.0)
					tri(at + a * 0.6, at + b * 0.6, at, pale, pale, pale, Vector3(0, 0, 1))
		"rug":
			var cols: Array = [pick(["#7a2c22", "#8a4a26", "#3f4f63"]), pick(["#b58a4a", "#c9b48a"]), pick(["#4a3a2a", "#59603f"])]
			rod([Vector3(-0.5, 0.5, 0.06), Vector3(0.5, 0.5, 0.06)], 0.018, 0.018, 6, Color("#5a4028", 0.0))
			for j in 18:
				for i in 6:
					var y0 := 0.5 - j * 0.07
					var x0 := -0.42 + i * 0.14
					var pick_ := cols[0] if (j % 6 == 0 or j % 6 == 5) else (cols[1] if (absi(i * 2 - 5) / 2 + j) % 3 == 0 else cols[2 if j % 6 in [2, 3] else 0]) as Color
					var kk: Color = pick_
					var z := 0.06 + 0.012 * sin(i * 1.7 + j * 0.3)
					tri(Vector3(x0, y0, z), Vector3(x0 + 0.14, y0, z), Vector3(x0 + 0.14, y0 - 0.07, z), kk, kk, kk, Vector3(0, 0, 1))
					tri(Vector3(x0, y0, z), Vector3(x0 + 0.14, y0 - 0.07, z), Vector3(x0, y0 - 0.07, z), kk, kk, kk, Vector3(0, 0, 1))
		"basketry":
			for k in 3:
				var at := Vector3([-0.2, 0.18, 0.02][k], [0.2, 0.1, -0.28][k], 0.03)
				for ring in 5:
					var rad := 0.045 + ring * 0.034
					var pts: Array = []
					for i in 13:
						pts.append(at + Vector3(cos(TAU * i / 12.0) * rad, sin(TAU * i / 12.0) * rad, 0.05 - ring * 0.006))
					rod(pts, 0.017, 0.017, 4, pick(["#a08250", "#8a6c3e", "#b3945f"]))
		"antlers":
			lump(Vector3(0, 0.05, 0.04), Vector3(0.16, 0.24, 0.1), 8, 6, 0.03, Color("#cbbf9f", 0.0))
			for s: float in [-1.0, 1.0]:
				var main := [Vector3(s * 0.05, 0.15, 0.08), Vector3(s * 0.22, 0.3, 0.16), Vector3(s * 0.34, 0.52, 0.2), Vector3(s * 0.3, 0.74, 0.22)]
				rod(main, 0.022, 0.006, 6, Color("#8a7355", 0.0))
				for k in 2:
					rod([main[k + 1], main[k + 1] + Vector3(-s * 0.03, 0.16, 0.12)], 0.014, 0.004, 5, Color("#8a7355", 0.0))
		"horseshoe":
			var pts: Array = []
			for i in 11:
				var a := PI * 0.75 + PI * 1.5 * i / 10.0
				pts.append(Vector3(cos(a) * 0.085, sin(a) * 0.10, 0.02))
			rod(pts, 0.014, 0.014, 5, Color("#4a4038", 0.0))
		"wreath":
			for k in 150:
				var a := r(0, TAU)
				leaf(Vector3(cos(a) * 0.2, sin(a) * 0.2, r(0.02, 0.07)), Vector3(-sin(a), cos(a), r(-0.2, 0.7)).normalized().rotated(Vector3.BACK, r(-0.8, 0.8)), r(0.07, 0.12), 0.035, 0.1, pick(["#46582c", "#5a6a34", "#7a6a34"]), 1, 0.4)
			for k in 14:
				var a := r(0, TAU)
				lump(Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.08), Vector3.ONE * 0.026, 5, 3, 0.0, Color("#8f2c20", 0.0))
