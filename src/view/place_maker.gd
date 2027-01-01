extends "res://src/view/prop_maker.gd".Maker
## Builds the landmarks of src/sim/places.gd (2026-12-26): each from its own seed, so no two arches are missing the same stones.
## Only fills arrays: runs on a worker thread. Origin = on the ground in the middle, y up; everything reaches a bit into the
## ground, which is never quite level. Looks: docs/STYLE.md (weathered, hand-made; stones are not boxes).

const Self := preload("res://src/view/place_maker.gd")


## {surface material: mesh arrays} of one landmark.
static func work(kind: String, seed_: int) -> Dictionary:
	var m := Self.new(seed_)
	m.call(kind)
	var out := {}
	for what: String in m.st:
		var s: SurfaceTool = m.st[what]
		s.generate_normals()
		out[what] = s.commit_to_arrays()
	return out


func r(a: float, b: float) -> float:
	return rng.randf_range(a, b)


func turn(y: float, lean := 0.0) -> Basis:
	return Basis(Vector3.UP, y) * Basis(Vector3(cos(y * 3.7), 0, sin(y * 3.7)).normalized(), lean)


## A hewn block: no corner quite where it should be.
func block(what: String, c: Vector3, size: Vector3, b := Basis(), jit := 0.06) -> void:
	var s := _tool(what)
	s.set_smooth_group(4294967295)
	var j := minf(minf(size.x, size.y), size.z) * jit * 2.0
	var p := []
	for i in 8:
		p.append(c + b * (Vector3(size.x * (0.5 if i & 1 else -0.5), size.y * (0.5 if i & 2 else -0.5), size.z * (0.5 if i & 4 else -0.5)) + Vector3(r(-j, j), r(-j, j), r(-j, j))))
	for f: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		_quad(s, p[f[0]], p[f[1]], p[f[2]], p[f[3]], ((p[f[0]] + p[f[2]]) / 2.0 - c).normalized())


## A stone nobody cut.
func boulder(what: String, c: Vector3, size: Vector3, b := Basis(), jit := 0.16) -> void:
	var s := _tool(what)
	var big := maxf(size.x, maxf(size.y, size.z)) > 1.25
	var mid_ := not big and maxf(size.x, maxf(size.y, size.z)) > 0.36
	s.set_smooth_group(0 if big or mid_ else 4294967295)  # (a big one is worn round, with dents; small ones are chips)
	var tiny := maxf(size.x, maxf(size.y, size.z)) < 0.1
	var SIDES := 16 if big else (12 if mid_ else (5 if tiny else 9))
	var RINGS := 11 if big else (8 if mid_ else (3 if tiny else 6))
	var dents := []
	for k in 9:
		dents.append([Vector3(r(-1, 1), r(-1, 1), r(-1, 1)).normalized(), r(0.72, 0.93)])
	var g := []
	for k in RINGS + 1:
		var row := []
		var up := PI * k / RINGS
		for i in SIDES:
			var a := TAU * i / SIDES
			var d := Vector3(sin(up) * cos(a), -cos(up), sin(up) * sin(a))
			if big:  # flat faces where it broke
				var out := 1.06
				for q: Array in dents:
					var along: float = d.dot(q[0])
					if along > 0.1:
						out = minf(out, float(q[1]) * (1.0 - (1.0 - 0.9) * jit * 5.0) / along if along > 0.55 else out)
				d *= out * (1.0 + r(-jit, jit) * 0.12)
			elif k > 0 and k < RINGS:
				d *= 1.0 + r(-jit, jit)
			row.append(c + b * (d * size * 0.5))
		g.append(row)
	for k in RINGS:
		for i in SIDES:
			var n := (i + 1) % SIDES
			var mid: Vector3 = (g[k][i] + g[k + 1][n]) / 2.0
			_quad(s, g[k][i], g[k][n], g[k + 1][n], g[k + 1][i], (mid - c).normalized())


## A bent round thing through points: a rib, a rope, a branch.
func tube(what: String, pts: Array, radii: Array, sides := 7) -> void:
	var s := _tool(what)
	s.set_smooth_group(0)
	var rings := []
	var side := Vector3.ZERO
	for k in pts.size():
		var way: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		# (each ring turns on from the last: chosen anew from "up" it jumped where a rib stands upright, and tore)
		side = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized() if side == Vector3.ZERO else (side - way * side.dot(way)).normalized()
		var up := side.cross(way)
		var ring := []
		for i in sides:
			var a := TAU * i / sides
			ring.append(pts[k] + (side * cos(a) + up * sin(a)) * float(radii[k] if radii.size() > 1 else radii[0]))
		rings.append(ring)
	for e: int in [0, pts.size() - 1]:  # closed at both ends
		var out: Vector3 = (pts[0] - pts[1] if e == 0 else pts[-1] - pts[-2]).normalized()
		for i in sides:
			_tri(s, pts[e], rings[e][i], rings[e][(i + 1) % sides], out)
	for k in pts.size() - 1:
		for i in sides:
			var n := (i + 1) % sides
			_quad(s, rings[k][i], rings[k][n], rings[k + 1][n], rings[k + 1][i], ((rings[k][i] + rings[k + 1][n]) / 2.0 - (pts[k] + pts[k + 1]) / 2.0).normalized())


func post(what: String, a: Vector3, b: Vector3, thick: float) -> void:
	tube(what, [a, a.lerp(b, 0.5) + Vector3(r(-1, 1), 0, r(-1, 1)) * thick * 0.15, b], [thick * 0.55, thick * 0.5, thick * 0.44], 7)


## A course of stones along a line, `gone` = the share of it that has fallen by each end.
func wall(a: Vector3, b: Vector3, high: float, thick: float, gone: float) -> void:
	var long := a.distance_to(b)
	var way := (b - a) / long
	var yaw := atan2(-way.z, way.x)
	var rows := int(high / 0.34)
	for row in rows:
		var x := -r(0.0, 0.5)
		while x < long:
			var w := r(0.45, 0.95)
			var u := clampf((x + w / 2.0) / long, 0.0, 1.0)
			if float(row) / rows < 1.0 - gone * (0.35 + 0.65 * absf(u - 0.4) * 1.6) + r(-0.1, 0.1):
				block("rubble", a + way * (x + w / 2.0) + Vector3(0, 0.34 * (row + 0.5) - 0.15, 0), Vector3(w * 0.98, 0.335, thick * r(0.9, 1.08)), Basis(Vector3.UP, yaw + r(-0.03, 0.03)), 0.09)
			x += w
	for k in int(long * gone * 1.6):  # what fell lies at its foot
		var side := way.cross(Vector3.UP) * r(-1.0, 1.0)
		block("rubble", a + way * r(0, long) + side.normalized() * r(0.6, 1.9) + Vector3(0, r(0.0, 0.12), 0), Vector3(r(0.3, 0.75), r(0.22, 0.36), r(0.3, 0.6)), turn(r(0, TAU), r(-0.5, 0.5)), 0.12)


# ---------------------------------------------------------------- a town's own monument

## Assembled from the seed, never a ready piece: foot, body, crown and what hangs on it are each chosen and sized apart.
func monument() -> void:
	var mat: String = ["stone", "plaster", "rubble", "granite"][rng.randi() % 4]
	var trim: String = ["stone", "granite", "dark"][rng.randi() % 3]
	var roof: String = ["tile", "hay", "dark", "iron", "stone"][rng.randi() % 5]
	var sides: int = [4, 5, 6, 8, 12, 20][rng.randi() % 6]
	var spin := Basis(Vector3.UP, r(0, TAU))
	var wide := r(1.8, 3.2)
	var y := 0.0
	var steps := 1 + rng.randi() % 4
	for k in steps:
		var out := wide + (steps - k) * r(0.28, 0.45)
		var up := r(0.25, 0.55)
		lathe(trim, Vector3.ZERO, [[out, y - (0.8 if k == 0 else 0.0)], [out * 0.98, y + up]], sides, true, spin)
		y += up
	var form := rng.randi() % 3
	var top := wide * r(0.5, 0.85)
	if form == 0:  # a tower of tiers, each its own height and set back its own way
		var at := Vector3.ZERO
		var now := wide * r(0.75, 0.95)
		for k in 2 + rng.randi() % 4:
			var up := r(1.6, 4.2)
			var narrow := now * r(0.72, 1.0)
			lathe(mat, at, [[now, y], [narrow, y + up]], sides, true, spin)
			for j in sides:
				if rng.randf() < 0.4 and sides < 12:
					var a := TAU * (j + 0.5) / sides
					var face := spin * Vector3(cos(a), 0, sin(a))
					box("dark", at + face * (lerpf(now, narrow, 0.5) * cos(PI / sides)) + Vector3(0, y + up * 0.55, 0), Vector3(r(0.25, 0.6), r(0.5, 1.2), 0.2), Basis(Vector3.UP, atan2(face.x, face.z)))
			y += up
			lathe(trim, at, [[narrow * 1.14, y - 0.2], [narrow * r(1.08, 1.22), y + 0.12]], sides, true, spin)
			now = narrow * r(0.75, 0.95)
			top = now
	elif form == 1:  # pillars in a ring, a lintel from each to the next (or not)
		var n := 3 + rng.randi() % 6
		var up := r(3.5, 7.5)
		var thick := r(0.22, 0.5)
		var heads: Array = []
		for k in n:
			var p := spin * Vector3(cos(TAU * k / n) * wide * 0.9, 0, sin(TAU * k / n) * wide * 0.9)
			var tall := up * (r(0.35, 1.0) if rng.randf() < 0.25 else 1.0)
			lathe(mat, p, [[thick * 1.35, y], [thick, y + 0.35], [thick * r(0.75, 1.0), y + tall - 0.25], [thick * 1.4, y + tall]], sides, true, spin)
			heads.append([p + Vector3(0, y + tall, 0), tall >= up])
		for k in n:
			var a: Array = heads[k]
			var b: Array = heads[(k + 1) % n]
			if a[1] and b[1] and rng.randf() < 0.8:
				var d: Vector3 = b[0] - a[0]
				box(trim, (a[0] + b[0]) / 2.0 + Vector3(0, 0.2, 0), Vector3(d.length() + thick, r(0.3, 0.6), thick * 2.2), Basis(Vector3.UP, atan2(-d.z, d.x)))
		if rng.randf() < 0.6:  # something stands in the middle
			lathe(trim, Vector3.ZERO, [[wide * 0.3, y], [wide * 0.12, y + up * r(0.6, 1.3)]], 4, true, spin)
		y += up + 0.4
		top = wide * 0.9
	else:  # a great needle, twisted or leaning
		var up := r(7.0, 13.0)
		var n := 6 + rng.randi() % 8
		var twist := r(-0.22, 0.22)
		var lean := Vector3(r(-0.06, 0.06), 0, r(-0.06, 0.06))
		var now := wide * r(0.4, 0.65)
		for k in n:
			var bulge := 1.0 + r(0.08, 0.3) * float(k % (2 + rng.randi() % 3) == 0)
			lathe(mat, lean * y, [[now * bulge, y], [now * 0.9, y + up / n]], mini(sides, 8), true, spin * Basis(Vector3.UP, twist * k))
			y += up / n
			now *= r(0.86, 0.97)
		top = now
	var crown := rng.randi() % 5
	var base := Vector3(0, y, 0)
	if crown == 0:  # a roof
		lathe(roof, base, [[top * r(1.1, 1.5), 0.0], [top * r(0.5, 0.9), top * r(0.5, 1.2)], [0.03, top * r(1.4, 3.0)]], sides, false, spin)
	elif crown == 1:  # a dome
		var h := top * r(0.6, 1.3)
		var prof := []
		for k in 7:
			prof.append([maxf(top * 1.05 * cos(k * PI / 12.0), 0.03), h * sin(k * PI / 12.0)])
		lathe(roof, base, prof, 20, false)
		post("iron", base + Vector3(0, h, 0), base + Vector3(0, h + r(0.6, 2.2), 0), 0.08)
	elif crown == 2:  # teeth round the edge
		var n := 6 + rng.randi() % 10
		for k in n:
			var a := TAU * k / n
			block(trim, base + spin * Vector3(cos(a), 0, sin(a)) * top + Vector3(0, 0.3, 0), Vector3(r(0.25, 0.5), r(0.4, 0.9), 0.3), Basis(Vector3.UP, -a), 0.08)
	elif crown == 3:  # an open lantern
		var h := r(1.2, 2.6)
		for k in 4:
			var p := spin * Vector3(cos(TAU * k / 4), 0, sin(TAU * k / 4)) * top * 0.7
			post("dark", base + p, base + p + Vector3(0, h, 0), 0.18)
		lathe(roof, base + Vector3(0, h, 0), [[top * 1.1, 0.0], [0.03, top * r(0.8, 1.8)]], sides, true, spin)
		boulder("iron", base + Vector3(0, h * 0.6, 0), Vector3.ONE * top * r(0.3, 0.7), Basis(), 0.03)
	else:  # a mast and what flies from it
		var h := r(2.5, 5.0)
		post("wood", base, base + Vector3(0, h, 0), 0.16)
		for k in 1 + rng.randi() % 3:
			box("canvas", base + Vector3(r(0.5, 0.9), h - 0.4 - k * 0.9, 0), Vector3(r(0.9, 2.0), r(0.4, 0.7), 0.02), Basis())
	var props := 0 if form == 1 else rng.randi() % 7
	for k in props:  # buttresses
		var a := TAU * k / maxi(props, 1) + r(-0.1, 0.1)
		var out := Vector3(cos(a), 0, sin(a))
		block(mat, out * wide * 1.02 + Vector3(0, r(0.6, 1.4), 0), Vector3(r(0.5, 0.9), r(1.8, 3.4), r(0.4, 0.7)), Basis(Vector3.UP, -a), 0.07)
	for k in rng.randi() % 9:  # what has come off it
		var a := r(0, TAU)
		block(mat, Vector3(cos(a), 0, sin(a)) * (wide + r(0.9, 2.0)) + Vector3(0, 0.1, 0), Vector3(r(0.3, 0.8), r(0.2, 0.5), r(0.3, 0.6)), turn(r(0, TAU), r(-0.5, 0.5)), 0.12)


