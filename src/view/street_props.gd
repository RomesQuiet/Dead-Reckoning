extends RefCounted
## What stands in a town's square, different from town to town (developer, 2026-12-26: "the fountains and props should be
## different from each other"): eight kinds of fountain and well, five of bench, three of stall roof, notice board and
## lamp post, all built here. What a town gets follows its size and people, then its name, so one town's things belong
## together and the same world always looks the same. Every kind + colour is one shared mesh.

const PropMaker := preload("res://src/view/prop_maker.gd")
const Maker := PropMaker.Maker
const STONES := ["stone", "pale", "granite"]

static var _made := {}


## The town a prop belongs to, out of its name ("GenBench4_1_2" = bench 2 of town 1 on island 4).
static func town_of(name: String) -> String:
	var digits := name.lstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
	return digits.left(digits.rfind("_")) if not (name.begins_with("GenWell") or name.begins_with("GenBoard")) and digits.contains("_") else digits


static func roll(town: String, what: String, n: int) -> int:
	return posmod(hash(town + "/" + what), n)


static func fountain_kind(name: String, houses: int, culture: String) -> String:
	var town := town_of(name)
	var kinds: Array = ["well", "trough", "pump"] if houses < 8 else (["well", "spouts", "trough", "basin", "pump", "spouts"] if houses < 22 else ["basin", "tiers", "obelisk", "spouts", "tiers", "star"])
	if culture in ["adobe", "whitewash"] and houses >= 8:
		kinds = ["star", "star", "well", "tiers"]
	return kinds[roll(town, "fountain", kinds.size())]


static func _mesh(key: String, build: Callable) -> ArrayMesh:
	if not _made.has(key):
		var m := Maker.new(hash(key))
		build.call(m)
		_made[key] = m.commit()
	return _made[key]


