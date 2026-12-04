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
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)