# ---------------------------------------------------------------- the shore

func whale_ribs() -> void:
	var n := 7 + rng.randi() % 4
	for k in n:
		var u := float(k) / (n - 1)
		var z := (u - 0.5) * n * 1.15
		var tall := (2.4 + 2.2 * sin(PI * (0.15 + 0.75 * u))) * r(0.92, 1.06)
		for s: float in [-1.0, 1.0]:
			var keep := 1.0 if rng.randf() < 0.78 else r(0.3, 0.7)  # (some broke off)
			var pts := []
			var rad := []
			for j in 9:
				var t := float(j) / 8.0 * keep
				pts.append(Vector3(s * (0.35 + tall * 0.62 * sin(t * 2.35)), tall * (t * 1.04 - 0.08) , z + (0.35 * t + r(-0.02, 0.02)) * s * 0.4))
				rad.append(lerpf(0.17, 0.07, t))
			tube("bone", pts, rad, 8)
	for k in n + 5:  # the backbone, half in the sand
		boulder("bone", Vector3(r(-0.06, 0.06), 0.1, (float(k) / (n + 4) - 0.5) * n * 1.5), Vector3(0.62, 0.5, 0.46), turn(r(-0.2, 0.2), 0.0), 0.12)
	boulder("bone", Vector3(0, 0.45, -n * 0.92), Vector3(1.7, 1.25, 2.1), Basis(Vector3.RIGHT, -0.12), 0.1)
	for s: float in [-1.0, 1.0]:  # the jaw
		tube("bone", [Vector3(s * 0.7, 0.2, -n * 0.92), Vector3(s * 0.95, 0.25, -n * 1.12), Vector3(s * 0.6, 0.3, -n * 1.34), Vector3(s * 0.12, 0.22, -n * 1.46)], [0.17, 0.15, 0.12, 0.07], 8)


func try_pots() -> void:
	for k in 3:
		var x := (k - 1) * 1.75
		for row in 3:  # the furnace
			for i in 10:
				var a := TAU * (i + 0.5 * (row % 2)) / 10.0
				if row < 2 or rng.randf() > 0.25:
					block("rubble", Vector3(x + cos(a) * 0.78, 0.12 + 0.27 * row, sin(a) * 0.78), Vector3(0.26, 0.26, 0.5), Basis(Vector3.UP, -a), 0.09)
		lathe("char", Vector3(x, 0.02, 0), [[0.62, 0.0], [0.6, 0.12]], 14)
		if k != 1 or rng.randf() < 0.6:
			var tip := Basis(Vector3.RIGHT, r(-0.06, 0.06)) if k != 2 else Basis(Vector3.BACK, r(0.2, 0.45))
			lathe("iron", Vector3(x, 0.42, 0), [[0.0, 0.0], [0.3, 0.05], [0.52, 0.22], [0.62, 0.48], [0.66, 0.62], [0.72, 0.66], [0.66, 0.67], [0.58, 0.62], [0.48, 0.3], [0.2, 0.12], [0.0, 0.1]], 20, false, tip)
	for k in 3:
		barrel(Vector3(-3.1 + 0.8 * k, 0.0, 1.5 + r(-0.3, 0.3)), r(0.9, 1.1))
	tube("iron", [Vector3(2.9, 0.05, 1.0), Vector3(3.1, 0.06, 1.9), Vector3(3.2, 0.1, 2.5)], [0.025], 6)


func rowboat() -> void:
	var b := Basis(Vector3.BACK, r(0.14, 0.3) * (1.0 if rng.randf() < 0.5 else -1.0)) * Basis(Vector3.RIGHT, r(-0.05, 0.05))
	const N := 13
	const L := 4.6
	var s := _tool("wood")
	s.set_smooth_group(0)
	var strakes := []
	for side: float in [-1.0, 1.0]:
		for k in 6:  # six planks a side, each lapping the next
			var line := []
			for i in N:
				var u := float(i) / (N - 1)
				var beam := 0.78 * pow(sin(PI * clampf(u * 0.86 + 0.10, 0.0, 1.0)), 0.7)
				var t := (float(k)) / 5.0
				line.append(Vector3(side * beam * sin(t * 1.45), 0.06 + 0.62 * (1.0 - cos(t * 1.45)) * (1.0 + 0.45 * pow(absf(u - 0.45) * 2.0, 2.2)) + 0.14 * pow(absf(u - 0.45) * 2.0, 2.5), (u - 0.5) * L))
			strakes.append(line)
		for k in 5:
			var lo: Array = strakes[strakes.size() - 6 + k]
			var hi: Array = strakes[strakes.size() - 5 + k]
			for i in N - 1:
				if k == 2 and i > 4 and i < 7 and side > 0.0:
					continue  # the hole
				var out: Vector3 = Vector3(side, -0.5 + 0.2 * k, 0)
				for off: float in [0.0, 0.028]:
					_quad(s, b * (lo[i] - out.normalized() * off), b * (lo[i + 1] - out.normalized() * off), b * (hi[i + 1] - out.normalized() * off), b * (hi[i] - out.normalized() * off), b * (out if off == 0.0 else -out))
		var rail: Array = strakes[-1].map(func(p: Vector3) -> Vector3: return b * p)
		tube("dark", rail, [0.035], 6)
	for u: float in [0.28, 0.5, 0.72]:
		box("wood", b * Vector3(0, 0.42, (u - 0.5) * L), Vector3(1.32, 0.04, 0.24), b)
	for u: float in [0.2, 0.35, 0.5, 0.65, 0.8]:
		tube("dark", [b * Vector3(-0.66, 0.5, (u - 0.5) * L), b * Vector3(-0.42, 0.18, (u - 0.5) * L), b * Vector3(0, 0.09, (u - 0.5) * L), b * Vector3(0.42, 0.18, (u - 0.5) * L), b * Vector3(0.66, 0.5, (u - 0.5) * L)], [0.03], 5)
	for x: float in [-0.12, 0.14]:
		tube("wood", [b * Vector3(x, 0.47, -1.7), b * Vector3(x + 0.05, 0.47, 1.0)], [0.03], 6)
		box("wood", b * Vector3(x + 0.07, 0.47, 1.35), Vector3(0.16, 0.025, 0.7), b)
	tube("burlap", [Vector3(0, 0.55, -L * 0.52), Vector3(0.3, 0.08, -L * 0.7), Vector3(0.1, 0.03, -L * 0.95), Vector3(0.6, 0.03, -L * 1.1)], [0.022], 5)


