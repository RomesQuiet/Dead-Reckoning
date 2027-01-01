extends "res://src/view/place_maker.gd"
## Things for yards and fields, made in code, every leaf and rail a real piece (developer, 2026-12-31: "the world needs to be
## fuller. With triangles. Models"). dressing_view.gd sets them out; each kind has VARIANTS shapes, made once behind the loading screen.

const VARIANTS := 3
const KINDS := ["cabbages", "leeks", "beans", "rail_fence", "wattle", "sacks", "logs_cut", "brushwood", "tools", "hen_house", "handcart"]
const GREENS := ["cloth_5f8038", "cloth_71923f", "cloth_85a05c", "cloth_567a34"]
const RAIL := "cloth_8f7d66"  ## weathered wood
const POLE := "cloth_75644f"


func _soil(long: float, rows: int, gap: float) -> void:  # ridges of dug earth
	for k in rows:
		var x := (k - (rows - 1) / 2.0) * gap
		var pts := []
		var radii := []
		for j in 9:
			pts.append(Vector3(x + r(-0.03, 0.03), -0.03 + r(-0.015, 0.02), (j / 8.0 - 0.5) * long))
			radii.append(0.13 * r(0.85, 1.12))
		tube("char", pts, radii, 7)


func _leaf(what: String, at: Vector3, out: Vector3, long: float, wide: float, lift: float) -> void:
	var s := _tool(what)
	s.set_smooth_group(0)
	var side := Vector3.UP.cross(out).normalized() * wide * 0.5
	var a := at
	for k in 3:
		var u := (k + 1) / 3.0
		var b := at + out * long * u + Vector3.UP * lift * (u * 1.5 - u * u * 0.8)
		var w0 := side * sin(PI * clampf(u - 0.333 + 0.12, 0.0, 1.0))
		var w1 := side * sin(PI * clampf(u * 0.92, 0.0, 1.0))
		_quad(s, a - w0, a + w0, b + w1, b - w1, Vector3.UP)
		_quad(s, a - w0 - Vector3.UP * 0.004, a + w0 - Vector3.UP * 0.004, b + w1 - Vector3.UP * 0.004, b - w1 - Vector3.UP * 0.004, Vector3.DOWN)
		a = b


func cabbages() -> void:
	_soil(3.6, 4, 0.62)
	for row in 4:
		for k in 7:
			if rng.randf() < 0.1:
				continue
			var at := Vector3((row - 1.5) * 0.62 + r(-0.04, 0.04), 0.08, -1.55 + k * 0.52 + r(-0.05, 0.05))
			var big := r(0.75, 1.15)
			var green: String = GREENS[rng.randi() % GREENS.size()]
			boulder(green, at + Vector3(0, 0.1, 0) * big, Vector3(0.2, 0.18, 0.2) * big, turn(r(0, TAU), 0.1), 0.08)
			for j in 9:
				var a := TAU * j / 9.0 + r(-0.2, 0.2)
				_leaf(green if j % 3 else GREENS[2], at, Vector3(cos(a), 0, sin(a)), 0.24 * big, 0.2 * big, r(0.06, 0.16))


func leeks() -> void:
	_soil(3.6, 4, 0.62)
	for row in 4:
		for k in 15:
			var at := Vector3((row - 1.5) * 0.62 + r(-0.03, 0.03), 0.07, -1.65 + k * 0.236)
			var green: String = GREENS[rng.randi() % GREENS.size()]
			for j in 6:
				var a := r(0, TAU)
				_leaf(green, at, Vector3(cos(a), 0, sin(a)), r(0.1, 0.24), 0.045, r(0.22, 0.42))


func beans() -> void:
	_soil(3.6, 3, 0.85)
	for row in 3:
		for k in 5:
			var at := Vector3((row - 1) * 0.85, 0.0, -1.4 + k * 0.7)
			var top := at + Vector3(r(-0.05, 0.05), 1.75, r(-0.05, 0.05))
			for j in 3:
				var a := TAU * j / 3.0 + r(-0.2, 0.2)
				post(RAIL, at + Vector3(cos(a) * 0.24, 0, sin(a) * 0.24), top + Vector3(cos(a), 0.8, sin(a)) * -0.05, 0.026)
			for j in 54:
				var u := r(0.08, 0.95)
				var a := r(0, TAU)
				_leaf(GREENS[rng.randi() % GREENS.size()], at.lerp(top, u) + Vector3(cos(a), 0, sin(a)) * 0.2 * (1.0 - u), Vector3(cos(a), 0, sin(a)), r(0.13, 0.22), r(0.12, 0.18), r(-0.05, 0.06))


## Two metres of it along Z, a post at each end.
func rail_fence() -> void:
	for z: float in [-1.0, 1.0]:
		post(POLE, Vector3(0, -0.35, z), Vector3(r(-0.03, 0.03), 1.12 + r(-0.06, 0.08), z), 0.11)
	for y: float in [0.34, 0.68, 0.98]:
		var a := Vector3(0.05, y + r(-0.05, 0.05), -1.14)
		var b := Vector3(0.05, y + r(-0.05, 0.05), 1.14)
		tube(RAIL, [a, a.lerp(b, 0.33) + Vector3(r(-0.02, 0.02), r(-0.03, 0.02), 0), a.lerp(b, 0.7) + Vector3(r(-0.02, 0.02), r(-0.03, 0.02), 0), b], [0.045, 0.05, 0.044, 0.036], 6)


