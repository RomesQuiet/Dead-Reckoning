extends SceneTree
## Pure test of src/sim/pathing.gd (no scene): routes go around walls, never through them.
const Pathing := preload("res://src/sim/pathing.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	# A wall 2 m thick from x=-1..1, z=-12..12 (north-south) between start and goal.
	var wall := func(p: Vector2) -> bool: return absf(p.x) < 1.5 and absf(p.y) < 12.0
	var start := Vector2(-8, 0)
	var goal := Vector2(8, 0)
	var route := Pathing.find(start, goal, wall)
	_check(not route.is_empty() and route[route.size() - 1].distance_to(goal) < 0.1, "a route to the far side exists and ends at the goal")
	var a := start
	var through := false
	for p in route:
		if not Pathing.line_clear(a, p, wall):
			through = true
		a = p
	_check(not through, "no leg of the route crosses the wall")
	_check(route.size() >= 2 and route.size() <= 6, "the route is a few straight legs, not a staircase (%d)" % route.size())
	var len := 0.0
	a = start
	for p in route:
		len += a.distance_to(p)
		a = p
	_check(len < 16.0 + 2.0 * 12.0 + 6.0, "and not wildly longer than going round the wall end (%.1f m)" % len)
	_check(Pathing.find(start, Vector2(-8, 5), wall) == PackedVector2Array([Vector2(-8, 5)]), "open ground: one straight leg")
	_check(Pathing.find(start, start, wall).is_empty(), "already there: nothing to walk")
	# A goal inside the wall: end as close as possible, outside it.
	var inside := Pathing.find(start, Vector2(0, 0), wall)
	_check(not inside.is_empty() and not wall.call(inside[inside.size() - 1]), "a goal inside a wall ends next to it, not in it")
	# A walled-in goal (closed box): no crash, ends outside.
	var box := func(p: Vector2) -> bool: return (absf(p.x) < 6.0 and absf(p.y) < 6.0) and not (absf(p.x) < 4.5 and absf(p.y) < 4.5)
	var shut := Pathing.find(Vector2(-12, 0), Vector2(0, 0), box)
	_check(not shut.is_empty() and not box.call(shut[shut.size() - 1]), "a sealed room: the route stops at the wall instead of looping")
	# Walkability map (src/sim/walk_map.gd): asks the world once per cell, then reads; forgetting an area asks again.
	var WalkMap = load("res://src/sim/walk_map.gd")
	check_cell_size(WalkMap)
	var wm = WalkMap.new()
	var calls := [0]
	var strip := func(q: Vector2) -> bool:
		calls[0] += 1
		return absf(q.y + 6.0) < 1.0
	var same := true
	for x in range(-20, 21):
		for z in range(-12, 4):
			var q := Vector2(x * Pathing.CELL, z * Pathing.CELL)
			same = same and wm.blocked(q, 0.0, strip) == (absf(q.y + 6.0) < 1.0)
			same = same and WalkMap.on_grid(q)
	_check(same, "the map gives the probe's answer at every cell (and A*'s points are on its grid)")
	var first: int = calls[0]
	for x in range(-20, 21):
		for z in range(-12, 4):
			wm.blocked(Vector2(x * Pathing.CELL, z * Pathing.CELL), 1.0, strip)
	_check(calls[0] == first, "asked again over the same streets: read from the map, no new probes (%d -> %d)" % [first, calls[0]])
	wm.forget_area(Vector2(0, -6), 2.0)
	wm.blocked(Vector2(0, -5 * Pathing.CELL), 2.0, strip)
	_check(calls[0] > first, "a forgotten area is asked again")
	var later: int = calls[0]
	wm.blocked(Vector2(0, 0), 2.0 + WalkMap.MAX_AGE + 1.0, strip)
	_check(calls[0] == later + 1, "a tile older than MAX_AGE is asked again (things that move)")
	_check(not WalkMap.on_grid(Vector2(0.37, 1.0)), "points between cells (string pulling) are not stored")
	# A search over a map: the same route as without one, and known ground is not asked again.
	var town = WalkMap.new()
	calls[0] = 0
	var plain := Pathing.find(Vector2(0, 3), Vector2(1, -14), strip_with_gap)
	var asks := [0]
	var ask := func(q: Vector2) -> bool:
		if WalkMap.on_grid(q):
			return town.blocked(q, 3.0, func(w: Vector2) -> bool:
				asks[0] += 1
				return strip_with_gap(w))
		return strip_with_gap(q)
	var over := Pathing.find_on(town, Vector2(0, 3), Vector2(1, -14), ask, 3.0)
	var once: int = asks[0]
	var again := Pathing.find_on(town, Vector2(0, 3), Vector2(1, -14), ask, 3.0)
	_check(plain.size() > 1 and over == plain and again == plain, "a route read from the map is the same route (%d turns)" % plain.size())
	_check(once > 20 and asks[0] == once, "and the second search asks nothing (%d questions, then %d)" % [once, asks[0] - once])
	_check(Pathing.find(Vector2(0.55, 0.55), Vector2(-0.55, -0.55), func(q: Vector2) -> bool: return q.length() < 0.2).size() == 1, "start and goal in one cell with something between: no crash")
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)


func strip_with_gap(q: Vector2) -> bool:
	return absf(q.y + 6.0) < 1.0 and absf(q.x - 9.0) > 1.5


func check_cell_size(WalkMap) -> void:
	_check(is_equal_approx(WalkMap.CELL, Pathing.CELL), "the walkability map uses the route grid (CELL %.1f)" % WalkMap.CELL)