func wreck() -> void:
	var lean := Basis(Vector3.BACK, r(0.25, 0.45) * (1.0 if rng.randf() < 0.5 else -1.0)) * Basis(Vector3.RIGHT, r(0.03, 0.1))
	const L := 17.0
	var low := Vector3(0, -0.6, 0)
	tube("dark", [lean * Vector3(0, 1.5, -L * 0.56) + low, lean * Vector3(0, 0.1, -L * 0.42) + low, lean * Vector3(0, 0, 0) + low, lean * Vector3(0, 0.05, L * 0.45) + low], [0.2, 0.24, 0.24, 0.22], 8)
	var tops := [[], []]
	for k in 17:
		var u := float(k) / 16.0
		var beam := 2.5 * pow(sin(PI * clampf(u * 0.84 + 0.12, 0.0, 1.0)), 0.75)
		var z := (u - 0.5) * L * 0.92
		for s in 2:
			var side := 1.0 if s == 1 else -1.0
			var keep := clampf(r(0.45, 1.15) - (0.35 if k > 10 and s == 1 else 0.0), 0.2, 1.0)
			var pts := []
			var rad := []
			for j in 7:
				var t := float(j) / 6.0 * keep
				pts.append(lean * Vector3(side * beam * sin(minf(t * 1.9, 1.57)) * (1.0 - 0.08 * t), 3.1 * pow(t, 1.45), z) + low)
				rad.append(lerpf(0.13, 0.08, t))
			tube("dark", pts, rad, 6)
			tops[s].append([beam, keep, z, side])
	for s in 2:  # what planking is left
		for row in 6:
			var from := rng.randi() % 5
			var to := from + 4 + rng.randi() % 8
			var t := 0.12 + 0.13 * row
			var a := Vector3.INF
			for k in range(from, mini(to, 17)):
				var q: Array = tops[s][k]
				if float(q[1]) < t + 0.05:
					a = Vector3.INF
					continue
				var p: Vector3 = lean * Vector3(q[3] * (float(q[0]) * sin(minf(t * 1.9, 1.57)) * (1.0 - 0.08 * t) + 0.12), 3.1 * pow(t, 1.45), q[2]) + low
				if a.is_finite():
					var way := p - a
					var out: Vector3 = lean * Vector3(q[3], 0.15, 0)
					box("wood", (a + p) / 2.0, Vector3(0.06, 0.36, way.length() * 1.02), Basis(out.normalized(), out.cross(way.normalized()).normalized() * -1.0, way.normalized()).orthonormalized())
				a = p
	tube("wood", [lean * Vector3(0.3, 0.6, -1.0) + low, lean * Vector3(1.6, 3.6, -1.6) + low, lean * Vector3(2.6, 6.2, -2.3) + low], [0.22, 0.2, 0.15], 9)  # the stump of a mast
	for k in 5:
		box("wood", Vector3(r(-5, 5), 0.05, r(-8, 8)), Vector3(r(0.2, 0.34), 0.06, r(1.2, 3.0)), turn(r(0, TAU), r(-0.08, 0.08)))
	barrel(Vector3(r(3, 4.5), -0.1, r(-3, 3)))


func cache() -> void:
	for k in 3:
		boulder("granite", Vector3(-1.6 + 1.7 * k, 0.55, -1.5 + r(-0.3, 0.2)), Vector3(r(1.8, 2.4), r(1.5, 2.3), r(1.3, 1.8)), turn(r(0, TAU)))
	for k in 4:
		barrel(Vector3(-1.1 + 0.72 * k, 0.0, 0.0 + r(-0.12, 0.12)))
	var lie := Basis(Vector3.BACK, PI / 2.0)
	lathe("wood", Vector3(0.35, 1.12, 0.0), [[0.27, 0.0], [0.33, 0.3], [0.33, 0.6], [0.27, 0.9]], 14, true, lie)
	crate(Vector3(1.9, 0, 0.35), 0.8)
	crate(Vector3(2.0, 0.8, 0.3), 0.55)
	sack(Vector3(-1.9, 0, 0.5))
	var s := _tool("canvas")  # a tarpaulin half over it
	s.set_smooth_group(0)
	var sag := func(u: float, v: float) -> Vector3: return Vector3(lerpf(-1.9, 1.0, u), 2.02 - 1.45 * v * v - 0.22 * sin(u * 9.0) * v + 0.1 * sin(v * 7.0 + u * 4.0), -0.9 + 1.7 * v)
	for i in 14:
		for j in 8:
			var q := [sag.call(i / 14.0, j / 8.0), sag.call((i + 1) / 14.0, j / 8.0), sag.call((i + 1) / 14.0, (j + 1) / 8.0), sag.call(i / 14.0, (j + 1) / 8.0)]
			_quad(s, q[0], q[1], q[2], q[3], Vector3(0, 0.7, 0.7))
			_quad(s, q[0] - Vector3(0, 0.02, 0.02), q[1] - Vector3(0, 0.02, 0.02), q[2] - Vector3(0, 0.02, 0.02), q[3] - Vector3(0, 0.02, 0.02), Vector3(0, -0.7, -0.7))


func message_stone() -> void:
	boulder("granite", Vector3(0, 0.9, 0), Vector3(2.6, 2.7, 1.5), turn(0.0, r(-0.08, 0.08)), 0.1)
	for row in 7:  # scratched lines
		for k in 9:
			if rng.randf() < 0.8:
				box("pale", Vector3(-0.7 + 0.17 * k, 1.55 - 0.16 * row, 0.72 - absf(0.9 - (1.55 - 0.16 * row)) * 0.16), Vector3(0.022, 0.095, 0.05), Basis(Vector3.BACK, r(-0.25, 0.25)))
	for k in 4:
		boulder("granite", Vector3(r(-2.2, 2.2), 0.1, r(0.9, 1.8)), Vector3.ONE * r(0.3, 0.6), turn(r(0, TAU)))


# ---------------------------------------------------------------- heights

func lookout() -> void:
	var h := r(4.6, 5.8)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			post("dark", Vector3(x * 1.35, -0.4, z * 1.35), Vector3(x * 0.95, h, z * 0.95), 0.24)
		post("dark", Vector3(x * 1.2, 0.9, -1.2), Vector3(x * 1.02, h * 0.7, 1.05), 0.1)
	post("dark", Vector3(-1.25, 0.7, 1.28), Vector3(1.05, h * 0.6, 1.1), 0.1)
	for k in 9:
		if rng.randf() < 0.93:
			box("wood", Vector3(-1.16 + 0.29 * k, h, 0), Vector3(0.27, 0.06, r(2.35, 2.6)), Basis(Vector3.UP, r(-0.02, 0.02)))
	for e: Array in [[Vector3(-1.15, 0, -1.15), Vector3(1.15, 0, -1.15)], [Vector3(-1.15, 0, -1.15), Vector3(-1.15, 0, 1.15)], [Vector3(1.15, 0, -1.15), Vector3(1.15, 0, 1.15)]]:
		for y: float in [0.5, 0.95]:
			post("wood", e[0] + Vector3(0, h + y, 0), e[1] + Vector3(0, h + y, 0), 0.08)
	for x: float in [-1.15, 1.15]:
		for z: float in [-1.15, 1.15]:
			post("wood", Vector3(x, h, z), Vector3(x, h + 1.05, z), 0.09)
	for x: float in [-0.28, 0.28]:  # the ladder
		post("dark", Vector3(x, -0.1, 2.35), Vector3(x, h + 0.75, 1.1), 0.08)
	for k in int(h / 0.32):
		var t := (k + 0.7) * 0.32 / (h + 0.85)
		post("wood", Vector3(-0.3, t * (h + 0.85) - 0.1, 2.35 - 1.25 * t), Vector3(0.3, t * (h + 0.85) - 0.1, 2.35 - 1.25 * t), 0.05)
	for x: float in [-1.0, 1.0]:  # a scrap of roof
		box("canvas", Vector3(x * 0.6, h + 2.35, 0), Vector3(1.35, 0.03, 2.5), Basis(Vector3.BACK, -x * 0.42))
	post("dark", Vector3(0, h, -1.1), Vector3(0, h + 2.62, -1.1), 0.09)
	post("dark", Vector3(0, h, 1.1), Vector3(0, h + 2.62, 1.1), 0.09)


func cairn() -> void:
	var tall := r(1.9, 3.1)
	var n := 0
	var y := 0.0
	while y < tall:
		var wide := lerpf(1.35, 0.22, pow(y / tall, 0.8))
		var size := lerpf(0.62, 0.3, y / tall)
		var many := maxi(int(TAU * wide / size * 0.95), 1)
		for k in many:
			var a := TAU * k / many + n * 0.5
			boulder("granite" if rng.randf() < 0.75 else "rubble", Vector3(cos(a) * wide * 0.8, y + size * 0.25, sin(a) * wide * 0.8), Vector3(size * r(1.0, 1.35), size * r(0.6, 0.85), size * r(0.9, 1.2)), turn(r(0, TAU)), 0.14)
		y += size * 0.56
		n += 1
	boulder("pale", Vector3(0, tall + 0.1, 0), Vector3(0.42, 0.6, 0.4), turn(1.0), 0.1)
	for k in 7:
		boulder("granite", Vector3(r(-2.4, 2.4), 0.05, r(-2.4, 2.4)), Vector3.ONE * r(0.2, 0.42), turn(r(0, TAU)))


func standing_stones() -> void:
	var n := 6 + rng.randi() % 4
	var wide := r(4.6, 6.4)
	for k in n:
		var a := TAU * k / n + r(-0.08, 0.08)
		var h := r(2.0, 3.7)
		var at := Vector3(cos(a) * wide, 0, sin(a) * wide)
		if rng.randf() < 0.16:  # one has fallen
			boulder("granite", at + Vector3(0, 0.3, 0), Vector3(1.1, 0.8, h), turn(a), 0.09)
			continue
		boulder("granite", at + Vector3(0, h * 0.42, 0), Vector3(r(0.5, 0.75), h * 1.25, r(1.0, 1.5)), Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, r(-0.09, 0.09)) * Basis(Vector3.BACK, r(-0.1, 0.1)), 0.09)
	boulder("granite", Vector3(0, 0.25, 0), Vector3(2.3, 0.8, 1.5), turn(r(0, TAU)), 0.08)


func beacon() -> void:
	for row in 5:
		var many := 12 - row
		for i in many:
			var a := TAU * (i + 0.5 * (row % 2)) / many
			block("rubble", Vector3(cos(a), 0, sin(a)) * (1.35 - 0.08 * row) + Vector3(0, 0.14 + 0.31 * row, 0), Vector3(0.42, 0.31, 0.62), Basis(Vector3.UP, -a), 0.1)
	lathe("char", Vector3(0, 1.3, 0), [[1.1, 0.0], [0.6, 0.18], [0.0, 0.28]], 12, false)
	for k in 9:
		var a := TAU * k / 9.0
		post("char" if k % 3 else "dark", Vector3(cos(a) * 0.75, 1.4, sin(a) * 0.75), Vector3(cos(a + 0.6) * 0.1, r(2.2, 2.7), sin(a + 0.6) * 0.1), 0.13)
	for k in 12:
		var lie := Basis(Vector3.BACK, PI / 2.0)
		lathe("dark", Vector3(3.0, 0.12 + 0.2 * int(k / 5), -0.5 + 0.23 * (k % 5) + 0.1 * int(k / 5)), [[0.11, 0.0], [0.11, 1.1]], 7, true, lie)