func wattle() -> void:
	for k in 7:
		var z := -1.0 + k / 3.0
		post(POLE, Vector3(0, -0.3, z), Vector3(r(-0.02, 0.02), 1.0 + r(-0.08, 0.1), z), 0.045)
	for row in 15:
		var pts := []
		for j in 13:
			var z := -1.05 + 2.1 * j / 12.0
			pts.append(Vector3(0.034 * cos(PI * (z + 1.0) * 3.0) * (1.0 if row % 2 else -1.0), 0.07 + row * 0.058 + r(-0.008, 0.008), z))
		tube(RAIL if row % 3 else POLE, pts, [0.024], 4)


func sacks() -> void:
	for at: Vector3 in [Vector3(0, 0, -0.42), Vector3(0.04, 0, 0.3), Vector3(-0.02, 0, 0.95)].slice(0, 2 + rng.randi() % 2):
		sack(at)
	if rng.randf() < 0.6:
		lathe("burlap", Vector3(-0.3, 0.62, -0.05), [[0.0, 0.0], [0.16, 0.02], [0.24, 0.14], [0.25, 0.4], [0.2, 0.56], [0.07, 0.62], [0.05, 0.7], [0.0, 0.71]], 16, true, Basis(Vector3.BACK, -PI / 2.0) * Basis(Vector3.UP, 0.4))


func logs_cut() -> void:  # a heap of short logs, some split
	for k in 16:
		var row := 0 if k < 7 else (1 if k < 12 else 2)
		var col := k if row == 0 else (k - 7 if row == 1 else k - 12)
		var rad := r(0.085, 0.12)
		var at := Vector3(-0.25 + r(-0.05, 0.05), 0.1 + row * 0.185, -0.66 + (col + row * 0.5) * 0.22)
		lathe("dark", at, [[rad, 0.0], [rad * r(0.94, 1.04), 0.5]], 9, false, Basis(Vector3.BACK, -PI / 2.0) * Basis(Vector3.RIGHT, r(-0.04, 0.04)))
		for e: float in [0.0, 0.5]:
			lathe("wood", at + Vector3(e, 0, 0), [[rad * 0.98, 0.0], [0.0, 0.004 if e > 0.0 else -0.004]], 9, false, Basis(Vector3.BACK, -PI / 2.0))


func brushwood() -> void:  # a bundle of sticks, tied
	for k in 34:
		var a := r(0, TAU)
		var d := sqrt(rng.randf()) * 0.19
		var at := Vector3(cos(a) * d, 0.2 + sin(a) * d, 0)
		var bend := Vector3(r(-0.08, 0.08), r(-0.05, 0.1), 0)
		tube("dark" if k % 3 else "wood", [at + Vector3(0, 0, -0.62 + r(-0.12, 0.12)) + bend, at, at + Vector3(0, 0, 0.62 + r(-0.12, 0.12)) - bend * 0.5], [0.009, 0.013, 0.006], 4)
	for z: float in [-0.25, 0.25]:
		lathe("straw", Vector3(0, 0.2, z), [[0.205, -0.015], [0.21, 0.015]], 14, false, Basis(Vector3.RIGHT, PI / 2.0))


func tools() -> void:  # leaning on a wall behind them (-X)
	for k in 3:
		var z := -0.35 + k * 0.33 + r(-0.05, 0.05)
		var foot := Vector3(0.24, 0.0, z)
		var head := Vector3(-0.17, 1.42 + r(-0.12, 0.12), z + r(-0.12, 0.12))
		tube("wood", [foot, foot.lerp(head, 0.5), head], [0.016], 6)
		if k == 0:  # a rake
			box("wood", head, Vector3(0.05, 0.04, 0.42))
			for j in 7:
				box("iron", head + Vector3(0.05, 0.0, -0.18 + j * 0.06), Vector3(0.09, 0.012, 0.012))
		elif k == 1:  # a fork
			for j in 3:
				tube("iron", [head, head + Vector3(0, 0.1, (j - 1) * 0.07), head + Vector3(-0.0, 0.34, (j - 1) * 0.07)], [0.01], 5)
		else:  # a hoe
			box("iron", head + Vector3(0.05, 0.02, 0), Vector3(0.14, 0.02, 0.17))


func hen_house() -> void:
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.55, 0.55]:
			post("dark", Vector3(x, -0.05, z), Vector3(x, 0.5, z), 0.07)
	for k in 6:  # board walls
		var y := 0.46 + k * 0.105
		for x: float in [-0.46, 0.46]:
			box("wood", Vector3(x, y, 0), Vector3(0.03, 0.1, 1.2), Basis(Vector3.RIGHT, r(-0.01, 0.01)))
		box("wood", Vector3(0, y, -0.6), Vector3(0.94, 0.1, 0.03))
		for x: float in [-0.32, 0.32]:
			box("wood", Vector3(x, y, 0.6), Vector3(0.3, 0.1, 0.03))
	box("dark", Vector3(0, 0.42, 0), Vector3(0.95, 0.05, 1.22))
	for side: float in [-1.0, 1.0]:  # a roof of straw
		box("hay", Vector3(side * 0.3, 1.28, 0), Vector3(0.78, 0.13, 1.5), Basis(Vector3.BACK, -side * 0.72))
	box("wood", Vector3(0, 0.22, 0.98), Vector3(0.26, 0.03, 0.95), Basis(Vector3.RIGHT, 0.5))
	for k in 5:
		box("dark", Vector3(0, 0.08 + k * 0.075, 1.3 - k * 0.14), Vector3(0.26, 0.02, 0.03))


func handcart() -> void:
	cart()
