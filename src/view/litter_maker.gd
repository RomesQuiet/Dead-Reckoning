extends RefCounted
## The small things that lie and grow on the ground (developer, 2026-12-29: "work on the detail diversity"): twigs, leaves,
## ferns, mushrooms, cones, shells, seaweed, driftwood, bones, agaves, flowers of many kinds... Each is a handful of
## triangles made in code, coloured point by point (COLOR.a = how much the wind moves it), drawn by litter.gdshader.
## `HERE` says what lies where: for each kind of land, [thing, how many in a square of 16 m, where]. grass_view.gd strews them
## (the same seed always lays the same things). Looks only: nothing here is big enough to stop you.

const VARIANTS := 4
## where: "land" grass and bare earth, "bare" only the bare patches, "shore" the beach
const SHORE := [["shell", 14.0, "shore"], ["pebbles", 7.0, "shore"], ["seaweed", 12.0, "shore"], ["driftwood", 1.3, "shore"], ["stick", 2.5, "shore"]]  # (most of it is thrown out again: it lies in the line the tide leaves)
const HERE := {
	"tropical": [["bigleaf", 1.6, "land"], ["fern", 2.0, "land"], ["leaves:dry", 5.0, "land"], ["coconut", 0.5, "land"], ["coconut", 0.5, "shore"], ["starfish", 3.0, "shore"], ["hibiscus", 1.0, "land"], ["stick", 1.0, "land"], ["frond", 1.0, "land"], ["frond", 0.7, "shore"]],
	"temperate": [["daisies", 5.0, "land"], ["poppies", 1.6, "land"], ["clover", 7.0, "land"], ["fern", 1.0, "land"], ["leaves:green", 3.0, "land"], ["stick", 1.6, "land"], ["shroom", 0.7, "land"], ["bluebells", 1.4, "land"], ["pebbles", 1.0, "bare"]],
	"autumn": [["leaves:autumn", 20.0, "land"], ["shroom", 2.2, "land"], ["stick", 2.5, "land"], ["fern:rust", 2.4, "land"], ["apples", 0.35, "land"], ["cone", 1.0, "land"], ["heather", 0.8, "land"], ["pebbles", 1.0, "bare"]],
	"snowy": [["cone", 2.0, "land"], ["stick", 2.0, "land"], ["heather", 2.0, "land"], ["moss", 2.5, "land"], ["pebbles", 3.0, "land"], ["fern:rust", 0.6, "land"], ["antler", 0.08, "land"]],
	"desert": [["pebbles", 6.0, "land"], ["agave", 0.8, "land"], ["tumble", 0.7, "land"], ["bones", 0.25, "land"], ["skull", 0.05, "land"], ["succulent", 2.0, "land"], ["stick", 0.6, "land"]],
	"volcanic": [["shards", 9.0, "land"], ["shards", 5.0, "shore"], ["succulent", 1.2, "land"], ["moss", 2.5, "land"], ["stick:burnt", 1.0, "land"], ["fern", 0.5, "land"]],
	"swamp": [["bigleaf", 2.0, "land"], ["horsetail", 5.0, "land"], ["shroom", 2.4, "land"], ["moss", 4.0, "land"], ["fern", 2.2, "land"], ["leaves:dry", 6.0, "land"], ["stick", 3.0, "land"]],
	"savanna": [["tumble", 0.8, "land"], ["bones", 0.35, "land"], ["skull", 0.06, "land"], ["leaves:dry", 4.0, "land"], ["agave", 0.5, "land"], ["stick", 1.6, "land"], ["pebbles", 3.0, "bare"], ["daisies:gold", 2.0, "land"]],
	"highland": [["heather", 9.0, "land"], ["moss", 4.0, "land"], ["pebbles", 4.0, "land"], ["daisies", 2.0, "land"], ["thistle", 1.6, "land"], ["antler", 0.06, "land"], ["bluebells", 1.0, "land"]],
	"blossom": [["petals", 16.0, "land"], ["daisies", 4.0, "land"], ["lavender", 2.4, "land"], ["bluebells", 2.0, "land"], ["clover", 5.0, "land"], ["leaves:green", 2.0, "land"], ["stick", 1.0, "land"]],
	"badlands": [["pebbles:red", 9.0, "land"], ["agave", 0.7, "land"], ["tumble", 1.0, "land"], ["bones", 0.35, "land"], ["skull", 0.08, "land"], ["succulent", 1.4, "land"], ["stick:burnt", 0.6, "land"]],
	"jungle": [["bigleaf", 5.0, "land"], ["fern", 6.5, "land"], ["leaves:dry", 10.0, "land"], ["shroom:red", 1.6, "land"], ["hibiscus", 1.6, "land"], ["frond", 2.0, "land"], ["stick", 3.0, "land"], ["moss", 3.0, "land"]],
}
const LEAVES := {"dry": ["#6e5230", "#80633a", "#57422a", "#8f7546"], "green": ["#54682f", "#6b7a3c", "#7f7440"], "autumn": ["#a8481c", "#c4862a", "#8a3418", "#b5641f", "#7a4a24", "#d09a3a"]}