func gallows() -> void:
	for k in 7:
		box("wood", Vector3(-1.35 + 0.45 * k, 1.75, 0), Vector3(0.43, 0.07, 2.4))
	for x: float in [-1.4, 1.4]:
		for z: float in [-1.0, 1.0]:
			post("dark", Vector3(x, -0.4, z), Vector3(x, 1.75, z), 0.2)
	for k in 6:
		box("wood", Vector3(0, 0.28 * (k + 1) - 0.05, 2.9 - 0.3 * k), Vector3(1.0, 0.05, 0.3))
	for x: float in [-0.5, 0.5]:
		post("dark", Vector3(x, -0.1, 3.1), Vector3(x, 1.75, 1.2), 0.1)
	post("dark", Vector3(-1.2, 1.6, -0.6), Vector3(-1.2, 4.6, -0.6), 0.24)
	post("dark", Vector3(-1.35, 4.45, -0.6), Vector3(1.1, 4.45, -0.6), 0.2)
	post("dark", Vector3(-1.2, 3.6, -0.6), Vector3(-0.3, 4.4, -0.6), 0.12)
	tube("burlap", [Vector3(0.7, 4.4, -0.6), Vector3(0.7, 3.5, -0.6)], [0.022], 6)
	var loop := []
	for k in 13:
		loop.append(Vector3(0.7 + sin(TAU * k / 12.0) * 0.13, 3.32 + cos(TAU * k / 12.0) * 0.2, -0.6))
	tube("burlap", loop, [0.022], 6)


func old_guns() -> void:
	for g in 2:
		var x := -2.0 + 4.0 * g
		var b := Basis(Vector3.UP, r(-0.2, 0.2)) * Basis(Vector3.BACK, r(-0.05, 0.05) if g == 0 else r(0.18, 0.35))
		var lie := b * Basis(Vector3.RIGHT, -PI / 2.0 + 0.07)
		lathe("iron", Vector3(x, 0.78 - 0.2 * g, 0.9), [[0.0, -0.12], [0.07, -0.1], [0.07, 0.0], [0.24, 0.04], [0.25, 0.25], [0.23, 0.3], [0.22, 0.9], [0.24, 0.94], [0.24, 1.0], [0.2, 1.04], [0.165, 2.1], [0.2, 2.2], [0.19, 2.28], [0.11, 2.28], [0.1, 2.0]], 18, false, lie)
		if g == 0:
			for s: float in [-1.0, 1.0]:
				box("dark", Vector3(x, 0, 0) + b * Vector3(s * 0.33, 0.5, 0.4), Vector3(0.11, 0.42, 1.5), b)
				for z: float in [0.0, 1.0]:
					lathe("dark", Vector3(x, 0, 0) + b * Vector3(s * 0.33 - 0.06, 0.2, z), [[0.2, 0.0], [0.2, 0.12]], 14, true, b * Basis(Vector3.BACK, -PI / 2.0))
	for k in 7:  # what is left of the earthwork
		boulder("rubble", Vector3(-3.9 + 1.3 * k, 0.1, -1.8 + r(-0.25, 0.25)), Vector3(r(1.5, 2.0), r(0.9, 1.5), 1.2), turn(r(0, TAU)))
	for k in 6:
		boulder("iron", Vector3(0.0 + 0.23 * (k % 3) - 0.2 + 0.11 * int(k / 3), 0.08 + 0.17 * int(k / 3), 0.9 + 0.12 * int(k / 3)), Vector3.ONE * 0.21, Basis(), 0.0)


func bell() -> void:
	for x: float in [-1.0, 1.0]:
		post("dark", Vector3(x * 1.25, -0.4, 0.75), Vector3(x * 0.95, 3.5, 0), 0.2)
		post("dark", Vector3(x * 1.25, -0.4, -0.75), Vector3(x * 0.95, 3.5, 0), 0.2)
	post("dark", Vector3(-1.35, 3.45, 0), Vector3(1.35, 3.45, 0), 0.22)
	for x: float in [-1.0, 1.0]:
		box("wood", Vector3(0, 3.95, x * 0.42), Vector3(3.0, 0.05, 1.05), Basis(Vector3.RIGHT, x * 0.6))
	lathe("brass", Vector3(0, 2.2, 0), [[0.52, 0.0], [0.5, 0.05], [0.4, 0.2], [0.33, 0.45], [0.29, 0.7], [0.2, 0.86], [0.0, 0.92]], 24, false)
	lathe("brass", Vector3(0, 2.2, 0), [[0.46, 0.01], [0.36, 0.2], [0.29, 0.45], [0.24, 0.7]], 24, false)
	boulder("iron", Vector3(0, 2.2, 0), Vector3.ONE * 0.2, Basis(), 0.02)
	tube("burlap", [Vector3(0, 2.15, 0), Vector3(0.04, 1.6, 0.05), Vector3(0.0, 1.1, 0.02)], [0.018], 5)
	post("iron", Vector3(0, 3.1, 0), Vector3(0, 3.45, 0), 0.06)


func windmill() -> void:
	var h := r(6.4, 7.6)
	var prof := []
	for k in 9:
		prof.append([lerpf(2.7, 1.85, float(k) / 8.0), -0.6 + (h + 0.6) * k / 8.0])
	lathe("plaster", Vector3.ZERO, prof, 22, true)
	lathe("rubble", Vector3.ZERO, [[2.95, -0.6], [2.9, 0.55], [2.72, 0.7]], 22, false)
	lathe("hay", Vector3(0, h, 0), [[2.15, -0.15], [2.2, 0.0], [1.7, 0.75], [0.8, 1.6], [0.0, 1.95]], 20, false)
	box("dark", Vector3(0, 1.05, 2.62), Vector3(1.15, 2.2, 0.25), Basis(Vector3.RIGHT, -0.12))
	for y: float in [3.4, 5.2]:
		box("dark", Vector3(sin(y) * 2.35, y, cos(y) * 2.35) * Vector3(1.0 - y * 0.018, 1, 1.0 - y * 0.018), Vector3(0.55, 0.75, 0.3), Basis(Vector3.UP, y))
	var hub := Vector3(0, h + 0.35, 2.5)
	lathe("dark", hub - Vector3(0, 0, 1.4), [[0.17, 0.0], [0.17, 1.6]], 12, true, Basis(Vector3.RIGHT, PI / 2.0))
	var start := r(0.1, 1.4)
	for k in 4:
		var b := Basis(Vector3.BACK, start + k * PI / 2.0)
		tube("dark", [hub, hub + b * Vector3(0, 5.4, 0)], [0.09, 0.055], 6)
		var torn := rng.randf() < 0.3
		for j in 9:
			var y := 1.0 + 0.52 * j
			box("wood", hub + b * Vector3(0.5, y, 0.05), Vector3(1.05, 0.035, 0.035), b)
		for x: float in [0.05, 0.55, 1.02]:
			box("wood", hub + b * Vector3(x, 3.1, 0.05), Vector3(0.035, 4.25, 0.035), b)
		if not torn:
			box("canvas", hub + b * Vector3(0.53, 2.6 if k % 2 else 3.05, 0.085), Vector3(0.94, 3.2 if k % 2 else 4.1, 0.012), b)


# ---------------------------------------------------------------- level ground

func graves() -> void:
	var n := 5 + rng.randi() % 7
	for k in n:
		var at := Vector3((k % 4 - 1.5) * 1.75 + r(-0.15, 0.15), 0, (int(k / 4) - 1) * 2.5 + r(-0.15, 0.15))
		var b := Basis(Vector3.UP, r(-0.1, 0.1)) * Basis(Vector3.RIGHT, r(-0.16, 0.1)) * Basis(Vector3.BACK, r(-0.1, 0.1))
		match rng.randi() % 3:
			0:  # a round-headed slab
				block("stone", at + Vector3(0, 0.35, 0), Vector3(0.62, 1.0, 0.14), b, 0.05)
				lathe("stone", at + b * Vector3(0, 0.83, -0.07), [[0.31, 0.0], [0.31, 0.14]], 18, true, b * Basis(Vector3.RIGHT, PI / 2.0))
			1:  # two boards
				box("dark", at + b * Vector3(0, 0.45, 0), Vector3(0.12, 1.3, 0.06), b)
				box("dark", at + b * Vector3(0, 0.75, 0.03), Vector3(0.62, 0.12, 0.05), b * Basis(Vector3.BACK, r(-0.12, 0.12)))
			2:
				boulder("granite", at + Vector3(0, 0.25, 0), Vector3(0.7, 0.95, 0.35), b, 0.09)
		boulder("turf", at + Vector3(0, -0.05, 1.05), Vector3(0.85, 0.42, 1.95), Basis(Vector3.UP, r(-0.06, 0.06)), 0.05)
	for x: float in [-4.0, 4.0]:
		for k in 6:
			if rng.randf() < 0.75:
				post("dark", Vector3(x, -0.3, -4.0 + 1.5 * k), Vector3(x + r(-0.12, 0.12), r(0.7, 0.95), -4.0 + 1.5 * k), 0.1)
	for k in 5:  # flowers on one of them
		boulder("cloth_c9b04a" if k % 2 else "cloth_a8485a", Vector3(-0.9 + r(-0.16, 0.16), 0.24, 0.35 + r(-0.12, 0.12)), Vector3.ONE * 0.075, Basis(), 0.1)


## One of them by itself, fresh: who lies there is kept in the save (src/view/bodies.gd).
func grave() -> void:
	boulder("dirt", Vector3(0, 0.02, 0.35), Vector3(0.85, 0.5, 1.95), Basis(Vector3.UP, r(-0.05, 0.05)), 0.08)
	var b := Basis(Vector3.UP, r(-0.1, 0.1)) * Basis(Vector3.BACK, r(-0.07, 0.07))
	var at := Vector3(0, 0, -0.75)
	if rng.randi() % 3 == 0:
		block("stone", at + Vector3(0, 0.3, 0), Vector3(0.58, 0.95, 0.13), b, 0.05)
		lathe("stone", at + b * Vector3(0, 0.76, -0.065), [[0.29, 0.0], [0.29, 0.13]], 14, true, b * Basis(Vector3.RIGHT, PI / 2.0))
	else:
		box("dark", at + b * Vector3(0, 0.42, 0), Vector3(0.11, 1.25, 0.06), b)
		box("dark", at + b * Vector3(0, 0.72, 0.03), Vector3(0.6, 0.11, 0.05), b * Basis(Vector3.BACK, r(-0.1, 0.1)))
	for k in 7:
		boulder("granite", Vector3(r(-0.5, 0.5), 0.05, r(-0.7, 1.3)), Vector3.ONE * r(0.1, 0.2), Basis(), 0.2)