static func _add(body: Node3D, mesh: ArrayMesh, name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	body.add_child(mi, true)
	return mi


static func _solid(body: Node3D, shape: Shape3D, at: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)


static func _round(body: Node3D, radius: float, height: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	_solid(body, s, Vector3(0, height / 2.0, 0))


static func _block(body: Node3D, size: Vector3, at: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = size
	_solid(body, s, at)


## A fountain's stonework, its solid shapes and how it runs. Returns {reach: how far off people stand, pools, sheets,
## jets, streams}: site_style.gd makes the water of it.
static func fountain(body: Node3D, kind: String, town: String) -> Dictionary:
	var stone: String = STONES[roll(town, "stone", STONES.size())]
	var key := "fountain_%s_%s" % [kind, stone]
	match kind:
		"tiers":  # a round basin and two bowls, one over the other
			_add(body, _mesh(key, func(m: Maker) -> void:
				m.lathe(stone, Vector3.ZERO, [[3.0, 0.0], [3.0, 0.12], [2.84, 0.2], [2.78, 0.52], [2.9, 0.6], [2.95, 0.68], [2.88, 0.75], [2.5, 0.75], [2.42, 0.68], [2.45, 0.12], [0.3, 0.12]], 32, false)
				m.lathe(stone, Vector3.ZERO, [[0.75, 0.1], [0.75, 0.3], [0.5, 0.4], [0.38, 0.62], [0.42, 0.9], [0.32, 1.12], [0.4, 1.2], [0.9, 1.3], [1.3, 1.44], [1.4, 1.52], [1.4, 1.57], [1.32, 1.58], [1.22, 1.5], [0.8, 1.42], [0.3, 1.38], [0.24, 1.6], [0.28, 1.85], [0.2, 2.1], [0.26, 2.18], [0.5, 2.26], [0.7, 2.38], [0.74, 2.44], [0.7, 2.46], [0.6, 2.4], [0.2, 2.34], [0.12, 2.5], [0.18, 2.62], [0.12, 2.76], [0.03, 2.86]], 28, true)
				for k in 8:  # ribs under the big bowl
					var a := TAU * k / 8.0
					m.box(stone, Vector3(sin(a) * 0.72, 1.24, cos(a) * 0.72), Vector3(0.07, 0.1, 0.6), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -0.28))), "Fountain")
			_round(body, 2.95, 0.75)
			return {"reach": 3.3, "pools": [[2.44, 0.5, 1.7, 32], [1.26, 1.53, 0.85, 24], [0.64, 2.42, 0.2, 20]], "sheets": [[1.36, 1.55, 0.52], [0.7, 2.44, 1.55]], "jets": [[2.86, 2.0]]}
		"obelisk":  # a square basin, a pedestal that spouts on its four sides, a needle of stone
			_add(body, _mesh(key, func(m: Maker) -> void:
				var q := Basis(Vector3.UP, PI / 4.0)
				var s := sqrt(2.0)
				m.lathe(stone, Vector3.ZERO, [[2.5 * s, 0.0], [2.5 * s, 0.14], [2.38 * s, 0.2], [2.38 * s, 0.56], [2.5 * s, 0.62], [2.5 * s, 0.74], [2.06 * s, 0.74], [2.06 * s, 0.1], [0.2, 0.1]], 4, false, q)
				m.lathe(stone, Vector3.ZERO, [[0.82 * s, 0.1], [0.82 * s, 0.36], [0.68 * s, 0.44], [0.62 * s, 0.5], [0.62 * s, 1.34], [0.72 * s, 1.42], [0.76 * s, 1.52], [0.5 * s, 1.58], [0.42 * s, 1.62], [0.4 * s, 1.7], [0.24 * s, 4.3], [0.0, 4.7]], 4, false, q)
				m.lathe("brass", Vector3(0, 4.62, 0), [[0.03, 0.0], [0.09, 0.05], [0.12, 0.13], [0.09, 0.21], [0.0, 0.26]], 14, false)
				for k in 4:  # a carved mask and its lead spout on each side
					var a := TAU * k / 4.0
					var o := Vector3(sin(a), 0, cos(a))
					m.lathe(stone, o * 0.62 + Vector3(0, 1.02, 0), [[0.24, 0.0], [0.22, 0.05], [0.15, 0.09], [0.07, 0.11], [0.0, 0.11]], 14, false, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI / 2.0))
					m.lathe("iron", o * 0.7 + Vector3(0, 0.98, 0), [[0.035, 0.0], [0.035, 0.16]], 8, false, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI / 2.0))), "Fountain")
			_block(body, Vector3(5.0, 0.74, 5.0), Vector3(0, 0.37, 0))
			_block(body, Vector3(1.3, 3.6, 1.3), Vector3(0, 1.8, 0))
			return {"reach": 3.0, "square": true, "pools": [[2.08 * sqrt(2.0), 0.5, 1.35, 4]], "streams": range(4).map(func(k: int) -> Array: return [Vector3(sin(TAU * k / 4.0), 0, cos(TAU * k / 4.0)) * 0.86 + Vector3(0, 0.98, 0), Vector3(sin(TAU * k / 4.0), 0, cos(TAU * k / 4.0)) * 1.5, 0.5, 0.06])}
		"star":  # southern: a low tiled basin, a ring of thin jets playing inward over a lotus bowl
			_add(body, _mesh(key, func(m: Maker) -> void:
				m.lathe("plaster", Vector3.ZERO, [[2.7, 0.0], [2.7, 0.08], [2.55, 0.1], [2.55, 0.14]], 16, false)
				m.lathe("tile", Vector3.ZERO, [[2.5, 0.12], [2.5, 0.42]], 16, false)
				m.lathe("plaster", Vector3.ZERO, [[2.56, 0.42], [2.56, 0.5], [2.1, 0.5], [2.1, 0.44]], 16, false)
				m.lathe("tile", Vector3.ZERO, [[2.12, 0.46], [2.12, 0.08], [0.2, 0.08]], 16, false)
				m.lathe("plaster", Vector3.ZERO, [[0.5, 0.06], [0.42, 0.14], [0.2, 0.24], [0.16, 0.55], [0.22, 0.62], [0.52, 0.7], [0.72, 0.82], [0.74, 0.86], [0.68, 0.87], [0.5, 0.79], [0.1, 0.76]], 16, true)
				for k in 8:
					var a := TAU * k / 8.0
					m.lathe("brass", Vector3(sin(a) * 2.2, 0.5, cos(a) * 2.2), [[0.05, 0.0], [0.03, 0.05], [0.02, 0.1]], 8, true)), "Fountain")
			_round(body, 2.6, 0.5)
			return {"reach": 2.95, "pools": [[2.11, 0.36, 1.0, 16], [0.67, 0.84, 0.15, 16]], "sheets": [[0.71, 0.86, 0.38]], "jets": [[0.86, 1.5]],
				"streams": range(8).map(func(k: int) -> Array: return [Vector3(sin(TAU * k / 8.0), 0, cos(TAU * k / 8.0)) * 2.2 + Vector3(0, 0.6, 0), Vector3(-sin(TAU * k / 8.0) * 1.35, 2.6, -cos(TAU * k / 8.0) * 1.35), 0.4, 0.03])}
		"spouts":  # a drum with a cap of stone, running into a ring of trough
			_add(body, _mesh(key, func(m: Maker) -> void:
				m.lathe(stone, Vector3.ZERO, [[1.85, 0.0], [1.85, 0.56], [1.9, 0.6], [1.9, 0.68], [1.6, 0.68], [1.58, 0.1], [0.4, 0.1]], 12, false)
				m.lathe(stone, Vector3.ZERO, [[0.62, 0.1], [0.62, 0.3], [0.52, 0.36], [0.5, 1.5], [0.6, 1.56], [0.68, 1.66], [0.68, 1.74], [0.5, 1.92], [0.24, 2.12], [0.1, 2.2], [0.16, 2.3], [0.15, 2.42], [0.0, 2.52]], 12, false)
				for k in 4:
					var a := TAU * k / 4.0 + PI / 4.0
					m.lathe("iron", Vector3(sin(a), 0, cos(a)) * 0.45 + Vector3(0, 1.15, 0), [[0.03, 0.0], [0.03, 0.3], [0.04, 0.32]], 8, false, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI / 2.0))), "Fountain")
			_round(body, 1.9, 0.68)
			_round(body, 0.6, 2.2)
			return {"reach": 2.25, "pools": [[1.59, 0.5, 1.05, 12]], "streams": range(4).map(func(k: int) -> Array: return [Vector3(sin(TAU * k / 4.0 + PI / 4.0), 0, cos(TAU * k / 4.0 + PI / 4.0)) * 0.77 + Vector3(0, 1.15, 0), Vector3(sin(TAU * k / 4.0 + PI / 4.0), 0, cos(TAU * k / 4.0 + PI / 4.0)) * 0.85, 0.5, 0.05])}
		"trough":  # a village's: a long stone trough, a post with one spout
			_add(body, _mesh(key, func(m: Maker) -> void:
				for z: float in [-0.42, 0.42]:
					m.box(stone, Vector3(0, 0.3, z), Vector3(2.7, 0.6, 0.16))
				for x: float in [-1.27, 1.27]:
					m.box(stone, Vector3(x, 0.3, 0), Vector3(0.16, 0.6, 0.7))
				m.box(stone, Vector3(0, 0.08, 0), Vector3(2.5, 0.1, 0.8))
				m.box(stone, Vector3(0, 0.75, -0.68), Vector3(0.46, 1.5, 0.36))
				m.lathe(stone, Vector3(0, 1.5, -0.68), [[0.42, 0.0], [0.42, 0.07], [0.0, 0.3]], 4, false, Basis(Vector3.UP, PI / 4.0))
				m.lathe("iron", Vector3(0, 1.1, -0.52), [[0.03, 0.0], [0.03, 0.26]], 8, false, Basis(Vector3.RIGHT, PI / 2.0))
				m.box("dark", Vector3(1.9, 0.18, 0.1), Vector3(0.5, 0.36, 0.5))), "Fountain")
			_block(body, Vector3(2.7, 0.6, 1.0), Vector3(0, 0.3, 0))
			_block(body, Vector3(0.46, 1.6, 0.36), Vector3(0, 0.8, -0.68))
			_block(body, Vector3(0.5, 0.36, 0.5), Vector3(1.9, 0.18, 0.1))
			return {"reach": 1.75, "boxes": [[Vector3(2.44, 0.02, 0.72), Vector3(0, 0.48, 0)]], "streams": [[Vector3(0, 1.1, -0.26), Vector3(0, 0, 0.75), 0.48, 0.05]]}
		"pump":  # an iron hand pump over a wooden trough
			_add(body, _mesh(key, func(m: Maker) -> void:
				m.lathe(stone, Vector3.ZERO, [[1.3, 0.0], [1.3, 0.1], [1.22, 0.14]], 10, true)
				m.lathe("iron", Vector3(0, 0.14, -0.35), [[0.2, 0.0], [0.2, 0.05], [0.1, 0.08], [0.085, 0.75], [0.13, 0.8], [0.14, 1.15], [0.17, 1.18], [0.17, 1.22], [0.06, 1.3], [0.0, 1.38]], 14, false)
				m.lathe("iron", Vector3(0, 1.08, -0.28), [[0.045, 0.0], [0.045, 0.34], [0.055, 0.36]], 10, false, Basis(Vector3.RIGHT, PI / 2.0 + 0.25))
				m.box("iron", Vector3(0, 1.38, -0.72), Vector3(0.04, 0.05, 0.75), Basis(Vector3.RIGHT, 0.45))
				for z: float in [0.0, 0.62]:
					m.box("wood", Vector3(0, 0.38, z), Vector3(1.6, 0.42, 0.06))
				for x: float in [-0.77, 0.77]:
					m.box("wood", Vector3(x, 0.38, 0.31), Vector3(0.06, 0.42, 0.58))
				m.box("wood", Vector3(0, 0.22, 0.31), Vector3(1.5, 0.05, 0.6))
				for x: float in [-0.55, 0.55]:
					m.box("iron", Vector3(x, 0.38, 0.31), Vector3(0.05, 0.45, 0.72))), "Fountain")
			_block(body, Vector3(1.6, 0.6, 0.75), Vector3(0, 0.3, 0.31))
			_block(body, Vector3(0.4, 1.4, 0.4), Vector3(0, 0.7, -0.35))
			return {"reach": 1.7, "boxes": [[Vector3(1.5, 0.02, 0.56), Vector3(0, 0.5, 0.31)]]}
		"well":  # a ring of stone, a windlass under a little roof, a bucket on its rope
			_add(body, _mesh(key, func(m: Maker) -> void:
				m.lathe(stone, Vector3.ZERO, [[1.15, 0.0], [1.12, 0.2], [1.05, 0.24], [1.02, 0.74], [1.1, 0.78], [1.1, 0.9], [0.74, 0.9], [0.74, 0.0]], 14, false)
				for x: float in [-0.98, 0.98]:
					m.box("dark", Vector3(x, 1.35, 0), Vector3(0.14, 1.9, 0.14))
					m.box("dark", Vector3(x * 0.8, 2.12, 0), Vector3(0.08, 0.6, 0.08), Basis(Vector3.BACK, 0.75 * signf(x)))
				m.box("dark", Vector3(0, 2.3, 0), Vector3(2.3, 0.12, 0.12))
				m.lathe("wood", Vector3(-0.92, 1.62, 0), [[0.1, 0.0], [0.1, 1.84]], 10, false, Basis(Vector3.BACK, -PI / 2.0))
				m.lathe("burlap", Vector3(-0.2, 1.62, 0), [[0.125, 0.0], [0.125, 0.4]], 10, false, Basis(Vector3.BACK, -PI / 2.0))
				m.box("iron", Vector3(1.16, 1.5, 0), Vector3(0.04, 0.3, 0.04))
				m.box("iron", Vector3(1.28, 1.36, 0), Vector3(0.26, 0.04, 0.04))
				m.box("burlap", Vector3(0.05, 1.32, 0.11), Vector3(0.025, 0.6, 0.025))
				m.lathe("wood", Vector3(0.05, 0.72, 0.11), [[0.13, 0.0], [0.17, 0.3], [0.15, 0.3], [0.12, 0.04]], 12, true)
				for s: float in [-1.0, 1.0]:  # the roof: overlapping boards
					for k in 5:
						m.box("wood", Vector3(0, 2.72 - 0.135 * k, s * (0.09 + 0.17 * k)), Vector3(2.5, 0.03, 0.26), Basis(Vector3.RIGHT, s * 0.62))
				m.box("dark", Vector3(0, 2.8, 0), Vector3(2.55, 0.08, 0.1))), "Fountain")
			_round(body, 1.1, 0.9)
			for x: float in [-0.98, 0.98]:
				_block(body, Vector3(0.14, 2.3, 0.14), Vector3(x, 1.15, 0))
			return {"reach": 1.5, "pools": [[0.75, 0.32, 0.0, 14]]}
	# the turned basin, bowl and jet (2026-12-14); hers has eight sides, six or none
	var sides: int = [8, 6, 28][roll(town, "sides", 3)]
	_add(body, _mesh(key + str(sides), func(m: Maker) -> void:
		var basin := []
		for q: Array in [[2.98, 0.0], [2.98, 0.10], [2.86, 0.16], [2.80, 0.24], [2.80, 0.60], [2.85, 0.66], [2.93, 0.70], [2.93, 0.79], [2.87, 0.83], [2.42, 0.83], [2.37, 0.79], [2.37, 0.70], [2.43, 0.66], [2.43, 0.14], [0.3, 0.14]]:
			basin.append([float(q[0]) / cos(PI / sides), q[1]])
		m.lathe(stone, Vector3.ZERO, basin, sides, false, Basis(Vector3.UP, PI / sides))
		m.lathe(stone, Vector3.ZERO, [[0.46, 0.13], [0.46, 0.22], [0.37, 0.27], [0.28, 0.35], [0.245, 0.5], [0.29, 0.72], [0.33, 0.95], [0.30, 1.16], [0.22, 1.38], [0.20, 1.48], [0.27, 1.54], [0.31, 1.60], [0.46, 1.65], [0.69, 1.76], [0.85, 1.90], [0.91, 1.965], [0.91, 2.0], [0.85, 2.015], [0.80, 1.97], [0.60, 1.88], [0.20, 1.84], [0.14, 1.96], [0.10, 2.06], [0.12, 2.13], [0.155, 2.2], [0.15, 2.28], [0.09, 2.36], [0.04, 2.42]], 28, true)), "Fountain")
	_round(body, 2.8, 0.82)
	return {"reach": 3.15, "pools": [[2.45, 0.55, 1.15, sides], [0.8, 1.985, 0.3, 24]], "sheets": [[0.86, 2.0, 0.57]], "jets": [[2.42, 2.75]]}