static var _made := {}  ## "kind#variant" -> [points, normals, colours]


const THICK := 6.5  ## how many times the numbers above really lie there


static func table(biome: String) -> Array:
	return (HERE.get(biome, []) as Array) + SHORE


## Makes everything once, before the grass's threads ask for it.
static func warm() -> void:
	if not _made.is_empty():
		return
	for b: String in HERE:
		for t: Array in table(b):
			for v in VARIANTS:
				piece(t[0], v)


static func piece(kind: String, v: int) -> Array:
	var key := "%s#%d" % [kind, v]
	if not _made.has(key):
		var m := new()
		m.rng.seed = hash(["litter", kind, v])
		m.call("_" + kind.get_slice(":", 0), kind.get_slice(":", 1) if kind.contains(":") else "")
		_made[key] = [m.p, m.n, m.c]
	return _made[key]


var rng := RandomNumberGenerator.new()
var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var soft := Vector3.ZERO  ## not zero: every face looks mostly this way (a mass of leaves is lit as one, not as a hundred mirrors)


func r(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func pick(l: Array) -> Color:
	var k := Color(str(l[rng.randi() % l.size()]))
	var s := r(0.82, 1.14)
	return Color(minf(k.r * s, 1.0), minf(k.g * s, 1.0), minf(k.b * s, 1.0), 0.0)


func tri(a: Vector3, b: Vector3, d: Vector3, ca: Color, cb: Color, cd: Color, up := Vector3.ZERO) -> void:
	var nn := (d - a).cross(b - a).normalized() if up == Vector3.ZERO else up
	if soft != Vector3.ZERO:
		nn = (nn * (0.45 if nn.dot(soft) > 0.0 else -0.45) + soft).normalized()
	p.append_array([a, b, d])
	n.append_array([nn, nn, nn])
	c.append_array([ca, cb, cd])


## A bent rod through `pts`, `sides` flat sides, thick `r0` at the start and `r1` at the end.
func rod(pts: Array, r0: float, r1: float, sides: int, col: Color, tip := Color(0, 0, 0, -1)) -> void:
	var end := tip if tip.a >= 0.0 else col
	var last: Array = []
	for i in pts.size():
		var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var u := s.cross(d)
		var t := float(i) / (pts.size() - 1)
		var ring: Array = []
		for k in sides:
			var a := TAU * k / sides
			ring.append([(s * cos(a) + u * sin(a)), pts[i] + (s * cos(a) + u * sin(a)) * lerpf(r0, r1, t), col.lerp(end, t)])
		if i > 0:
			for k in sides:
				var a0: Array = last[k]
				var a1: Array = last[(k + 1) % sides]
				var b0: Array = ring[k]
				var b1: Array = ring[(k + 1) % sides]
				for q: Array in [a0, a1, b0, a1, b1, b0]:
					p.append(q[1])
					n.append(q[0])
					c.append(q[2])
		last = ring


## A leaf: a midrib from `at` along `dir`, bending down by `droop`, `wide` across, folded a little along the rib.
func leaf(at: Vector3, dir: Vector3, long: float, wide: float, droop: float, col: Color, parts := 3, fold := 0.25, sway := 0.0) -> void:
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.95 else Vector3.RIGHT
	if parts == 1:  # the plain one: two halves folded along the rib
		var tip := at + dir * long + Vector3.DOWN * droop * long
		var mid := at + dir * long * 0.42 + Vector3.UP * wide * 0.5 * fold
		var deep := Color(col.r * 0.74, col.g * 0.74, col.b * 0.74, 0.0)
		var end := Color(col.r, col.g, col.b, sway)
		var half := Color(col.r * 0.88, col.g * 0.88, col.b * 0.88, sway * 0.4)
		tri(at, mid - side * wide * 0.5, tip, deep, end, end)
		tri(at, tip, mid + side * wide * 0.5, deep, end, half)
		return
	var last: Array = []
	var dark := Color(col.r * 0.72, col.g * 0.72, col.b * 0.72, 0.0)
	for i in parts + 1:
		var t := float(i) / parts
		var mid := at + dir * long * t + Vector3.DOWN * droop * long * t * t
		var w := wide * 0.5 * sin(PI * clampf(0.12 + 0.88 * t, 0.0, 1.0)) if i < parts else 0.0
		var k := dark.lerp(col, 0.4 + 0.6 * t)
		k.a = sway * t
		var up := Vector3.UP * w * fold
		var now := [mid - side * w + up, mid, mid + side * w + up, k, Color(k.r * 0.86, k.g * 0.86, k.b * 0.86, k.a)]
		if i > 0:
			for h: int in [0, 1]:
				tri(last[h], now[h], last[h + 1], last[3] if h == 0 else last[4], now[3] if h == 0 else now[4], last[4] if h == 0 else last[3])
				tri(now[h], now[h + 1], last[h + 1], now[3] if h == 0 else now[4], now[4] if h == 0 else now[3], last[4] if h == 0 else last[3])
		last = now


## A lump: `size` across, `jag` how rough. Its underside darker.
func lump(at: Vector3, size: Vector3, segs: int, rings: int, jag: float, col: Color, top := Color(0, 0, 0, -1)) -> void:
	segs = segs * 3 / 2
	rings += 2
	var grid: Array = []
	for j in rings + 1:
		var row: Array = []
		var b := PI * j / rings
		for i in segs:
			var a := TAU * i / segs
			var q := 1.0 + (r(-jag, jag) if j > 0 and j < rings else 0.0)
			row.append(at + Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a)) * size * 0.5 * q)
		grid.append(row)
	for j in rings:
		for i in segs:
			var a: Vector3 = grid[j][i]
			var b: Vector3 = grid[j][(i + 1) % segs]
			var d: Vector3 = grid[j + 1][i]
			var e: Vector3 = grid[j + 1][(i + 1) % segs]
			var t0 := float(j) / rings
			var k0 := (top if top.a >= 0.0 else col).lerp(col, clampf(t0 * 2.0, 0.0, 1.0)) * lerpf(1.08, 0.6, t0)
			var k1 := (top if top.a >= 0.0 else col).lerp(col, clampf((t0 + 1.0 / rings) * 2.0, 0.0, 1.0)) * lerpf(1.08, 0.6, t0 + 1.0 / rings)
			k0.a = 0.0
			k1.a = 0.0
			var out := ((a + b + d + e) / 4.0 - at).normalized()
			if j > 0:
				tri(a, b, d, k0, k0, k1, (out + Vector3(0, 0.1, 0)).normalized() if jag < 0.1 else _face(a, b, d, out))
			if j < rings - 1:
				tri(b, e, d, k0, k1, k1, (out + Vector3(0, 0.1, 0)).normalized() if jag < 0.1 else _face(b, e, d, out))