func arch() -> void:
	var wide := r(1.9, 2.5)
	var high := r(3.2, 4.0)
	for s: float in [-1.0, 1.0]:
		for k in int(high / 0.5):
			block("pale", Vector3(s * (wide + 0.45), 0.25 + 0.5 * k - 0.2, 0), Vector3(1.0 + (0.18 if k == 0 else 0.0), 0.5, 1.15 + (0.18 if k == 0 else 0.0)), Basis(Vector3.UP, r(-0.03, 0.03)), 0.04)
		block("pale", Vector3(s * (wide + 0.42), high - 0.1, 0), Vector3(1.25, 0.24, 1.35), Basis(), 0.03)
	var n := 11
	for k in n:
		var a := PI * (k + 0.5) / n
		if k == 8 and rng.randf() < 0.5:
			continue  # one is missing, and still it stands
		block("pale", Vector3(-cos(a) * (wide + 0.42), high + sin(a) * (wide + 0.42), 0), Vector3(0.85, (wide + 0.42) * PI / n * 1.02, 1.05), Basis(Vector3.BACK, PI - a), 0.035)
	for k in 6 + rng.randi() % 5:
		block("pale", Vector3(r(-4.5, 4.5), 0.1, r(1.0, 3.4) * (1.0 if rng.randf() < 0.5 else -1.0)), Vector3(r(0.5, 1.0), r(0.35, 0.5), r(0.5, 0.9)), turn(r(0, TAU), r(-0.5, 0.5)), 0.07)


func columns() -> void:
	var tall := r(4.2, 5.4)
	for x in 5:
		for z in 2:
			var at := Vector3((x - 2) * 2.9, 0, (z - 0.5) * 5.6)
			block("pale", at + Vector3(0, 0.05, 0), Vector3(1.35, 0.5, 1.35), Basis(), 0.03)
			var left := tall if rng.randf() < 0.42 else r(0.7, tall * 0.7)
			var y := 0.3
			while y < left:  # drum on drum
				var h := minf(0.95, left - y)
				var slip := Vector3(r(-0.03, 0.03), 0, r(-0.03, 0.03))
				lathe("pale", at + slip + Vector3(0, y, 0), [[0.47 - y * 0.016, 0.0], [0.485 - y * 0.016, 0.04], [0.475 - y * 0.016, h - 0.03], [0.46 - y * 0.016, h]], 18, true, turn(r(0, TAU), r(-0.012, 0.012)))
				y += h
			if left == tall:
				lathe("pale", at + Vector3(0, tall, 0), [[0.40, 0.0], [0.46, 0.1], [0.62, 0.3], [0.66, 0.36]], 18, true)
				block("pale", at + Vector3(0, tall + 0.46, 0), Vector3(1.3, 0.22, 1.3), Basis(), 0.02)
			elif rng.randf() < 0.7:  # the rest of it lies there
				lathe("pale", at + Vector3(r(0.9, 1.4), 0.4, r(0.6, 1.5)), [[0.45, 0.0], [0.45, r(1.0, 2.0)]], 18, true, Basis(Vector3.UP, r(0, TAU)) * Basis(Vector3.RIGHT, PI / 2.0))
	for x in 3:
		for z in 2:
			if rng.randf() < 0.7:
				block("stone", Vector3((x - 1) * 3.0 + r(-0.3, 0.3), 0.02, (z - 0.5) * 2.4), Vector3(2.7, 0.2, 2.2), turn(r(-0.03, 0.03), r(-0.03, 0.03)), 0.02)


func statue() -> void:
	block("stone", Vector3(0, 0.1, 0), Vector3(2.2, 0.6, 2.2), Basis(), 0.03)
	block("stone", Vector3(0, 0.95, 0), Vector3(1.45, 1.2, 1.45), Basis(), 0.02)
	lathe("stone", Vector3(0, 1.5, 0), [[1.0, 0.0], [1.06, 0.07], [0.95, 0.16]], 4, true, Basis(Vector3.UP, PI / 4.0))
	var up := Vector3(0, 1.66, 0)
	# a robed figure, worn by weather: robe, shoulders, head, one arm to the sea, the other gone
	lathe("pale", up, [[0.52, 0.0], [0.5, 0.1], [0.42, 0.5], [0.36, 0.95], [0.33, 1.15], [0.36, 1.35], [0.43, 1.62], [0.40, 1.78], [0.22, 1.9], [0.13, 1.96], [0.12, 2.06]], 20, false, Basis().scaled(Vector3(1.0, 1.0, 0.74)))
	for k in 9:  # folds of the robe
		var a := TAU * k / 9.0
		tube("pale", [up + Vector3(cos(a) * 0.35, 1.1, sin(a) * 0.26), up + Vector3(cos(a + 0.1) * 0.43, 0.5, sin(a + 0.1) * 0.32), up + Vector3(cos(a + 0.16) * 0.53, 0.02, sin(a + 0.16) * 0.40)], [0.03, 0.05, 0.065], 6)
	boulder("pale", up + Vector3(0, 2.27, 0.02), Vector3(0.33, 0.46, 0.38), Basis(), 0.05)
	lathe("pale", up + Vector3(0, 2.36, 0), [[0.215, 0.0], [0.21, 0.1], [0.12, 0.2], [0.0, 0.22]], 14, false)
	if rng.randf() < 0.8:
		tube("pale", [up + Vector3(0.38, 1.7, 0), up + Vector3(0.55, 1.6, 0.25), up + Vector3(0.62, 1.78, 0.72), up + Vector3(0.63, 1.85, 0.9)], [0.13, 0.115, 0.08, 0.05], 9)
	tube("pale", [up + Vector3(-0.38, 1.7, 0), up + Vector3(-0.5, 1.45, 0.05)], [0.13, 0.12], 9)
	for k in 4:
		block("stone", Vector3(r(-2.4, 2.4), 0.05, r(1.3, 2.4)), Vector3(r(0.3, 0.6), 0.3, r(0.3, 0.5)), turn(r(0, TAU), r(-0.4, 0.4)), 0.1)


func wall_ruin() -> void:
	var a := r(6.0, 8.5)
	var b := r(4.8, 6.5)
	var h := r(2.8, 4.2)
	wall(Vector3(-a / 2.0, 0, -b / 2.0), Vector3(a / 2.0, 0, -b / 2.0), h, 0.62, 0.45)
	wall(Vector3(-a / 2.0, 0, -b / 2.0), Vector3(-a / 2.0, 0, b / 2.0), h, 0.62, 0.6)
	wall(Vector3(a / 2.0, 0, -b / 2.0), Vector3(a / 2.0, 0, b / 2.0), h * 0.7, 0.62, 0.85)
	wall(Vector3(-a / 2.0, 0, b / 2.0), Vector3(-a * 0.12, 0, b / 2.0), h * 0.6, 0.62, 0.7)
	for k in 3:
		post("dark", Vector3(r(-a * 0.4, a * 0.4), r(0.0, 0.3), r(-b * 0.3, b * 0.3)), Vector3(r(-a * 0.4, a * 0.4), r(0.4, 1.8), r(-b * 0.4, b * 0.3)), 0.22)


func chapel() -> void:
	var a := 5.2
	var b := 8.4
	wall(Vector3(-a / 2.0, 0, -b / 2.0), Vector3(-a / 2.0, 0, b / 2.0), 3.3, 0.6, 0.3)
	wall(Vector3(a / 2.0, 0, -b / 2.0), Vector3(a / 2.0, 0, b / 2.0), 3.3, 0.6, 0.55)
	wall(Vector3(-a / 2.0, 0, b / 2.0), Vector3(-0.85, 0, b / 2.0), 3.2, 0.6, 0.2)
	wall(Vector3(0.85, 0, b / 2.0), Vector3(a / 2.0, 0, b / 2.0), 3.2, 0.6, 0.35)
	for row in 17:  # the gable at the far end, with a pointed window you see the sky through
		var y := 0.34 * row
		var half := a / 2.0 if y < 3.2 else (a / 2.0) * (1.0 - (y - 3.2) / 2.9)
		var gap := 0.0 if y < 1.4 or y > 3.8 else (0.62 if y < 2.9 else 0.62 * (1.0 - (y - 2.9) / 0.95))
		var x := -half
		while x < half - 0.2:
			var w := minf(r(0.45, 0.85), half - x)
			if absf(x + w / 2.0) > gap + w * 0.35 and (row < 13 or rng.randf() < 0.75):
				block("rubble", Vector3(x + w / 2.0, y + 0.02, -b / 2.0), Vector3(w * 0.98, 0.335, 0.62), Basis(), 0.08)
			x += w
	for k in 7:
		var t := PI * (k + 0.5) / 7.0
		block("pale", Vector3(-cos(t) * 1.02, 2.15 + sin(t) * 1.02, b / 2.0), Vector3(0.34, 0.46, 0.72), Basis(Vector3.BACK, PI - t), 0.04)
	for s: float in [-1.0, 1.0]:
		for k in 5:
			block("pale", Vector3(s * 1.02, 0.2 + 0.42 * k, b / 2.0), Vector3(0.36, 0.42, 0.72), Basis(), 0.04)
	block("stone", Vector3(0, 0.45, -b / 2.0 + 1.3), Vector3(1.9, 1.0, 0.85), Basis(), 0.03)  # the altar, candles on it
	for k in 5:
		lathe("bone", Vector3(-0.6 + 0.3 * k, 0.95, -b / 2.0 + 1.3 + r(-0.15, 0.15)), [[0.035, 0.0], [0.03, r(0.08, 0.24)]], 8, true)
	for k in 3:
		post("dark", Vector3(-2.2, r(2.4, 3.2), -2.5 + 2.2 * k), Vector3(r(-0.5, 1.6), r(0.2, 2.2), -2.2 + 2.2 * k + r(-0.6, 0.6)), 0.2)


