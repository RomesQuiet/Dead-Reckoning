extends RefCounted
## Weapons made here, part by part (2026-12-27): forged blades with a ridge and a taper, turned barrels, carved stocks, locks with a cock
## and a pan, guards and pommels. Real sizes in metres. +Y runs out of the fist along the blade or barrel, +Z is a gun's top and a
## blade's edge. One mesh a look, one surface a material, made once and shared. weapons.gd puts them in hands.

const STEEL := "steel"
const IRON := "iron"
const BRASS := "brass"
const WOOD := "wood"
const PALE := "pale"
const LEATHER := "leather"

const LOOKS := ["dirk", "throwing_knife", "pin", "club", "broadsword", "rapier", "warhammer", "boathook", "pike", "harpoon", "halberd", "pistol", "double_pistol", "dragon", "blunderbuss", "carbine", "musket", "grenade"]
static var _made := {}
static var _mats := {}
var _tools := {}  ## material -> SurfaceTool


static func has(look: String) -> bool:
	return look in LOOKS


static func is_gun(look: String) -> bool:
	return look in ["pistol", "double_pistol", "dragon", "blunderbuss", "carbine", "musket"]


static func mesh(look: String) -> ArrayMesh:
	if not _made.has(look):
		var a := new()
		a._make(look)
		var out := ArrayMesh.new()
		for m: String in a._tools:
			var st: SurfaceTool = a._tools[m]
			st.index()
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, material(m))
		_made[look] = out
	return _made[look]


## Every weapon made behind the loading screen (18 of them, ~4 ms each), not when somebody draws it. Returns their materials.
static func warm() -> Array[Material]:
	for look: String in LOOKS:
		mesh(look)
	var out: Array[Material] = []
	out.assign(_mats.values())
	return out


static func material(m: String) -> StandardMaterial3D:
	if not _mats.has(m):
		var s := StandardMaterial3D.new()
		var how: Array = {STEEL: ["#aab0b6", 0.9, 0.30], IRON: ["#4a4c50", 0.75, 0.48], BRASS: ["#a9813c", 0.85, 0.34], WOOD: ["#4a2f1c", 0.0, 0.52], PALE: ["#8a6a45", 0.0, 0.7], LEATHER: ["#2a1d16", 0.0, 0.78]}[m]
		s.albedo_color = Color(how[0])
		s.metallic = how[1]
		s.roughness = how[2]
		_mats[m] = s
	return _mats[m]


# ---------------------------------------------------------------- how parts are made

func _tool(m: String) -> SurfaceTool:
	if not _tools.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[m] = st
	return _tools[m]


## Skins a row of rings (all with the same number of points, going round against the clock seen from the far end). smooth = round things.
func _loft(m: String, rings: Array, smooth: bool) -> void:
	var st := _tool(m)
	var n: int = rings[0].size()
	var mids: Array = rings.map(func(r: PackedVector3Array) -> Vector3:
		var sum := Vector3.ZERO
		for p in r:
			sum += p
		return sum / n)
	for i in rings.size() - 1:
		for k in n:
			var q := [rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]]
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var a: Vector3 = q[tri[0]]
				var b: Vector3 = q[tri[1]]
				var c: Vector3 = q[tri[2]]
				var flat := (c - a).cross(b - a)
				if flat.length_squared() < 1e-16:
					continue
				flat = flat.normalized()
				var out: Vector3 = ((a + b + c) / 3.0 - (mids[i] + mids[i + 1]) / 2.0)
				if flat.dot(out) < 0.0:  # (whichever way round they came: the outside is out)
					var t := b
					b = c
					c = t
					flat = -flat
				for p: Vector3 in [a, b, c]:
					var ring := i if p in rings[i] else i + 1
					var nn: Vector3 = (p - mids[ring]).normalized() if smooth and p.distance_to(mids[ring]) > 1e-5 else flat
					st.set_normal(nn if nn.dot(flat) > 0.2 else flat)
					st.set_uv(Vector2(p.y, p.z))
					st.add_vertex(p)
	for end: int in [0, rings.size() - 1]:  # closed at both ends
		var way: Vector3 = (mids[end] - mids[1 if end == 0 else end - 1]).normalized()
		for k in n:
			var a: Vector3 = mids[end]
			var b: Vector3 = rings[end][k]
			var c: Vector3 = rings[end][(k + 1) % n]
			if b.distance_to(a) < 1e-5:
				continue
			if (c - a).cross(b - a).dot(way) < 0.0:
				var t := b
				b = c
				c = t
			for p: Vector3 in [a, b, c]:
				st.set_normal(way)
				st.set_uv(Vector2(p.x, p.z))
				st.add_vertex(p)