func _face(a: Vector3, b: Vector3, d: Vector3, out: Vector3) -> Vector3:
	var f := (b - a).cross(d - a).normalized()
	return f if f.dot(out) > 0.0 else -f


func flat(rad: float) -> Vector3:
	var a := r(0, TAU)
	return Vector3(cos(a), 0, sin(a)) * rad * sqrt(rng.randf())


func out(a: float, lift: float) -> Vector3:
	return Vector3(cos(a) * cos(lift), sin(lift), sin(a) * cos(lift))


# ---------------------------------------------------------------- what there is


func _stick(what: String) -> void:
	var col := pick(["#5d4a37", "#6f5a44", "#4c3d30", "#7d6a54"]) if what != "burnt" else pick(["#1d1916", "#2a2521"])
	var long := r(0.4, 1.3)
	var pts: Array = [Vector3(-long / 2.0, 0.02, 0)]
	for k in 4:
		pts.append(Vector3(-long / 2.0 + long * (k + 1) / 4.0, r(0.015, 0.06), r(-0.06, 0.06)))
	var thick := long * r(0.012, 0.022)
	rod(pts, thick, thick * 0.35, 5, col)
	for k in 3:  # its own twigs
		var at: Vector3 = pts[1 + k]
		var d := Vector3(r(0.3, 1.0), r(0.0, 0.45), r(0.5, 1.0) * (1.0 if k % 2 == 0 else -1.0)).normalized() * long * r(0.15, 0.35)
		rod([at, at + d * 0.55 + Vector3(0, 0.01, 0), at + d], thick * 0.55, thick * 0.2, 4, col)


func _driftwood(_w: String) -> void:
	var col := pick(["#a89d8b", "#968c7d", "#b8ad9b"])
	var long := r(1.2, 2.3)
	var pts: Array = []
	var z := 0.0
	for k in 6:
		z += r(-0.09, 0.09)
		pts.append(Vector3(-long / 2.0 + long * k / 5.0, r(0.03, 0.12), z))
	rod(pts, long * 0.045, long * 0.018, 7, col)
	for k in 2:
		var at: Vector3 = pts[2 + k * 2]
		rod([at, at + Vector3(r(0.1, 0.25), r(0.12, 0.3), r(-0.25, 0.25)), at + Vector3(r(0.25, 0.4), r(0.2, 0.45), r(-0.4, 0.4))], long * 0.022, long * 0.006, 5, col)