func palisade() -> void:
	for side in 4:
		var way: Vector3 = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD][side]
		var from: Vector3 = [Vector3(-4.5, 0, -4.0), Vector3(4.5, 0, -4.0), Vector3(4.5, 0, 4.0), Vector3(-4.5, 0, 4.0)][side]
		var n := 26 if side % 2 == 0 else 23
		for k in n:
			if (side == 2 and k > 10 and k < 16) or rng.randf() < 0.1:
				continue
			var at := from + way * (k + 0.5) * 0.35
			var h := r(2.0, 2.7) if rng.randf() < 0.88 else r(0.5, 1.4)
			tube("dark", [at + Vector3(0, -0.4, 0), at + Vector3(r(-0.05, 0.05), h - 0.35, r(-0.05, 0.05)), at + Vector3(r(-0.07, 0.07), h, r(-0.07, 0.07))], [0.17, 0.15, 0.015], 7)
		for y: float in [0.8, 1.7]:
			if side != 2:
				post("wood", from + Vector3(0, y, 0) + way.cross(Vector3.UP) * 0.2, from + way * n * 0.35 + Vector3(0, y, 0) + way.cross(Vector3.UP) * 0.2, 0.1)
	boulder("char", Vector3(0.4, 0.0, 0.2), Vector3(1.3, 0.3, 1.2), Basis(), 0.1)
	for k in 4:
		post("dark", Vector3(-2.6 + 0.3 * k, 0.12, r(-1.5, -1.2)), Vector3(-2.5 + 0.3 * k, 0.15, r(0.3, 0.8)), 0.2)


func shrine() -> void:
	for k in 3:
		block("rubble", Vector3(0, 0.1 + 0.32 * k, 0), Vector3(1.5 - 0.16 * k, 0.34, 1.2 - 0.14 * k), Basis(Vector3.UP, r(-0.03, 0.03)), 0.05)
	for x: float in [-0.52, 0.52]:
		for z: float in [-0.38, 0.38]:
			post("dark", Vector3(x, 0.9, z), Vector3(x, 2.15, z), 0.09)
	box("plaster", Vector3(0, 1.52, -0.4), Vector3(1.0, 1.25, 0.05))
	for x: float in [-1.0, 1.0]:
		for k in 6:
			box("wood" if k % 2 else "dark", Vector3(x * 0.42, 2.38, -0.6 + 0.24 * k), Vector3(1.08, 0.05, 0.23), Basis(Vector3.BACK, -x * 0.7))
	lathe("cloth_466a8c", Vector3(0, 0.98, -0.1), [[0.17, 0.0], [0.15, 0.2], [0.10, 0.45], [0.115, 0.56], [0.05, 0.62]], 14, false)  # the saint
	boulder("bone", Vector3(0, 1.68, -0.1), Vector3(0.12, 0.16, 0.13), Basis(), 0.03)
	for k in 6:
		lathe("bone", Vector3(-0.42 + 0.17 * k, 0.98, 0.22 + r(-0.07, 0.07)), [[0.025, 0.0], [0.022, r(0.06, 0.18)]], 7, true)
	for k in 7:  # ribbons people tie
		var a := Vector3(-0.58 + 0.19 * k, 2.02, 0.42)
		tube(["cloth_a8485a", "cloth_c9b04a", "cloth_466a8c", "canvas"][k % 4], [a, a + Vector3(r(-0.05, 0.05), -0.25, 0.05), a + Vector3(r(-0.1, 0.1), r(-0.6, -0.4), 0.08)], [0.014], 4)
	bench(Vector3(0, 0, 1.9))


func pit_head() -> void:
	for k in 12:
		var a := TAU * k / 12.0
		block("rubble", Vector3(cos(a) * 1.35, 0.2, sin(a) * 1.35), Vector3(0.5, 0.7, 0.78), Basis(Vector3.UP, -a), 0.09)
	lathe("char", Vector3(0, 0.12, 0), [[1.15, 0.0], [0.0, 0.01]], 16, false)
	for s: float in [-1.0, 1.0]:
		post("dark", Vector3(s * 1.9, -0.3, -1.1), Vector3(s * 1.5, 2.9, 0), 0.2)
		post("dark", Vector3(s * 1.9, -0.3, 1.1), Vector3(s * 1.5, 2.9, 0), 0.2)
	lathe("wood", Vector3(-1.45, 2.3, 0), [[0.16, 0.0], [0.17, 1.0], [0.24, 1.35], [0.24, 1.6], [0.17, 1.95], [0.16, 2.9]], 14, true, Basis(Vector3.BACK, -PI / 2.0))
	post("dark", Vector3(-1.7, 2.9, 0), Vector3(1.7, 2.9, 0), 0.18)
	tube("burlap", [Vector3(0.05, 2.1, 0.22), Vector3(0.05, 0.9, 0.2)], [0.028], 6)
	bucket(Vector3(0.05, 0.55, 0.2))
	for k in 9:
		boulder("rubble", Vector3(3.6 + r(-1.1, 1.1), 0.15, r(-1.6, 1.6)), Vector3(r(0.7, 1.7), r(0.5, 1.2), r(0.7, 1.5)), turn(r(0, TAU)))
	for x: float in [-0.22, 0.22]:
		post("dark", Vector3(x - 0.6, -0.3, 0.9), Vector3(x - 0.6, 1.4, 1.25), 0.07)


func hut() -> void:
	var a := r(3.4, 4.2)
	var b := r(3.0, 3.6)
	var h := 2.1
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			post("dark", Vector3(s * a / 2.0, -0.3, z * b / 2.0), Vector3(s * a / 2.0, h, z * b / 2.0), 0.2)
	for row in 9:  # boards, some gone
		var y := 0.12 + 0.23 * row
		for s: float in [-1.0, 1.0]:
			if rng.randf() < 0.86:
				box("wood", Vector3(s * a / 2.0, y, 0), Vector3(0.05, 0.22, b * 0.98), Basis(Vector3.RIGHT, r(-0.012, 0.012)))
		if rng.randf() < 0.9:
			box("wood", Vector3(0, y, -b / 2.0), Vector3(a * 0.98, 0.22, 0.05), Basis(Vector3.BACK, r(-0.012, 0.012)))
		for s: float in [-1.0, 1.0]:
			box("wood", Vector3(s * (a / 4.0 + 0.25), y, b / 2.0), Vector3(a / 2.0 - 0.5, 0.22, 0.05))
	var rise := 1.2
	for s: float in [-1.0, 1.0]:
		var slope := atan2(rise, b / 2.0 + 0.3)
		for k in 9:
			if rng.randf() < 0.8:
				box("wood" if k % 2 else "dark", Vector3(-a / 2.0 - 0.2 + (k + 0.5) * (a + 0.4) / 9.0, h + rise / 2.0, s * (b / 4.0 + 0.1)), Vector3((a + 0.4) / 9.0 * 0.97, 0.05, (b / 2.0 + 0.3) / cos(slope)), Basis(Vector3.RIGHT, s * slope))
	post("dark", Vector3(-a / 2.0 - 0.2, h + rise, 0), Vector3(a / 2.0 + 0.2, h + rise, 0), 0.14)
	box("wood", Vector3(-0.8, 0.75, -0.6), Vector3(1.1, 0.06, 0.7))
	for x: float in [-1.25, -0.35]:
		box("dark", Vector3(x, 0.36, -0.6), Vector3(0.07, 0.75, 0.6))
	box("wood", Vector3(a / 2.0 - 0.6, 0.38, -0.4), Vector3(0.85, 0.12, 1.9))
	box("burlap", Vector3(a / 2.0 - 0.6, 0.5, -0.3), Vector3(0.8, 0.13, 1.6))
	crate(Vector3(-a / 2.0 - 0.6, 0, 0.6), 0.6)


func scarecrow() -> void:
	post("dark", Vector3(0, -0.4, 0), Vector3(0.05, 2.0, 0), 0.11)
	post("dark", Vector3(-0.85, 1.5, 0), Vector3(0.85, 1.56, 0), 0.08)
	var coat: String = ["cloth_5a3036", "cloth_3c4c5e", "cloth_5d5a3a"][rng.randi() % 3]
	lathe(coat, Vector3(0.03, 0.55, 0), [[0.34, 0.0], [0.27, 0.35], [0.22, 0.6], [0.27, 0.9], [0.2, 1.05], [0.07, 1.1]], 14, false, Basis().scaled(Vector3(1, 1, 0.6)))
	for s: float in [-1.0, 1.0]:
		tube(coat, [Vector3(s * 0.2, 1.55, 0), Vector3(s * 0.55, 1.5, 0), Vector3(s * 0.78, 1.42, 0.02)], [0.12, 0.1, 0.12], 8)
		tube("hay", [Vector3(s * 0.78, 1.42, 0.02), Vector3(s * 0.95, 1.3, 0.05)], [0.09, 0.02], 6)
	boulder("burlap", Vector3(0.05, 1.85, 0), Vector3(0.32, 0.4, 0.33), Basis(), 0.04)
	lathe("dark", Vector3(0.05, 1.97, 0), [[0.36, 0.0], [0.34, 0.03], [0.17, 0.05], [0.15, 0.24], [0.0, 0.27]], 14, false, turn(1.0, 0.12))
	for row in 5:  # its field
		boulder("turf", Vector3(0, -0.12, -3.0 + 1.5 * row), Vector3(9.5, 0.42, 0.75), Basis(), 0.03)
		for k in 14:
			var at := Vector3(-4.3 + 0.66 * k + r(-0.1, 0.1), 0.05, -3.0 + 1.5 * row + r(-0.1, 0.1))
			if at.length() > 0.8:
				for j in 3:
					tube("turf", [at, at + Vector3(r(-0.12, 0.12), r(0.25, 0.5), r(-0.12, 0.12))], [0.035, 0.008], 4)


func beehives() -> void:
	for k in 5 + rng.randi() % 4:
		var at := Vector3((k % 4 - 1.5) * 1.35 + r(-0.12, 0.12), 0, int(k / 4) * 1.6 - 0.5)
		for x: float in [-0.26, 0.26]:
			post("dark", at + Vector3(x, -0.2, 0), at + Vector3(x, 0.42, 0), 0.09)
		box("wood", at + Vector3(0, 0.45, 0), Vector3(0.85, 0.05, 0.7))
		var prof := []
		for j in 15:  # coils of straw
			var t := float(j) / 14.0
			prof.append([0.31 * sqrt(maxf(1.0 - pow(t, 2.4), 0.0)) + (0.016 if j % 2 else 0.0), 0.56 * t])
		lathe("hay", at + Vector3(0, 0.48, 0), prof, 16, false)
		box("char", at + Vector3(0, 0.53, 0.31), Vector3(0.1, 0.045, 0.03))
	for k in 8:
		post("dark", Vector3(-3.6 + k * 1.0, -0.3, -1.7), Vector3(-3.6 + k * 1.0, 0.85, -1.7), 0.08)
	for y: float in [0.4, 0.72]:
		post("wood", Vector3(-3.8, y, -1.7), Vector3(3.6, y + 0.04, -1.7), 0.07)