## Turned on a lathe round a line from `from` along `dir`: profile = [[how far along, radius], ...].
func _turned(m: String, from: Vector3, dir: Vector3, profile: Array, sides := 12) -> void:
	dir = dir.normalized()
	var u := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).normalized()
	var v := dir.cross(u)
	var rings: Array = []
	for p: Array in profile:
		var r := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			r.append(from + dir * float(p[0]) + (u * cos(a) + v * sin(a)) * maxf(float(p[1]), 0.0004))
		rings.append(r)
	_loft(m, rings, sides > 8)


## Carved along a line of stations: [place (y, z), half as wide (x), half as high (across the line)].
func _carved(m: String, stations: Array, sides := 10, square := 0.0) -> void:
	var rings: Array = []
	for i in stations.size():
		var at: Vector2 = stations[i][0]
		var along: Vector2 = ((stations[mini(i + 1, stations.size() - 1)][0] as Vector2) - (stations[maxi(i - 1, 0)][0] as Vector2)).normalized()
		var up := Vector2(-along.y, along.x)
		var r := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			var c := cos(a)
			var s := sin(a)
			var fat := lerpf(1.0, 1.0 / maxf(absf(c), absf(s)), square)
			var p := at + up * s * fat * float(stations[i][2])
			r.append(Vector3(c * fat * float(stations[i][1]), p.x, p.y))
		rings.append(r)
	_loft(m, rings, true)


## A blade: a ridge down the middle, edges, a taper, a curve, a point. single = one edge and a back.
func _blade(from: float, long: float, wide: float, thick: float, curve := 0.0, taper := 0.55, single := false, m := STEEL) -> void:
	var rings: Array = []
	for i in 15:
		var t := i / 14.0
		var w := wide * lerpf(1.0, taper, t) * (1.0 if t < 0.86 else sqrt(maxf(1.0 - pow((t - 0.86) / 0.14, 2.0), 0.0)) * 0.98 + 0.02) * 0.5
		var h := thick * lerpf(1.0, 0.55, t) * 0.5
		var y := from + long * t
		var z := -curve * t * t
		if single:
			rings.append(PackedVector3Array([Vector3(0, y, z + w), Vector3(h, y, z - w * 0.45), Vector3(h * 0.8, y, z - w), Vector3(-h * 0.8, y, z - w), Vector3(-h, y, z - w * 0.45)]))
		else:
			rings.append(PackedVector3Array([Vector3(0, y, z + w), Vector3(h, y, z + w * 0.18), Vector3(h * 0.72, y, z), Vector3(h, y, z - w * 0.18), Vector3(0, y, z - w), Vector3(-h, y, z - w * 0.18), Vector3(-h * 0.72, y, z), Vector3(-h, y, z + w * 0.18)]))  # (with a groove down the middle)
	_loft(m, rings, false)


## A bent bar: points it goes through, its thickness.
func _bar(m: String, pts: Array, r: float, sides := 7) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		_turned(m, a - (b - a).normalized() * r * 0.4, b - a, [[0.0, r], [a.distance_to(b) + r * 0.8, r]], sides)


func _arc(m: String, mid: Vector3, u: Vector3, v: Vector3, from: float, to: float, r: float, steps := 9) -> void:
	var pts: Array = []
	for i in steps + 1:
		var a := lerpf(from, to, i / float(steps))
		pts.append(mid + u * cos(a) + v * sin(a))
	_bar(m, pts, r)


## A handle bound with cord, from the pommel up to the guard.
func _grip(m: String, low: float, high: float, r: float) -> void:
	var rows: Array = []
	var n := 9
	for i in n * 2 + 1:
		rows.append([(high - low) * i / float(n * 2), r * (1.0 if i % 2 == 0 else 0.87) * lerpf(0.92, 1.0, sin(PI * i / float(n * 2)))])
	_turned(m, Vector3(0, low, 0), Vector3.UP, rows, 10)