## A bench (the seat is 0.48 m up and 1.9 m long in every kind). False = the plain one with a back (island_builder.gd).
static func bench(body: Node3D, name: String) -> bool:
	var town := town_of(name)
	var kind := roll(town, "bench", 5)
	if kind == 0:
		return false
	var stone: String = STONES[roll(town, "stone", STONES.size())]
	_add(body, _mesh("bench%d_%s" % [kind, stone], func(m: Maker) -> void:
		if kind == 1:  # a slab on two carved feet
			m.box(stone, Vector3(0, 0.43, 0), Vector3(1.9, 0.11, 0.5))
			m.box(stone, Vector3(0, 0.36, 0), Vector3(1.78, 0.04, 0.42))
			for x: float in [-0.66, 0.66]:
				m.box(stone, Vector3(x, 0.05, 0), Vector3(0.3, 0.1, 0.46))
				m.lathe(stone, Vector3(x, 0.1, 0), [[0.15, 0.0], [0.1, 0.08], [0.13, 0.16], [0.17, 0.25]], 12, false)
		elif kind == 2:  # half a log on two stumps
			m.box("wood", Vector3(0, 0.455, 0), Vector3(1.9, 0.05, 0.42))
			m.lathe("dark", Vector3(-0.94, 0.43, 0), [[0.0, 0.0], [0.2, 0.0], [0.2, 1.88], [0.0, 1.88]], 10, false, Basis(Vector3.BACK, -PI / 2.0).scaled(Vector3(1.0, 0.55, 1.0)))
			for x: float in [-0.6, 0.6]:
				m.lathe("dark", Vector3(x, 0, 0), [[0.17, 0.0], [0.15, 0.36]], 10, false)
		elif kind == 3:  # trestle: a thick board, splayed legs, no back
			m.box("wood", Vector3(0, 0.455, 0), Vector3(1.9, 0.055, 0.36))
			for x: float in [-0.72, 0.72]:
				for s: float in [-1.0, 1.0]:
					m.box("dark", Vector3(x, 0.22, s * 0.13), Vector3(0.07, 0.47, 0.06), Basis(Vector3.RIGHT, -s * 0.22))
				m.box("dark", Vector3(x, 0.2, 0), Vector3(0.05, 0.05, 0.28))
			m.box("dark", Vector3(0, 0.2, 0), Vector3(1.5, 0.05, 0.05))
		elif kind == 4:  # slats on wrought iron
			for k in 5:
				m.box("wood", Vector3(0, 0.465, -0.18 + 0.09 * k), Vector3(1.9, 0.03, 0.07))
			for k in 3:
				m.box("wood", Vector3(0, 0.62 + 0.12 * k, -0.235 - 0.022 * k), Vector3(1.9, 0.08, 0.025))
			for x: float in [-0.82, 0.82]:
				m.box("iron", Vector3(x, 0.44, 0), Vector3(0.05, 0.03, 0.46))
				for z: float in [-0.2, 0.2]:
					m.box("iron", Vector3(x, 0.22, z * 1.08), Vector3(0.045, 0.45, 0.045), Basis(Vector3.RIGHT, -signf(z) * 0.12))
				m.box("iron", Vector3(x, 0.68, -0.265), Vector3(0.045, 0.52, 0.03), Basis(Vector3.RIGHT, -0.18))
				m.box("iron", Vector3(x, 0.68, 0.0), Vector3(0.05, 0.035, 0.46))
				m.box("iron", Vector3(x, 0.56, 0.2), Vector3(0.035, 0.24, 0.035))), "Bench")
	return true