func _leaves(what: String) -> void:
	for k in 9 + rng.randi() % 7:
		var at := flat(0.75) + Vector3(0, r(0.012, 0.035), 0)
		var s := r(0.07, 0.15)
		leaf(at, out(r(0, TAU), r(-0.05, 0.35)), s, s * r(0.5, 0.75), r(-0.1, 0.4), pick(LEAVES.get(what, LEAVES.dry)), 2, r(0.1, 0.9))


func _petals(_w: String) -> void:
	for k in 22:
		var s := r(0.022, 0.04)
		leaf(flat(0.9) + Vector3(0, r(0.02, 0.05), 0), out(r(0, TAU), r(0.0, 0.5)), s, s * 0.8, 0.1, pick(["#e6bfc6", "#d9a3ae", "#eed9d6", "#cf8f9f"]), 1, 0.4)


func _fern(what: String) -> void:
	var rust := what == "rust"
	var fronds := 6 + rng.randi() % 4
	for k in fronds:
		var a := TAU * k / fronds + r(-0.25, 0.25)
		var long := r(0.38, 0.72)
		var lift := r(0.7, 1.15)
		var col := pick(["#4d6a2e", "#5b7a38", "#3f5a2a"]) if not rust else pick(["#8a5a26", "#9c6c2e", "#6e4822"])
		var d := out(a, lift)
		var last := Vector3.ZERO
		var side := Vector3(-sin(a), 0, cos(a))
		for i in range(1, 10):  # the rib arches over; a pair of leaflets at each step, the longest a third of the way up
			var t := i / 9.0
			var at := d * long * t + Vector3.DOWN * long * 0.75 * t * t
			var w := long * 0.30 * sin(PI * pow(t, 0.62)) + 0.008
			var along := (at - last).normalized()
			var kk := Color(col.r * (0.65 + 0.45 * t), col.g * (0.65 + 0.45 * t), col.b * (0.65 + 0.45 * t), t * 0.5)
			var root := (at + last) / 2.0
			for s: float in [-1.0, 1.0]:
				tri(last, root + side * s * w + along * w * 0.45 + Vector3.DOWN * w * 0.25, at, kk, kk, kk, (Vector3.UP + along * 0.2 + side * s * 0.25).normalized())
			last = at


func _bigleaf(_w: String) -> void:
	for k in 4 + rng.randi() % 4:
		var a := r(0, TAU)
		var d := out(a, r(0.75, 1.3))
		var stem := r(0.25, 0.6)
		var col := pick(["#41602c", "#527234", "#36522a", "#5f7a35"])
		var top := d * stem
		rod([Vector3.ZERO, top * 0.6 + Vector3(0, 0.03, 0), top], 0.010, 0.006, 4, Color(0.27, 0.35, 0.15, 0.0), Color(0.3, 0.4, 0.17, 0.35))
		leaf(top, out(a, r(-0.35, 0.15)), r(0.3, 0.55), r(0.2, 0.36), 0.35, col, 5, 0.22, 0.5)


func _frond(_w: String) -> void:  # a fallen palm frond, dry
	var col := pick(["#8a7146", "#9c8353", "#73603c"])
	var long := r(1.3, 2.1)
	var bow := r(-0.25, 0.25)
	for i in range(1, 34):
		var t := i / 33.0
		var at := Vector3(long * t, 0.05 + 0.05 * sin(t * 5.0), bow * t * t)
		for s: float in [-1.0, 1.0]:
			leaf(at, Vector3(0.75, r(-0.05, 0.12), s * r(0.7, 1.0)).normalized(), long * r(0.17, 0.26) * sin(PI * (0.15 + 0.8 * t)), 0.026, r(0.05, 0.3), col, 1, 0.4)
	rod([Vector3(0, 0.03, 0), Vector3(long * 0.5, 0.07, bow * 0.25), Vector3(long, 0.05, bow)], 0.022, 0.005, 4, col)


