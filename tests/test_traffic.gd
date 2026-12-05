extends SceneTree
## Pure test of src/sim/traffic.gd: the sea's boats are the same every run, move, face where they go, and stay off the land.
const Traffic := preload("res://src/sim/traffic.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var islands: Array = []
	for i in 12:
		islands.append({"pos": [float(i % 4) * 2200.0 - 3000.0, float(i / 4) * 2000.0 - 2000.0], "radius": 400.0 + 90.0 * (i % 3)})
	var a := Traffic.make(77, islands)
	var b := Traffic.make(77, islands)
	_check(a.size() > islands.size(), "there is traffic: lanes and fishing boats (%d for 12 islands)" % a.size())
	_check(str(a) == str(b), "the same world seed gives the same traffic")
	_check(str(Traffic.make(78, islands)) != str(a), "another seed, other traffic")
	var moved := 0
	var on_land := 0
	var faces_wrong := 0
	var total := 0
	for t: Dictionary in a:
		var p0 := Traffic.where(t, 100.0, islands)
		var p1 := Traffic.where(t, 160.0, islands)
		var p2 := Traffic.where(t, 400.0, islands)  # (a ship can be turning round at one of the times)
		if (p0.pos as Vector2).distance_to(p1.pos) > 20.0 or (p0.pos as Vector2).distance_to(p2.pos) > 20.0:
			moved += 1
		else:
			print("still: ", t.id, " ", p0.pos, " ", p1.pos)
		for m in range(0, 3000, 37):
			var w := Traffic.where(t, float(m), islands)
			total += 1
			for isl: Dictionary in islands:
				if (w.pos as Vector2).distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) + 40.0 and not (t.kind == "fish" and (t.c as Vector2) == Vector2(isl.pos[0], isl.pos[1])):
					on_land += 1
			var w2 := Traffic.where(t, float(m) + 0.5, islands)
			var step: Vector2 = (w2.pos as Vector2) - (w.pos as Vector2)
			if step.length() > 0.5 and step.normalized().dot(w.dir) < 0.5:
				faces_wrong += 1
	_check(moved == a.size(), "every boat moves (%d of %d)" % [moved, a.size()])
	_check(on_land == 0, "no boat is ever on an island (%d of %d samples)" % [on_land, total])
	_check(float(faces_wrong) / float(total) < 0.03, "boats point the way they sail (%d odd of %d)" % [faces_wrong, total])
	# Lanes sail wind-aware sea routes (ADR-005): round an island that blocks the straight line, never across it.
	var SeaRoute := preload("res://src/sim/sea_route.gd")
	var isles: Array = [{"pos": [0.0, 0.0], "radius": 600.0}, {"pos": [-3000.0, 0.0], "radius": 300.0}, {"pos": [3000.0, 0.0], "radius": 300.0}]
	var router: RefCounted = SeaRoute.new(isles, func(q: Vector2) -> bool: return q.length() < 600.0 or q.distance_to(Vector2(-3000, 0)) < 300.0 or q.distance_to(Vector2(3000, 0)) < 300.0)
	var lane := {"id": "x", "kind": "lane", "a": Vector2(-2600, 0), "b": Vector2(2600, 0), "phase": 0.0, "speed": 5.0, "size": 0.5, "from_i": 1, "to_i": 2}
	Traffic.route_lane(lane, router, Vector2(0, 1))
	var dry := true
	var ends_ok := true
	for m in range(0, 3000, 11):
		var w := Traffic.where(lane, float(m), isles)
		if (w.pos as Vector2).length() < 600.0:
			dry = false
	ends_ok = (Traffic.where(lane, 0.0, isles).pos as Vector2).distance_to(Vector2(-2600, 0)) < 200.0
	_check(lane.has("route") and lane.route.size() > 2 and dry and ends_ok, "a lane blocked by an island sails round it (%d legs, never on it)" % (lane.route.size() - 1 if lane.has("route") else 0))
	print("RESULT: ", "PASS" if _fails == 0 else "FAIL")
	quit(1 if _fails > 0 else 0)