## The roof over a stall. False = the plain gable (island_builder.gd).
static func stall_roof(body: Node3D, name: String, size: Vector3, color: Color) -> bool:
	var kind := roll(name, "roof", 4)
	if kind == 0:
		return false
	var cloth := "cloth_" + color.to_html(false)
	_add(body, _mesh("roof%d_%s" % [kind, cloth], func(m: Maker) -> void:
		if kind == 1:  # a pointed tent with a knob
			var s := sqrt(2.0)
			m.lathe(cloth, Vector3.ZERO, [[1.0 * s, 0.0], [0.62 * s, 0.17], [0.3 * s, 0.42], [0.05, 0.8]], 4, false, Basis(Vector3.UP, PI / 4.0).scaled(Vector3(size.x / 2.0 + 0.3, 1.0, size.z / 2.0 + 0.3)))
			m.lathe("dark", Vector3(0, 0.78, 0), [[0.03, 0.0], [0.07, 0.06], [0.05, 0.14], [0.0, 0.17]], 8, false)
		elif kind == 2:  # striped, falling to the front
			for k in 9:
				m.box(cloth if k % 2 == 0 else "canvas", Vector3((k - 4) * (size.x + 0.5) / 9.0, 0.22, 0), Vector3((size.x + 0.5) / 9.0, 0.03, size.z + 0.7), Basis(Vector3.RIGHT, 0.2))
		elif kind == 3:  # boards, weathered, with a ridge
			for s: float in [-1.0, 1.0]:
				for k in 5:
					m.box("wood", Vector3(0, 0.6 - 0.12 * k, s * (0.12 + 0.25 * k)), Vector3(size.x + 0.5, 0.035, 0.34), Basis(Vector3.RIGHT, s * 0.42))
			m.box("dark", Vector3(0, 0.68, 0), Vector3(size.x + 0.6, 0.09, 0.12))), "Roof").position.y = size.y
	return true