# ---------------------------------------------------------------- the weapons

func _make(look: String) -> void:
	match look:
		"dirk":
			_grip(LEATHER, -0.055, 0.055, 0.014)
			_turned(BRASS, Vector3(0, -0.075, 0), Vector3.UP, [[0.0, 0.006], [0.006, 0.016], [0.016, 0.017], [0.022, 0.010]])
			_turned(BRASS, Vector3(0, 0.055, -0.035), Vector3.BACK, [[0.0, 0.004], [0.008, 0.008], [0.062, 0.008], [0.07, 0.004]], 8)
			_blade(0.058, 0.29, 0.030, 0.007, 0.0, 0.5)
		"throwing_knife":
			_carved(IRON, [[Vector2(-0.09, 0), 0.0035, 0.008], [Vector2(-0.03, 0), 0.0035, 0.010], [Vector2(0.03, 0), 0.004, 0.012]], 8, 0.8)
			_blade(0.03, 0.15, 0.030, 0.008, 0.0, 0.7)
		"pin":
			_turned(PALE, Vector3(0, -0.09, 0), Vector3.UP, [[0.0, 0.010], [0.01, 0.019], [0.07, 0.022], [0.15, 0.017], [0.16, 0.026], [0.18, 0.026], [0.2, 0.021], [0.36, 0.024], [0.44, 0.020], [0.455, 0.008]], 14)
		"club":
			_turned(WOOD, Vector3(0, -0.1, 0), Vector3.UP, [[0.0, 0.012], [0.012, 0.021], [0.05, 0.018], [0.2, 0.019], [0.36, 0.030], [0.48, 0.043], [0.58, 0.046], [0.625, 0.036], [0.64, 0.012]], 12)
			_grip(LEATHER, -0.06, 0.06, 0.021)
			for y: float in [0.35, 0.47]:
				_turned(IRON, Vector3(0, y, 0), Vector3.UP, [[0.0, 0.046], [0.002, 0.049], [0.016, 0.050], [0.018, 0.046]], 12)
		"broadsword":
			_grip(LEATHER, -0.06, 0.065, 0.016)
			_turned(STEEL, Vector3(0, -0.10, 0), Vector3.UP, [[0.0, 0.006], [0.006, 0.020], [0.024, 0.026], [0.038, 0.014]], 12)
			_turned(STEEL, Vector3(0, 0.07, -0.062), Vector3.BACK, [[0.0, 0.006], [0.01, 0.011], [0.062, 0.009], [0.114, 0.011], [0.124, 0.006]], 9)
			for s: float in [-1.0, 1.0]:  # a basket of bars round the hand
				_arc(STEEL, Vector3(s * 0.012, -0.01, 0.012), Vector3(s * 0.042, 0, 0.02), Vector3(0, 0.082, 0), -PI * 0.5, PI * 0.5, 0.0035)
				_arc(STEEL, Vector3(s * 0.006, -0.01, -0.012), Vector3(s * 0.040, 0, -0.028), Vector3(0, 0.082, 0), -PI * 0.5, PI * 0.5, 0.0035)
			_arc(STEEL, Vector3(0, -0.01, 0.010), Vector3(0, 0, 0.055), Vector3(0, 0.082, 0), -PI * 0.5, PI * 0.5, 0.0042)
			_blade(0.075, 0.80, 0.044, 0.008, 0.0, 0.62)
		"rapier":
			_grip(LEATHER, -0.055, 0.06, 0.0135)
			_turned(STEEL, Vector3(0, -0.10, 0), Vector3.UP, [[0.0, 0.004], [0.008, 0.015], [0.026, 0.020], [0.044, 0.011]], 12)
			_turned(STEEL, Vector3(0, 0.052, 0), Vector3.UP, [[0.0, 0.052], [0.006, 0.060], [0.020, 0.050], [0.034, 0.030], [0.040, 0.012]], 18)  # the cup
			_turned(STEEL, Vector3(0, 0.05, -0.095), Vector3.BACK, [[0.0, 0.003], [0.008, 0.007], [0.095, 0.005], [0.182, 0.007], [0.19, 0.003]], 8)
			_arc(STEEL, Vector3(0, -0.02, 0.012), Vector3(0, 0, 0.048), Vector3(0, 0.074, 0), -PI * 0.5, PI * 0.5, 0.0035)
			_blade(0.085, 1.0, 0.021, 0.0085, 0.0, 0.45)
		"warhammer":
			_turned(WOOD, Vector3(0, -0.16, 0), Vector3.UP, [[0.0, 0.014], [0.01, 0.019], [0.3, 0.016], [0.86, 0.015]], 10)
			_grip(LEATHER, -0.08, 0.08, 0.019)
			_carved(IRON, [[Vector2(0.66, 0.0), 0.022, 0.020], [Vector2(0.70, 0.0), 0.024, 0.024], [Vector2(0.735, 0.0), 0.016, 0.018]], 8, 0.7)
			_turned(STEEL, Vector3(0, 0.695, 0.0), Vector3.BACK, [[0.0, 0.017], [0.045, 0.019], [0.05, 0.028], [0.085, 0.030], [0.095, 0.026]], 8)  # the face
			_turned(STEEL, Vector3(0, 0.695, 0.0), Vector3(0, -0.22, -1.0), [[0.0, 0.017], [0.05, 0.014], [0.15, 0.003]], 4)  # the beak
			_turned(STEEL, Vector3(0, 0.73, 0), Vector3.UP, [[0.0, 0.012], [0.02, 0.010], [0.10, 0.002]], 4)
			for s: float in [-1.0, 1.0]:
				_carved(IRON, [[Vector2(0.44, 0), 0.0025, 0.007], [Vector2(0.68, 0), 0.0025, 0.009]], 6, 0.9)
		"boathook", "pike", "harpoon", "halberd":
			var top := 1.35
			_turned(PALE, Vector3(0, -0.75, 0), Vector3.UP, [[0.0, 0.010], [0.012, 0.017], [1.0, 0.0175], [0.75 + top, 0.014]], 10)
			_turned(IRON, Vector3(0, -0.77, 0), Vector3.UP, [[0.0, 0.004], [0.05, 0.018], [0.07, 0.018]], 10)
			_turned(IRON, Vector3(0, top - 0.13, 0), Vector3.UP, [[0.0, 0.019], [0.004, 0.021], [0.10, 0.018], [0.16, 0.011]], 10)
			match look:
				"pike":
					_blade(top, 0.27, 0.046, 0.013, 0.0, 0.42)
				"boathook":
					_turned(IRON, Vector3(0, top, 0), Vector3.UP, [[0.0, 0.011], [0.06, 0.009], [0.13, 0.003]], 8)
					_arc(IRON, Vector3(0, top + 0.02, 0.045), Vector3(0, 0, 0.045), Vector3(0, 0.05, 0), PI, -PI * 0.25, 0.0065)
				"harpoon":
					_turned(IRON, Vector3(0, top, 0), Vector3.UP, [[0.0, 0.009], [0.34, 0.007]], 8)
					_blade(top + 0.32, 0.13, 0.050, 0.010, 0.0, 0.3)
					for s: float in [-1.0, 1.0]:  # barbs
						_bar(STEEL, [Vector3(0, top + 0.345, s * 0.021), Vector3(0, top + 0.27, s * 0.043)], 0.004, 5)
				"halberd":
					_blade(top, 0.30, 0.036, 0.013, 0.0, 0.4)
					var edge: Array = []  # the axe: a fan with a curved edge
					for i in 7:
						var u := i / 6.0
						var z := lerpf(0.014, 0.155, u)
						var tall := lerpf(0.035, 0.115, pow(u, 1.5))
						var fat := lerpf(0.009, 0.0006, u)
						edge.append(PackedVector3Array([Vector3(fat, top - 0.05 - tall, z - 0.03 * u * u), Vector3(fat, top - 0.05, z), Vector3(fat, top - 0.05 + tall, z - 0.03 * u * u), Vector3(-fat, top - 0.05 + tall, z - 0.03 * u * u), Vector3(-fat, top - 0.05, z), Vector3(-fat, top - 0.05 - tall, z - 0.03 * u * u)]))
					_loft(STEEL, edge, false)
					_turned(STEEL, Vector3(0, top - 0.05, -0.012), Vector3(0, -0.25, -1.0), [[0.0, 0.014], [0.04, 0.011], [0.14, 0.002]], 4)
		"grenade":
			_turned(IRON, Vector3(0, -0.02, 0), Vector3.UP, [[0.0, 0.004], [0.006, 0.020], [0.016, 0.032], [0.030, 0.040], [0.045, 0.043], [0.060, 0.040], [0.074, 0.032], [0.084, 0.020], [0.088, 0.012], [0.10, 0.012], [0.102, 0.008]], 16)
			_turned(PALE, Vector3(0, 0.08, 0), Vector3.UP, [[0.0, 0.0075], [0.018, 0.0065]], 8)
			_bar(LEATHER, [Vector3(0, 0.095, 0), Vector3(0.004, 0.115, 0.006), Vector3(0.012, 0.13, 0.004)], 0.0022, 5)
		_:
			_gun(look)