func haystacks() -> void:
	for k in 3 + rng.randi() % 3:
		var at := Vector3((k - 1.5) * 4.2 + r(-0.6, 0.6), 0, r(-2.2, 2.2))
		var h := r(2.3, 3.5)
		var w := h * r(0.42, 0.5)
		lathe("hay", at, [[w * 0.88, -0.1], [w, h * 0.25], [w * 1.03, h * 0.42], [w * 0.8, h * 0.68], [w * 0.4, h * 0.9], [0.05, h]], 16, false, turn(r(0, TAU), r(-0.05, 0.05)))
		post("dark", at + Vector3(0, h - 0.2, 0), at + Vector3(r(-0.05, 0.05), h + 0.55, 0), 0.09)
		for j in 7:
			var a := r(0, TAU)
			tube("hay", [at + Vector3(cos(a) * w, 0.05, sin(a) * w), at + Vector3(cos(a) * w * 1.35, 0.04, sin(a) * w * 1.3)], [0.13, 0.05], 5)
	for x: float in [-0.12, 0.12]:
		tube("dark", [Vector3(2.6 + x, 0.9, 2.6), Vector3(2.6 + x * 0.2, 0.75, 2.4), Vector3(2.4, -0.05, 1.9)], [0.012, 0.018, 0.018], 5)


## Hay forked off a cart: deep enough to lie in (hideouts.gd).
func hay_heap() -> void:
	var w := r(1.12, 1.28)
	var h := r(1.3, 1.55)
	lathe("straw", Vector3.ZERO, [[w * 1.12, -0.12], [w * 1.05, h * 0.16], [w * 0.93, h * 0.42], [w * 0.7, h * 0.7], [w * 0.36, h * 0.92], [0.04, h]], 18, false, turn(r(0, TAU), r(-0.06, 0.06)))
	for j in 5:  # shoulders where it slid
		var a := r(0, TAU)
		boulder("straw", Vector3(cos(a) * w * 0.72, r(0.12, 0.35), sin(a) * w * 0.72), Vector3(r(0.7, 1.1), r(0.5, 0.8), r(0.7, 1.1)), turn(a), 0.1)
	for j in 46:  # wisps
		var a := r(0, TAU)
		var up := r(0.0, 0.85)
		var out := w * lerpf(1.08, 0.3, up * up)
		var at := Vector3(cos(a) * out, up * h, sin(a) * out)
		tube("straw", [at, at + Vector3(cos(a + r(-0.9, 0.9)) * r(0.12, 0.3), r(-0.12, 0.12), sin(a + r(-0.9, 0.9)) * r(0.12, 0.3))], [0.012, 0.004], 4)
	tube("wood", [Vector3(w * 0.5, 0.75, 0.2), Vector3(w * 1.25, 1.75, 0.55)], [0.018, 0.02], 6)  # the fork left in it


## A post's alarm bell on its bracket, with a rope (hideouts.gd, tricks.gd ring()).
func alarm_bell() -> void:
	post("dark", Vector3(0, -0.5, 0), Vector3(0.02, 2.75, 0), 0.17)
	post("dark", Vector3(-0.08, 2.6, 0), Vector3(0.72, 2.62, 0), 0.11)
	post("dark", Vector3(0.03, 2.05, 0), Vector3(0.45, 2.55, 0), 0.08)
	lathe("brass", Vector3(0.55, 2.14, 0), [[0.2, 0.0], [0.19, 0.03], [0.15, 0.1], [0.125, 0.2], [0.105, 0.3], [0.06, 0.36], [0.0, 0.38]], 20, false)
	lathe("brass", Vector3(0.55, 2.14, 0), [[0.175, 0.005], [0.13, 0.1], [0.1, 0.25]], 20, false)
	boulder("iron", Vector3(0.55, 2.13, 0), Vector3.ONE * 0.075, Basis(), 0.02)
	post("iron", Vector3(0.55, 2.5, 0), Vector3(0.55, 2.62, 0), 0.03)
	tube("burlap", [Vector3(0.55, 2.1, 0), Vector3(0.57, 1.7, 0.03), Vector3(0.54, 1.3, 0.0)], [0.012], 5)
	for k in 5:  # stones wedged round its foot
		var a := TAU * k / 5.0 + r(-0.3, 0.3)
		boulder("rubble", Vector3(cos(a) * 0.2, 0.02, sin(a) * 0.2), Vector3(r(0.16, 0.26), r(0.12, 0.2), r(0.16, 0.26)), turn(a), 0.12)


func charcoal() -> void:
	lathe("turf", Vector3.ZERO, [[2.5, -0.15], [2.35, 0.5], [1.85, 1.25], [1.1, 1.85], [0.35, 2.1], [0.28, 2.0]], 20, false, turn(r(0, TAU), 0.02))
	lathe("char", Vector3(0, 2.02, 0), [[0.3, 0.0], [0.0, 0.01]], 10, false)
	for k in 9:
		var a := TAU * k / 9.0 + 0.2
		boulder("char", Vector3(cos(a) * 2.75, 0.02, sin(a) * 2.75), Vector3(r(0.9, 1.6), 0.24, r(0.8, 1.3)), turn(a), 0.1)
		if k % 3 == 0:
			box("char", Vector3(cos(a) * 2.42, 0.25, sin(a) * 2.42), Vector3(0.28, 0.28, 0.3), Basis(Vector3.UP, -a))
	_logs(Vector3(4.6, 0, 0), 4, 7)
	lathe("wood", Vector3(-3.4, 0.0, 1.2), [[0.05, -0.1], [0.05, 0.5]], 7, true)  # the one-legged stool
	lathe("wood", Vector3(-3.4, 0.5, 1.2), [[0.2, 0.0], [0.2, 0.05]], 14, true)
	tube("dark", [Vector3(-2.9, 0.0, 2.0), Vector3(-2.2, 1.1, 1.5)], [0.025], 5)


func _logs(at: Vector3, rows: int, long: int) -> void:
	for row in rows:
		for k in long - row % 2:
			var rad := r(0.12, 0.17)
			lathe("dark", at + Vector3(-0.6 + r(-0.05, 0.05), 0.13 + 0.27 * row, (k - long / 2.0) * 0.31 + 0.15 * (row % 2)), [[rad, 0.0], [rad * 0.96, 1.25]], 8, false, Basis(Vector3.BACK, -PI / 2.0))
			for e: float in [0.0, 1.25]:
				lathe("wood", at + Vector3(-0.6 + e + r(-0.03, 0.03), 0.13 + 0.27 * row, (k - long / 2.0) * 0.31 + 0.15 * (row % 2)), [[rad * 0.97, -0.004 if e == 0.0 else 0.0], [0.0, -0.005 if e == 0.0 else 0.005]], 8, false, Basis(Vector3.BACK, -PI / 2.0))


func woodpiles() -> void:
	for k in 3:
		_logs(Vector3(-3.0 + 3.0 * k, 0, r(-0.5, 0.5)), 3 + rng.randi() % 4, 9 + rng.randi() % 5)
		for z: float in [-1.0, 1.0]:
			post("dark", Vector3(-3.0 + 3.0 * k, -0.3, z * 2.35), Vector3(-3.0 + 3.0 * k, 2.0, z * 2.4), 0.1)
	lathe("dark", Vector3(0.2, -0.05, 3.9), [[0.36, 0.0], [0.33, 0.55]], 12, true)  # the block, an axe in it
	tube("wood", [Vector3(0.25, 0.62, 3.9), Vector3(0.75, 1.05, 3.95)], [0.022], 6)
	box("iron", Vector3(0.22, 0.6, 3.9), Vector3(0.06, 0.2, 0.05), Basis(Vector3.BACK, 0.7))
	for k in 12:
		box("wood", Vector3(0.2 + r(-1.2, 1.2), 0.02, 3.9 + r(-1.0, 1.0)), Vector3(r(0.05, 0.12), 0.03, r(0.1, 0.25)), turn(r(0, TAU)))


# ---------------------------------------------------------------- by the houses of a town (its trade: island_builder._house_clutter)
# Each about 1.8 m long (z), 0.8 m deep (x).

func fish_rack() -> void:
	for z: float in [-0.95, 0.95]:
		post("dark", Vector3(-0.32, -0.1, z), Vector3(0.05, 1.85, z), 0.07)
		post("dark", Vector3(0.32, -0.1, z), Vector3(-0.05, 1.85, z), 0.07)
	for y: float in [1.72, 1.15]:
		post("wood", Vector3(0, y, -1.1), Vector3(0, y + 0.03, 1.1), 0.045)
		for k in 9:
			if rng.randf() < 0.82:
				var at := Vector3(r(-0.02, 0.02), y - 0.03, -0.88 + 0.22 * k)
				var l := r(0.3, 0.42)
				for s: float in [-1.0, 1.0]:  # split, hung by the tail
					tube("bone", [at, at + Vector3(s * 0.045, -l * 0.35, 0), at + Vector3(s * 0.075, -l * 0.8, 0), at + Vector3(s * 0.05, -l, 0)], [0.012, 0.035, 0.045, 0.012], 5)


func net_rack() -> void:
	for z: float in [-0.95, 0.95]:
		post("dark", Vector3(0, -0.1, z), Vector3(r(-0.04, 0.04), 1.75, z), 0.09)
	post("wood", Vector3(0, 1.7, -1.05), Vector3(0, 1.7, 1.05), 0.06)
	var sag := func(u: float, v: float) -> Vector3: return Vector3(0.05 + 0.34 * v + 0.05 * sin(u * 11.0), 1.68 - 1.35 * v + 0.10 * sin(u * 7.0) * v, lerpf(-0.9, 0.9, u))
	for i in 13:
		tube("burlap", [sag.call(i / 12.0, 0.0), sag.call(clampf(i / 12.0 + 0.03, 0, 1), 0.35), sag.call(i / 12.0, 0.7), sag.call(clampf(i / 12.0 - 0.03, 0, 1), 1.0)], [0.009], 3)
	for j in 10:
		var row := []
		for i in 9:
			row.append(sag.call(i / 8.0, j / 9.0))
		tube("burlap", row, [0.009], 3)
	for k in 6:
		boulder("wood", sag.call(k / 5.0, 1.0), Vector3(0.07, 0.07, 0.11), Basis(), 0.03)  # floats


func firewood() -> void:
	for z: float in [-0.95, 0.95]:
		post("dark", Vector3(0, -0.1, z), Vector3(0, 1.35, z), 0.08)
	for row in 7 + rng.randi() % 3:
		for k in 11:
			var rad := r(0.06, 0.088)
			var at := Vector3(-0.25 + r(-0.03, 0.03), 0.09 + 0.145 * row, -0.82 + 0.162 * k + 0.08 * (row % 2))
			lathe("dark", at, [[rad, 0.0], [rad, 0.5]], 6, false, Basis(Vector3.BACK, -PI / 2.0))
			lathe("wood", at + Vector3(0.5, 0, 0), [[rad, 0.0], [0.0, 0.003]], 6, false, Basis(Vector3.BACK, -PI / 2.0))