## What crowns a notice board, by town: nothing, a little shingled roof, a carved crest.
static func board_top(body: Node3D, name: String) -> void:
	var kind := roll(town_of(name), "board", 3)
	if kind == 0:
		return
	_add(body, _mesh("board%d" % kind, func(m: Maker) -> void:
		if kind == 1:
			for s: float in [-1.0, 1.0]:
				for k in 3:
					m.box("wood", Vector3(0, 2.48 - 0.1 * k, s * (0.06 + 0.13 * k)), Vector3(2.4, 0.03, 0.2), Basis(Vector3.RIGHT, s * 0.62))
			m.box("dark", Vector3(0, 2.54, 0), Vector3(2.45, 0.07, 0.09))
		else:
			m.box("dark", Vector3(0, 2.15, 0), Vector3(2.2, 0.1, 0.18))
			m.lathe("wood", Vector3(0, 2.18, -0.04), [[0.62, 0.0], [0.62, 0.08]], 20, true, Basis(Vector3.RIGHT, PI / 2.0).scaled(Vector3(1.0, 0.55, 1.0)))
			for x: float in [-0.9, 0.9]:
				m.lathe("dark", Vector3(x, 2.2, 0), [[0.09, 0.0], [0.05, 0.05], [0.1, 0.13], [0.06, 0.22], [0.0, 0.28]], 10, false)
			for x: float in [-0.9, 0.9]:
				m.box("stone", Vector3(x, 0.12, 0), Vector3(0.36, 0.24, 0.36))), "Crown")


