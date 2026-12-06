extends SceneTree
## Pure test of src/sim/sea_route.gd (ADR-005): ships plan routes round islands and with the wind (they tack upwind).
const SeaRoute := preload("res://src/sim/sea_route.gd")
const Sailing := preload("res://src/sim/sailing.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var islands: Array = [{"pos": [0.0, 0.0], "radius": 1500.0}, {"pos": [6000.0, 2500.0], "radius": 800.0}]
	var is_land := func(p: Vector2) -> bool:
		for isl: Dictionary in islands:
			if p.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius):
				return true
		return false
	var t0 := Time.get_ticks_msec()
	var r := SeaRoute.new(islands, is_land)
	print("grid made in %d ms" % (Time.get_ticks_msec() - t0))
	# 1. round an island, never over land
	var a := Vector2(-3000, 0)
	var b := Vector2(3000, 0)
	var calm := Vector2.ZERO
	t0 = Time.get_ticks_msec()
	var path := r.plan(a, b, calm)
	var ms := Time.get_ticks_msec() - t0
	var dry := true
	for i in range(1, path.size()):
		for k in 20:
			if is_land.call(path[i - 1].lerp(path[i], k / 20.0)):
				dry = false
	_check(path[0] == a and path[path.size() - 1] == b and dry and path.size() >= 3, "a route round an island never crosses land (%d points, %d ms)" % [path.size(), ms])
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	_check(length < 6000.0 * 1.45 and length > 6000.0, "and it is a short way round, not a detour (%.0f m for 6 km across)" % length)
	# 2. with the wind: straight downwind, zigzag (tacking) upwind
	var from := Vector2(-6000, -6000)
	var to := Vector2(-6000, 2000)  # 8 km north (+z), open sea
	var down := Vector2(0, 1)  # the wind blows to +z: sailing there is downwind
	var up := Vector2(0, -1)
	var pd := r.plan(from, to, down)
	var pu := r.plan(from, to, up)
	var td: float = r.timing(pd, down)[1]
	var tu: float = r.timing(pu, up)[1]
	var tacks := true
	for i in range(1, pu.size()):
		if Sailing.wind_angle(pu[i] - pu[i - 1], up) > 150.0:
			tacks = false  # a leg straight into the wind: a real ship can't
	var dl := 0.0
	for i in range(1, pd.size()):
		dl += pd[i - 1].distance_to(pd[i])
	_check(dl < from.distance_to(to) * 1.25, "downwind: nearly straight (%.0f m for %.0f; a broad reach is faster than dead downwind, so it may gybe)" % [dl, from.distance_to(to)])
	_check(pu.size() >= 3 and tacks, "upwind: it tacks, no leg points into the wind (%d legs)" % (pu.size() - 1))
	_check(tu > td * 1.4, "and upwind takes longer (%.0f vs %.0f)" % [tu, td])
	# 3. the same request again comes from the cache, and positions follow the legs
	t0 = Time.get_ticks_msec()
	var again := r.plan(from, to, up)
	_check(again == pu and Time.get_ticks_msec() - t0 < 5, "asked again: the same route, at once (cache)")
	var tm: Array = r.timing(pu, up)
	var mid: Dictionary = SeaRoute.along(pu, tm[0], 0.5)
	var start: Dictionary = SeaRoute.along(pu, tm[0], 0.0)
	var end: Dictionary = SeaRoute.along(pu, tm[0], 1.0)
	_check((start.pos as Vector2).distance_to(from) < 1.0 and (end.pos as Vector2).distance_to(to) < 1.0 and (mid.pos as Vector2).y > from.y and (mid.pos as Vector2).y < to.y,
		"along the route: start, middle, end where they should be")
	_check(r.is_sea(Vector2(-6000, 0)) and not r.is_sea(Vector2(0, 0)), "the grid knows sea from land")
	# 4. a long route across the sea is quick enough for a ship coming into sight
	t0 = Time.get_ticks_msec()
	var far := r.plan(Vector2(-18000, -15000), Vector2(16000, 14000), Vector2(0.7, 0.3))
	_check(far.size() >= 2 and Time.get_ticks_msec() - t0 < 1500, "a route across the whole sea: %d ms" % (Time.get_ticks_msec() - t0))
	# 2026-12-06: the sea is 100 km across: a route from one edge to the other, round an island in the way, and in a headwind
	var far_islands: Array = [{"pos": [0.0, 0.0], "radius": 4000.0}, {"pos": [-30000.0, 500.0], "radius": 1800.0}]
	var far_land := func(p: Vector2) -> bool:
		for isl: Dictionary in far_islands:
			if p.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius):
				return true
		return false
	var fr := SeaRoute.new(far_islands, far_land)
	t0 = Time.get_ticks_msec()
	var across := fr.plan(Vector2(-48000, 0), Vector2(48000, 0), Vector2(0, 1))
	var far_ms := Time.get_ticks_msec() - t0
	var far_dry := true
	for i in range(1, across.size()):
		for k in 40:
			if far_land.call(across[i - 1].lerp(across[i], k / 40.0)):
				far_dry = false
	var far_len := 0.0
	for i in range(1, across.size()):
		far_len += across[i - 1].distance_to(across[i])
	_check(across[0] == Vector2(-48000, 0) and across[across.size() - 1] == Vector2(48000, 0) and far_dry and far_len < 96000.0 * 1.3, "a route across the whole 100 km sea goes round the islands in the way (%.0f km, %d points, %d ms)" % [far_len / 1000.0, across.size(), far_ms])
	t0 = Time.get_ticks_msec()
	var head := fr.plan(Vector2(-48000, 0), Vector2(48000, 0), Vector2(-1, 0))  # the wind blows straight at the ship
	_check(head.size() >= 3 and head[head.size() - 1] == Vector2(48000, 0), "into a headwind the long route still finds its way (%d points, %d ms)" % [head.size(), Time.get_ticks_msec() - t0])
	print("RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