func laundry() -> void:
	for z: float in [-1.05, 1.05]:
		post("dark", Vector3(0, -0.1, z), Vector3(0, 2.0, z), 0.08)
	var line := []
	for k in 9:
		line.append(Vector3(0, 1.92 - 0.10 * sin(PI * k / 8.0), -1.05 + 2.1 * k / 8.0))
	tube("burlap", line, [0.009], 4)
	var z := -0.92
	while z < 0.7:
		var w := r(0.3, 0.62)
		var drop := r(0.5, 1.05)
		var s := _tool(["canvas", "cloth_c9c2b0", "cloth_8c4a42", "cloth_4c6480", "cloth_a08a4c", "cloth_6d7a5a"][rng.randi() % 6])
		s.set_smooth_group(0)
		var top := func(v: float) -> float: return 1.92 - 0.10 * sin(PI * clampf((v + 1.05) / 2.1, 0, 1))
		for i in 6:
			for j in 4:
				var q := []
				for c: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
					var zz: float = z + w * c[0] / 6.0
					q.append(Vector3(0.035 * sin(c[0] * 2.1 + z * 9.0) * c[1] / 4.0, float(top.call(zz)) - drop * c[1] / 4.0, zz))
				_quad(s, q[0], q[1], q[2], q[3], Vector3.RIGHT)
				_quad(s, q[0] - Vector3(0.006, 0, 0), q[1] - Vector3(0.006, 0, 0), q[2] - Vector3(0.006, 0, 0), q[3] - Vector3(0.006, 0, 0), Vector3.LEFT)
		z += w + r(0.05, 0.16)


func flower_pots() -> void:
	for k in 5 + rng.randi() % 3:
		var at := Vector3(r(-0.25, 0.25), 0.0, -0.85 + 0.3 * k)
		var big := r(0.75, 1.25)
		lathe("cloth_a0573a", at, [[0.10 * big, 0.0], [0.15 * big, 0.2 * big], [0.17 * big, 0.21 * big], [0.17 * big, 0.25 * big], [0.14 * big, 0.25 * big], [0.0, 0.22 * big]], 14, false)
		var bloom: String = ["cloth_b8483f", "cloth_d9b23c", "cloth_c777a0", "cloth_e3dfd2", "cloth_7a5aa0"][rng.randi() % 5]
		for j in 9:
			var a := r(0, TAU)
			var up := Vector3(cos(a) * r(0.06, 0.2), r(0.16, 0.34), sin(a) * r(0.06, 0.2)) * big
			tube("cloth_4f6b34", [at + Vector3(0, 0.22 * big, 0), at + Vector3(0, 0.22 * big, 0) + up], [0.008], 4)
			for leaf in 2:
				boulder("cloth_4f6b34", at + Vector3(0, 0.22 * big, 0) + up * r(0.3, 0.8) + Vector3(r(-0.03, 0.03), 0, r(-0.03, 0.03)), Vector3(0.075, 0.02, 0.04), turn(r(0, TAU), 0.5), 0.05)
			if j < 6:
				boulder(bloom, at + Vector3(0, 0.23 * big, 0) + up, Vector3(0.062, 0.045, 0.062), turn(a, 0.3), 0.1)


func pot_stack() -> void:
	box("wood", Vector3(-0.1, 0.62, 0), Vector3(0.42, 0.04, 1.9))
	for z: float in [-0.85, 0.85]:
		box("dark", Vector3(-0.1, 0.3, z), Vector3(0.36, 0.62, 0.06))
	for row in 2:
		var y := 0.0 if row == 0 else 0.64
		var z := -0.8
		while z < 0.8:
			var w := r(0.09, 0.15)
			var h := w * r(1.7, 3.0)
			lathe(["cloth_a0573a", "cloth_8c5a3c", "cloth_b98a5a", "tile"][rng.randi() % 4], Vector3(-0.1 + (0.3 if row == 0 else 0.0) * r(0.6, 1.0), y, z), [[w * 0.6, 0.0], [w * 0.95, h * 0.25], [w, h * 0.5], [w * 0.8, h * 0.75], [w * 0.45, h * 0.88], [w * 0.5, h], [w * 0.4, h * 0.99]], 14, false)
			z += w * 2.0 + 0.05


func hive() -> void:
	for k in 2:
		var at := Vector3(0, 0, -0.5 + 1.0 * k)
		for x: float in [-0.2, 0.2]:
			post("dark", at + Vector3(x, -0.1, 0), at + Vector3(x, 0.4, 0), 0.07)
		box("wood", at + Vector3(0, 0.42, 0), Vector3(0.66, 0.045, 0.6))
		var prof := []
		for j in 13:
			var t := float(j) / 12.0
			prof.append([0.25 * sqrt(maxf(1.0 - pow(t, 2.4), 0.0)) + (0.013 if j % 2 else 0.0), 0.46 * t])
		lathe("hay", at + Vector3(0, 0.44, 0), prof, 16, false)


func herb_rack() -> void:
	for z: float in [-0.9, 0.9]:
		post("dark", Vector3(0, -0.1, z), Vector3(0, 1.8, z), 0.07)
	post("wood", Vector3(0, 1.75, -1.0), Vector3(0, 1.75, 1.0), 0.05)
	for k in 9:
		var at := Vector3(0, 1.72, -0.8 + 0.2 * k)
		var tone: String = ["cloth_5f6f3c", "cloth_7a7a48", "cloth_8a6a8a", "hay", "cloth_9a4a3a"][rng.randi() % 5]
		for j in 7:
			tube(tone, [at, at + Vector3(r(-0.02, 0.02), -0.14, r(-0.02, 0.02)), at + Vector3(r(-0.08, 0.08), r(-0.42, -0.3), r(-0.07, 0.07))], [0.007, 0.01, 0.022], 4)
	sack(Vector3(0.1, 0, -0.5))
	box("wood", Vector3(0, 0.3, 0.45), Vector3(0.5, 0.05, 0.7))
	for x: float in [-0.2, 0.2]:
		box("dark", Vector3(x, 0.14, 0.45), Vector3(0.05, 0.3, 0.6))


func coal_heap() -> void:
	for z: float in [-0.9, 0.9]:
		box("dark", Vector3(-0.05, 0.3, z), Vector3(0.75, 0.62, 0.05))
	box("dark", Vector3(-0.4, 0.3, 0), Vector3(0.05, 0.62, 1.8))
	boulder("char", Vector3(-0.08, 0.05, 0), Vector3(0.75, 0.85, 1.75), Basis(), 0.12)
	for k in 26:
		boulder("char", Vector3(r(-0.3, 0.42), r(0.08, 0.42), r(-0.75, 0.75)) * Vector3(1, 0.7, 1), Vector3.ONE * r(0.09, 0.18), turn(r(0, TAU), 0.5), 0.2)
	post("wood", Vector3(0.45, 0.0, 0.4), Vector3(-0.1, 1.25, 0.5), 0.04)
	box("iron", Vector3(0.47, 0.06, 0.4), Vector3(0.05, 0.22, 0.2), Basis(Vector3.BACK, 0.4))


func anchor() -> void:
	var b := Basis(Vector3.BACK, 0.42)
	tube("iron", [b * Vector3(0, 0.05, 0), b * Vector3(0, 1.75, 0)], [0.055, 0.04], 8)
	post("dark", b * Vector3(0, 1.5, -0.55), b * Vector3(0, 1.5, 0.55), 0.09)
	for s: float in [-1.0, 1.0]:
		tube("iron", [b * Vector3(0, 0.05, 0), b * Vector3(0, 0.12, s * 0.35), b * Vector3(0, 0.42, s * 0.6)], [0.055, 0.05, 0.03], 7)
		box("iron", b * Vector3(0, 0.4, s * 0.56), Vector3(0.2, 0.22, 0.03), b * Basis(Vector3.RIGHT, s * 0.5))
	var ring := []
	for k in 13:
		ring.append(b * Vector3(0, 1.86 + 0.11 * cos(TAU * k / 12.0), 0.11 * sin(TAU * k / 12.0)))
	tube("iron", ring, [0.018], 5)
	for k in 9:
		var loop := []
		for j in 15:
			var a := TAU * j / 14.0
			loop.append(Vector3(0.42 + 0.02 * k, 0.04 + 0.045 * int(k / 3), 0.35) + Vector3(cos(a), 0, sin(a)) * (0.3 - 0.05 * (k % 3)))
		tube("burlap", loop, [0.022], 5)


func trough() -> void:
	lathe("dark", Vector3(0, 0.3, -0.85), [[0.0, 0.0], [0.3, 0.0], [0.3, 1.7], [0.0, 1.7]], 12, false, Basis(Vector3.RIGHT, PI / 2.0).scaled(Vector3(1.0, 1.0, 1.0)))
	box("hay", Vector3(0, 0.55, 0), Vector3(0.42, 0.16, 1.55), Basis(Vector3.UP, 0.02))
	for z: float in [-0.6, 0.6]:
		box("dark", Vector3(0, 0.08, z), Vector3(0.66, 0.16, 0.12))
	for k in 12:
		tube("hay", [Vector3(r(-0.2, 0.2), 0.6, r(-0.7, 0.7)), Vector3(r(-0.4, 0.4), r(0.4, 0.75), r(-0.8, 0.8))], [0.012, 0.004], 3)


func bolt_rack() -> void:
	for z: float in [-0.9, 0.9]:
		post("dark", Vector3(-0.15, -0.1, z), Vector3(-0.15, 1.7, z), 0.08)
	for row in 3:
		post("wood", Vector3(-0.15, 0.55 + 0.52 * row, -1.0), Vector3(-0.15, 0.55 + 0.52 * row, 1.0), 0.05)
		var tone: String = ["cloth_7a2f35", "cloth_3f5a74", "cloth_6a6f45", "cloth_b48a45", "cloth_5a4568"][rng.randi() % 5]
		var s := _tool(tone)
		s.set_smooth_group(0)
		for i in 12:
			for j in 3:
				var at := func(a: int, c: int) -> Vector3: return Vector3(-0.09 + 0.03 * sin(a * 1.7 + row) * (0.4 + c * 0.3), 0.58 + 0.52 * row - 0.15 * c, -0.8 + 1.6 * a / 12.0)
				_quad(s, at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1), Vector3.RIGHT)
	barrel(Vector3(0.25, 0, 0.55), 0.7)