## A lamp post's stick (the lantern hangs from `arm` at the same height in every kind). False = the plain timber one.
static func lamp_post(body: Node3D, at: Vector3, arm: Vector3, high: float) -> bool:
	var town := town_of(String(body.name))
	var kind := roll(town, "lamp", 3)
	if kind == 0 or absf(high - 2.6) > 0.01:
		return false
	var reach := arm.length()
	var post := _add(body, _mesh("lamp%d_%.2f" % [kind, reach], func(m: Maker) -> void:
		if kind == 1:  # iron on a stone foot, a curl under the arm
			m.lathe("stone", Vector3.ZERO, [[0.2, 0.0], [0.2, 0.18], [0.13, 0.26]], 8, true)
			m.lathe("iron", Vector3.ZERO, [[0.06, 0.24], [0.05, 0.4], [0.035, 0.5], [0.032, 2.5], [0.06, 2.55], [0.05, 2.62], [0.0, 2.72]], 10, false)
			m.box("iron", Vector3(0, 2.48, reach / 2.0), Vector3(0.035, 0.035, reach))
			for k in 6:
				var a := PI / 2.0 * (k + 0.5) / 6.0
				m.box("iron", Vector3(0, 2.46 - 0.3 * (1.0 - sin(a)), 0.3 * (1.0 - cos(a))), Vector3(0.022, 0.1, 0.022), Basis(Vector3.RIGHT, PI / 2.0 - a))
		else:  # a squared post, chamfered, with a brace and a cap
			m.box("dark", Vector3(0, 1.28, 0), Vector3(0.13, 2.56, 0.13))
			m.box("stone", Vector3(0, 0.12, 0), Vector3(0.32, 0.24, 0.32))
			m.lathe("dark", Vector3(0, 2.56, 0), [[0.14, 0.0], [0.14, 0.05], [0.0, 0.2]], 4, false, Basis(Vector3.UP, PI / 4.0))
			m.box("dark", Vector3(0, 2.48, reach / 2.0), Vector3(0.08, 0.08, reach))
			m.box("dark", Vector3(0, 2.28, 0.17), Vector3(0.06, 0.42, 0.06), Basis(Vector3.RIGHT, 0.78))), "Post")
	post.position = at
	post.rotation.y = atan2(arm.x, arm.z)
	preload("res://src/view/assets.gd").fit_collision(body, post)
	return true