## Flintlocks: the stock in one piece of wood, the barrel let into it, the lock on the right side, brass where it wears.
func _gun(look: String) -> void:
	var long: bool = look in ["musket", "carbine", "blunderbuss"]
	var barrel: float = {"pistol": 0.27, "double_pistol": 0.24, "dragon": 0.24, "blunderbuss": 0.42, "carbine": 0.62, "musket": 1.02}[look]
	var bore: float = {"pistol": 0.0105, "double_pistol": 0.0095, "dragon": 0.013, "blunderbuss": 0.016, "carbine": 0.0115, "musket": 0.0125}[look]
	var z := 0.052  # the barrel's line over the hand
	var start := 0.055
	# the barrel: eight-sided at the breech, then round, a ring at the muzzle (or a bell)
	var tubes: Array = [-0.011, 0.011] if look == "double_pistol" else [0.0]
	for x: float in tubes:
		_turned(IRON, Vector3(x, start - 0.012, z), Vector3.UP, [[0.0, bore * 0.7], [0.006, bore * 1.35], [barrel * 0.33, bore * 1.22]], 8)
		if look in ["dragon", "blunderbuss"]:
			_turned(BRASS, Vector3(x, start + barrel * 0.31, z), Vector3.UP, [[0.0, bore * 1.25], [barrel * 0.38, bore * 1.15], [barrel * 0.52, bore * 1.35], [barrel * 0.66, bore * 2.15], [barrel * 0.68, bore * 2.35], [barrel * 0.69, bore * 2.2]], 16)
			_turned(LEATHER, Vector3(x, start + barrel * 1.0 - 0.001, z), Vector3.UP, [[0.0, bore * 1.75], [0.002, bore * 1.75]], 14)
		else:
			_turned(IRON, Vector3(x, start + barrel * 0.31, z), Vector3.UP, [[0.0, bore * 1.2], [barrel * 0.66, bore], [barrel * 0.665, bore * 1.14], [barrel * 0.69, bore * 1.14]], 14)
			_turned(LEATHER, Vector3(x, start + barrel * 1.0 - 0.0005, z), Vector3.UP, [[0.0, bore * 0.7], [0.0015, bore * 0.7]], 10)
	_bar(BRASS, [Vector3(0, start + barrel * 0.94, z + bore * 1.0), Vector3(0, start + barrel * 0.955, z + bore * 1.35)], 0.0022, 5)  # the bead
	var fat := 0.0165 if look != "double_pistol" else 0.022
	var end := start + barrel * (0.9 if look in ["musket", "carbine"] else 0.72)
	if long:  # butt, wrist, lock, forestock
		_carved(WOOD, [[Vector2(-0.40, -0.066), 0.017, 0.062], [Vector2(-0.38, -0.064), 0.022, 0.064], [Vector2(-0.26, -0.046), 0.021, 0.050], [Vector2(-0.14, -0.020), 0.018, 0.029], [Vector2(-0.06, 0.002), 0.017, 0.022], [Vector2(0.0, 0.020), 0.020, 0.025], [Vector2(0.10, 0.033), 0.021, 0.026], [Vector2(0.18, 0.038), 0.018, 0.020], [Vector2(end - 0.02, 0.041), 0.0145, 0.014], [Vector2(end, 0.041), 0.011, 0.010]], 14, 0.12)
		_carved(BRASS, [[Vector2(-0.408, -0.067), 0.018, 0.064], [Vector2(-0.396, -0.0655), 0.0215, 0.0655]], 14, 0.12)
	else:  # a pistol's bent grip and its cap
		_carved(WOOD, [[Vector2(-0.075, -0.082), 0.020, 0.021], [Vector2(-0.055, -0.060), 0.0175, 0.018], [Vector2(-0.030, -0.030), 0.0165, 0.0175], [Vector2(0.0, 0.002), 0.017, 0.021], [Vector2(0.045, 0.028), fat * 1.1, 0.024], [Vector2(0.11, 0.036), fat * 1.05, 0.021], [Vector2(0.15, 0.039), fat * 0.95, 0.016], [Vector2(end - 0.015, 0.041), fat * 0.85, 0.012], [Vector2(end, 0.041), fat * 0.6, 0.008]], 14, 0.12)
		_turned(BRASS, Vector3(0, -0.066, -0.072), Vector3(0, -0.62, -0.78), [[0.0, 0.020], [0.008, 0.0245], [0.018, 0.022], [0.026, 0.009]], 14)
	# the ramrod under the barrel, and its pipes
	var rod := start + barrel * 0.95
	_turned(PALE, Vector3(0, 0.13, 0.021), Vector3.UP, [[0.0, 0.0036], [rod - 0.14, 0.0036], [rod - 0.135, 0.0058], [rod - 0.13, 0.0052]], 7)
	for u: float in ([0.35, 0.7] if long else [0.6]):
		_turned(BRASS, Vector3(0, start + barrel * u, 0.021), Vector3.UP, [[0.0, 0.0058], [0.022, 0.0058]], 9)
	if look in ["musket", "carbine"]:  # bands round wood and iron
		for u: float in [0.5, 0.82]:
			_carved(BRASS, [[Vector2(start + barrel * u, 0.046), 0.0168, 0.022], [Vector2(start + barrel * u + 0.012, 0.046), 0.0168, 0.022]], 14, 0.2)
	# trigger and guard
	_arc(BRASS, Vector3(0, 0.052, 0.008), Vector3(0, 0.036, 0), Vector3(0, 0, -0.031), -0.15, PI + 0.15, 0.0028)
	for y: float in ([0.046, 0.060] if look == "double_pistol" else [0.052]):
		_bar(IRON, [Vector3(0, y, 0.010), Vector3(0, y + 0.004, -0.004), Vector3(0, y + 0.001, -0.015)], 0.0024, 6)
	# the lock: plate, cock with its flint, steel, pan (one each side with two barrels)
	for side: float in ([1.0, -1.0] if look == "double_pistol" else [1.0]):
		var x := side * (fat * 1.05 + 0.002 if not long else 0.0215)
		var plate: Array = []
		for s: Array in [[0.004, 0.006], [0.02, 0.011], [0.09, 0.012], [0.115, 0.006]]:
			plate.append(PackedVector3Array([Vector3(x - 0.002 * side, s[0], 0.040 - s[1]), Vector3(x + 0.003 * side, s[0], 0.040 - s[1]), Vector3(x + 0.003 * side, s[0], 0.040 + s[1]), Vector3(x - 0.002 * side, s[0], 0.040 + s[1])]))
		_loft(STEEL, plate, false)
		var out := x + 0.0065 * side
		_bar(STEEL, [Vector3(out, 0.034, 0.042), Vector3(out, 0.022, 0.058), Vector3(out, 0.030, 0.074), Vector3(out, 0.043, 0.080)], 0.0042, 7)
		_carved(LEATHER, [[Vector2(0.041, 0.080), 0.006, 0.0055], [Vector2(0.049, 0.079), 0.006, 0.0048]], 6, 0.8)
		_carved(PALE, [[Vector2(0.048, 0.079), 0.0045, 0.0026], [Vector2(0.056, 0.077), 0.004, 0.0008]], 6, 0.9)
		_bar(STEEL, [Vector3(out, 0.074, 0.054), Vector3(out, 0.070, 0.066), Vector3(out, 0.063, 0.086)], 0.0040, 6)
		_carved(STEEL, [[Vector2(0.060, 0.052), 0.0055, 0.003], [Vector2(0.080, 0.052), 0.0055, 0.003]], 8, 0.6)