func _shroom(what: String) -> void:
	for k in 2 + rng.randi() % 4:
		var at := flat(0.16)
		var h := r(0.05, 0.12)
		var w := h * r(0.8, 1.3)
		var cap := pick(["#8a6240", "#a88158", "#6e4a30", "#c3a77c"]) if what != "red" else pick(["#8f2f1e", "#a8432a", "#7a2a1c"])
		rod([at, at + Vector3(r(-0.01, 0.01), h * 0.6, 0), at + Vector3(0, h, 0)], h * 0.13, h * 0.10, 6, Color("#cdbf9f", 0.0))
		var rim: Array = []
		for i in 9:
			rim.append(at + Vector3(cos(TAU * i / 9.0) * w * 0.5, h * 0.92, sin(TAU * i / 9.0) * w * 0.5))
		for i in 9:
			var a: Vector3 = rim[i]
			var b: Vector3 = rim[(i + 1) % 9]
			var m := at + Vector3(0, h + w * 0.20, 0)
			var a2 := a.lerp(m, 0.5) + Vector3(0, w * 0.09, 0)
			var b2 := b.lerp(m, 0.5) + Vector3(0, w * 0.09, 0)
			var o := ((a + b) / 2.0 - at - Vector3(0, h, 0)).normalized()
			var low := Color(cap.r * 0.75, cap.g * 0.75, cap.b * 0.75, 0.0)
			tri(a, b, b2, low, low, cap, (o + Vector3.UP * 0.7).normalized())
			tri(a, b2, a2, low, cap, cap, (o + Vector3.UP * 0.7).normalized())
			tri(a2, b2, m, cap, cap, cap, (o * 0.3 + Vector3.UP).normalized())
			tri(b, a, at + Vector3(0, h * 0.85, 0), low, low, Color(0.5, 0.43, 0.33, 0.0), Vector3.DOWN)


func _cone(_w: String) -> void:
	for k in 1 + rng.randi() % 3:
		var at := flat(0.4) + Vector3(0, 0.03, 0)
		var a := r(0, TAU)
		var d := Vector3(cos(a), 0, sin(a))
		for j in 7:
			var t := j / 6.0
			var w := 0.032 * sin(PI * (0.2 + 0.7 * t)) + 0.004
			for i in 7:
				var b := TAU * (i + 0.5 * (j % 2)) / 7.0
				var o := (d.cross(Vector3.UP) * cos(b) + Vector3.UP * sin(b))
				var q := at + d * 0.09 * t
				tri(q + o * w * 0.5, q + o * w * 1.25 + d * 0.012 + d.cross(o) * 0.012, q + o * w * 1.25 + d * 0.012 - d.cross(o) * 0.012, Color("#3b2a1c", 0.0), Color("#7a5a38", 0.0), Color("#7a5a38", 0.0), (o + d * 0.3).normalized())


func _coconut(_w: String) -> void:
	for k in 1 + rng.randi() % 2:
		var at := flat(0.5)
		lump(at + Vector3(0, 0.09, 0), Vector3(0.21, 0.19, 0.21) * r(0.85, 1.1), 9, 6, 0.03, pick(["#5f4a30", "#76603c", "#6b6a38"]))


func _apples(_w: String) -> void:
	for k in 5 + rng.randi() % 5:
		var s := r(0.06, 0.085)
		lump(flat(0.9) + Vector3(0, s * 0.45, 0), Vector3(s, s * 0.92, s), 8, 5, 0.02, pick(["#8f3a22", "#a8682a", "#8a7a34", "#6e2c1c"]))


func _pebbles(what: String) -> void:
	var cols: Array = ["#8a8378", "#a39b8d", "#6d6963", "#94897a"] if what != "red" else ["#8a5038", "#a3664a", "#74422f", "#b0805f"]
	for k in 7 + rng.randi() % 5:
		var s := r(0.03, 0.13) if k > 0 else r(0.12, 0.22)
		lump(flat(0.6) + Vector3(0, s * 0.18, 0), Vector3(s, s * r(0.5, 0.75), s * r(0.7, 1.1)), 6, 4, 0.16, pick(cols))


func _shards(_w: String) -> void:
	for k in 5 + rng.randi() % 4:
		var s := r(0.06, 0.24)
		lump(flat(0.6) + Vector3(0, s * 0.2, 0), Vector3(s, s * r(0.6, 1.2), s * r(0.5, 0.9)), 5, 3, 0.34, pick(["#2a2726", "#1f1d1d", "#3a332f", "#45352d"]))


func _shell(_w: String) -> void:
	for k in 1 + rng.randi() % 3:
		var at := flat(0.6) + Vector3(0, 0.012, 0)
		var s := r(0.035, 0.075)
		var a0 := r(0, TAU)
		var col := pick(["#d8c6ab", "#c9a58a", "#e4dccb", "#b98a76", "#a79a8c"])
		if rng.randf() < 0.6:  # a fan, ribbed
			var last := Vector3.ZERO
			for i in 10:
				var a := a0 - 1.05 + 2.1 * i / 9.0
				var q := at + Vector3(cos(a), 0, sin(a)) * s * (1.0 if i % 2 == 0 else 0.93) + Vector3(0, 0.004, 0)
				var hump := at + Vector3(cos(a), 0, sin(a)) * s * 0.55 + Vector3(0, s * (0.42 if i % 2 == 0 else 0.34), 0)
				if i > 0:
					var lh := last.lerp(at, 0.45) + Vector3(0, s * 0.38, 0)
					var kk := Color(col.r * (0.85 if i % 2 == 0 else 1.0), col.g * (0.85 if i % 2 == 0 else 1.0), col.b * (0.85 if i % 2 == 0 else 1.0), 0.0)
					tri(at, lh, hump, col, kk, kk)
					tri(lh, last, hump, kk, col, kk)
					tri(last, q, hump, col, col, kk)
				last = q
		else:  # a whelk: a cone wound up
			var d := Vector3(cos(a0), 0.1, sin(a0))
			for j in 5:
				lump(at + d * s * 0.42 * j + Vector3(0, s * 0.3, 0), Vector3.ONE * s * (0.95 - 0.19 * j), 7, 4, 0.03, Color(col.r * (0.86 if j % 2 == 0 else 1.0), col.g * (0.86 if j % 2 == 0 else 1.0), col.b * (0.86 if j % 2 == 0 else 1.0), 0.0))


func _starfish(_w: String) -> void:
	var col := pick(["#a8562f", "#b5713c", "#8a4634"])
	var s := r(0.07, 0.13)
	var t0 := r(0, TAU)
	for i in 5:
		var a := t0 + TAU * i / 5.0
		var tip := Vector3(cos(a), 0.0, sin(a)) * s + Vector3(0, 0.006, 0)
		for h: float in [-1.0, 1.0]:
			var b := a + h * TAU / 10.0
			tri(Vector3(0, s * 0.22, 0), tip + Vector3(0, 0.006, 0), Vector3(cos(b), 0, sin(b)) * s * 0.36 + Vector3(0, 0.004, 0), col * 1.1, col, col * 0.75, (Vector3.UP * 1.4 + Vector3(cos(b), 0, sin(b))).normalized())


func _seaweed(_w: String) -> void:
	for k in 9:
		var a := r(0, TAU)
		var col := pick(["#3b3a1f", "#4d4826", "#2f3320", "#5a4a28"])
		var at := flat(0.35) + Vector3(0, r(0.01, 0.03), 0)
		var last := at
		var w := r(0.02, 0.05)
		for i in 5:
			a += r(-0.7, 0.7)
			var q := last + Vector3(cos(a), 0, sin(a)) * r(0.08, 0.16)
			q.y = r(0.008, 0.05)
			var s := Vector3(-sin(a), 0.2, cos(a)) * w * (1.0 - i * 0.12)
			tri(last - s, q - s, last + s, col, col, col, Vector3.UP)
			tri(q - s, q + s, last + s, col, col * 1.15, col, Vector3.UP)
			last = q


func _bones(_w: String) -> void:
	var col := Color("#cabfa8", 0.0)
	for k in 4 + rng.randi() % 3:  # ribs, half sunk
		var x := (k - 2) * 0.13
		rod([Vector3(x, -0.02, -0.16), Vector3(x + 0.02, 0.2, -0.17), Vector3(x + 0.03, 0.29, -0.03), Vector3(x + 0.03, 0.27, 0.08)], 0.014, 0.007, 5, col)
	rod([Vector3(-0.4, 0.03, 0.12), Vector3(0.0, 0.05, 0.16), Vector3(0.42, 0.03, 0.12)], 0.024, 0.018, 6, col)


func _skull(_w: String) -> void:  # some horned beast's
	var col := Color("#cfc5ae", 0.0)
	lump(Vector3(0, 0.11, 0), Vector3(0.2, 0.2, 0.24), 9, 6, 0.04, col)
	lump(Vector3(0, 0.07, 0.19), Vector3(0.12, 0.12, 0.3), 8, 5, 0.04, col)
	for s: float in [-1.0, 1.0]:
		rod([Vector3(s * 0.08, 0.17, -0.02), Vector3(s * 0.24, 0.24, -0.04), Vector3(s * 0.36, 0.38, 0.0), Vector3(s * 0.37, 0.52, 0.05)], 0.03, 0.005, 6, Color("#7d6c55", 0.0))
		lump(Vector3(s * 0.065, 0.13, 0.085), Vector3(0.05, 0.05, 0.04), 6, 4, 0.0, Color("#17130f", 0.0))


func _antler(_w: String) -> void:
	var col := Color("#9b8467", 0.0)
	var main := [Vector3(0, 0.02, 0), Vector3(0.18, 0.1, 0.03), Vector3(0.38, 0.13, 0.14), Vector3(0.55, 0.08, 0.32)]
	rod(main, 0.02, 0.007, 6, col)
	for k in 3:
		var at: Vector3 = main[k + 1]
		rod([at, at + Vector3(0.06, 0.13, -0.09), at + Vector3(0.1, 0.24, -0.1)], 0.012, 0.003, 5, col)


func _agave(_w: String) -> void:
	var col := pick(["#6c7f62", "#7d8d6e", "#5e7058"])
	var s := r(0.28, 0.6)
	for ring in 3:
		var many := 11 - ring * 3
		for k in many:
			var a := TAU * (k + ring * 0.4) / many + r(-0.08, 0.08)
			leaf(Vector3(0, 0.02 * ring, 0), out(a, 0.35 + ring * 0.42), s * r(0.85, 1.1), s * 0.19, 0.12, Color(col.r * (0.85 + ring * 0.1), col.g * (0.85 + ring * 0.1), col.b * (0.85 + ring * 0.1), 0.0), 4, 0.75)


func _succulent(_w: String) -> void:
	for k in 1 + rng.randi() % 3:
		var at := flat(0.3)
		var s := r(0.05, 0.11)
		var col := pick(["#7c8a62", "#8c7f66", "#6e8068", "#96705f"])
		for ring in 3:
			for i in 7 - ring:
				leaf(at, out(TAU * (i + ring * 0.5) / (7 - ring), 0.25 + ring * 0.45), s * (1.0 - ring * 0.2), s * 0.5, -0.1, col, 2, 0.5)


func _tumble(_w: String) -> void:
	var col := pick(["#9a8052", "#83693f", "#ab9364"])
	var s := r(0.18, 0.34)
	for k in 26:
		var a := out(r(0, TAU), r(-1.0, 1.4)) * s
		var b := out(r(0, TAU), r(-1.0, 1.4)) * s
		var m := (a + b).normalized() * s * 1.05
		rod([a + Vector3(0, s, 0), m + Vector3(0, s, 0), b + Vector3(0, s, 0)], 0.006, 0.003, 3, col)


func _moss(_w: String) -> void:
	for k in 3 + rng.randi() % 3:
		var s := r(0.12, 0.34)
		lump(flat(0.35) + Vector3(0, s * 0.03, 0), Vector3(s, s * 0.32, s * r(0.7, 1.0)), 9, 5, 0.09, pick(["#4f5c26", "#5f6b2c", "#6d7434", "#414f24"]), pick(["#76803a", "#6a7a35"]))


func _horsetail(_w: String) -> void:
	for k in 6 + rng.randi() % 6:
		var at := flat(0.35)
		var h := r(0.35, 0.95)
		var top := at + Vector3(r(-0.12, 0.12), h, r(-0.12, 0.12))
		var col := pick(["#5a6a34", "#6d7a3c", "#4a5a30"])
		rod([at, at.lerp(top, 0.5) + Vector3(r(-0.02, 0.02), 0, 0), top], 0.007, 0.003, 4, col, Color(col.r, col.g, col.b, 0.8))
		if k % 3 == 0:
			lump(top, Vector3(0.022, 0.11, 0.022), 6, 5, 0.0, Color("#4a3320", 0.8))


## Flowers: stems with a bit of leaf, and heads of `petals` petals.
func _bloom(many: int, spread: float, tall: Vector2, petals: int, wide: float, cols: Array, heart: String, cup := 0.3) -> void:
	for k in many:
		var at := flat(spread)
		var h := r(tall.x, tall.y)
		var top := at + Vector3(r(-0.05, 0.05), h, r(-0.05, 0.05))
		var green := Color(0.30, 0.38, 0.17, 0.0)
		rod([at, at.lerp(top, 0.55) + Vector3(r(-0.015, 0.015), 0, 0), top], 0.0035, 0.0025, 3, green, Color(0.33, 0.42, 0.19, 0.6))
		leaf(at + Vector3(0, h * 0.12, 0), out(r(0, TAU), 0.7), h * 0.4, 0.02, 0.4, Color(0.31, 0.41, 0.18, 0.0), 2, 0.3, 0.3)
		var col := pick(cols)
		var tilt := Vector3(r(-0.3, 0.3), 1.0, r(-0.3, 0.3)).normalized()
		var s := tilt.cross(Vector3.RIGHT).normalized()
		var u := tilt.cross(s)
		for i in petals:
			var a := TAU * i / petals
			var o := (s * cos(a) + u * sin(a))
			var e := (s * cos(a + PI / petals) + u * sin(a + PI / petals))
			var f := (s * cos(a - PI / petals) + u * sin(a - PI / petals))
			var pc := Color(col.r, col.g, col.b, 0.6)
			var in_ := Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 0.6)
			var tip := top + (o + tilt * cup) * wide
			tri(top, top + (e * 0.62 + tilt * cup * 0.4) * wide, tip, in_, pc, pc, (tilt + o * 0.2).normalized())
			tri(top, tip, top + (f * 0.62 + tilt * cup * 0.4) * wide, in_, pc, pc, (tilt + o * 0.2).normalized())
		if heart != "":
			lump(top + tilt * wide * 0.12, Vector3.ONE * wide * 0.5, 5, 3, 0.0, Color(heart, 0.0))


func _daisies(what: String) -> void:
	_bloom(6 + rng.randi() % 6, 0.5, Vector2(0.14, 0.32), 9, 0.036, ["#ddd6c4", "#e4dfd2"] if what != "gold" else ["#c2932f", "#b57f28"], "#b58a2a" if what != "gold" else "#4a3016", 0.12)


func _poppies(_w: String) -> void:
	_bloom(4 + rng.randi() % 4, 0.55, Vector2(0.28, 0.55), 4, 0.062, ["#a5321f", "#b5452a", "#8f2a1c"], "#1d1712", 0.5)


func _bluebells(_w: String) -> void:
	_bloom(9 + rng.randi() % 6, 0.45, Vector2(0.16, 0.36), 5, 0.032, ["#5d62a0", "#6f6bab", "#4d5590"], "", 0.9)


func _hibiscus(_w: String) -> void:
	for k in 9:
		leaf(flat(0.12) + Vector3(0, r(0.05, 0.3), 0), out(r(0, TAU), r(0.1, 0.8)), r(0.10, 0.2), 0.09, 0.3, pick(["#3f5f2a", "#4e7032"]), 3, 0.3, 0.3)
	_bloom(3 + rng.randi() % 3, 0.25, Vector2(0.28, 0.5), 5, 0.075, ["#b0392f", "#c26a3a", "#cf9a9a", "#d9cfc0"], "#c79a3a", 0.35)


func _clover(_w: String) -> void:
	for k in 24:
		var at := flat(0.55) + Vector3(0, r(0.03, 0.08), 0)
		var a := r(0, TAU)
		var col := pick(["#4b6a2c", "#587a34", "#42602a"])
		for i in 3:
			leaf(at, out(a + TAU * i / 3.0, 0.15), 0.05, 0.05, 0.1, col, 1, 0.2)
	_bloom(3, 0.5, Vector2(0.09, 0.16), 8, 0.02, ["#cdb9bd", "#d8cfc4"], "#c7b5b8", 0.8)


## A stalk with little florets all the way up its top half.
func _spike(many: int, spread: float, tall: Vector2, cols: Array, thick: float, share := 0.5) -> void:
	for k in many:
		var at := flat(spread)
		var h := r(tall.x, tall.y)
		var d := Vector3(at.x * 0.7, 1.0, at.z * 0.7).normalized()
		rod([at, at + d * h], 0.004, 0.002, 3, Color(0.36, 0.38, 0.22, 0.0), Color(0.36, 0.38, 0.22, 0.6))
		var col := pick(cols)
		for i in 9:
			var t := 1.0 - share + share * i / 8.0
			var a := i * 2.4
			var w := thick * (1.15 - 0.7 * (t - 1.0 + share) / share)
			var q := at + d * h * t
			var o := Vector3(cos(a), 0.5, sin(a)).normalized()
			var kk := Color(col.r * (0.8 + 0.3 * t), col.g * (0.8 + 0.3 * t), col.b * (0.8 + 0.3 * t), 0.6 * t)
			tri(q, q + o * w + Vector3(0, w * 0.7, 0), q + Vector3(-o.z, 0.3, o.x) * w, kk, kk, kk, o)
			tri(q, q - o * w * Vector3(1, -1, 1) + Vector3(0, w * 0.5, 0), q + Vector3(o.z, 0.3, -o.x) * w, kk, kk, kk, -o * Vector3(1, -1, 1))


func _lavender(_w: String) -> void:
	_spike(16, 0.16, Vector2(0.28, 0.5), ["#6d5f92", "#7c6aa0", "#5d5486"], 0.016)


func _heather(_w: String) -> void:
	_spike(26, 0.26, Vector2(0.14, 0.32), ["#8a5a78", "#9c6a86", "#734a62", "#6e5a40"], 0.018, 0.75)


func _thistle(_w: String) -> void:
	for k in 7:
		leaf(Vector3(0, 0.02, 0), out(TAU * k / 7.0, 0.35), 0.24, 0.07, 0.25, pick(["#5f6e48", "#6d7a55"]), 3, 0.6)
	for k in 3:
		var top := Vector3(r(-0.12, 0.12), r(0.35, 0.7), r(-0.12, 0.12))
		rod([Vector3.ZERO, top * 0.5, top], 0.008, 0.005, 4, Color("#6a7650", 0.0), Color("#6a7650", 0.4))
		lump(top, Vector3(0.05, 0.05, 0.05), 7, 4, 0.05, Color("#5f6a45", 0.0))
		for i in 12:
			var o := out(r(0, TAU), r(0.6, 1.5))
			tri(top + Vector3(0, 0.015, 0), top + o * 0.055, top + o * 0.05 + Vector3(0.007, 0, 0.007), Color("#7a4a78", 0.4), Color("#9a6496", 0.4), Color("#9a6496", 0.4), o)
