extends "res://tests/test_base.gd"


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var best := []
	var drop := 0.0
	var stats := [0, 0, 0, 0, 0]  # points, held >8 m over ground, >30 m, trench >15 m, >60 m
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		for r: Dictionary in isl.get("rivers", []):
			for k in r.pts.size():
				var p: Array = r.pts[k]
				var g: float = t._ground(i, isl, p[0], p[1])
				stats[0] += 1
				if float(p[2]) - g > 8.0: stats[1] += 1
				if float(p[2]) - g > 30.0: stats[2] += 1
				if g - float(p[2]) > 15.0: stats[3] += 1
				if g - float(p[2]) > 60.0: stats[4] += 1
				if k < r.pts.size() - 1 and t.is_fall(p, r.pts[k + 1]) and float(p[2]) - float(r.pts[k + 1][2]) > drop:
					drop = float(p[2]) - float(r.pts[k + 1][2])
					best = [i, r, k]
	print("river points %d, held over ground >8 m: %d, >30 m: %d; cut into ground >15 m: %d, >60 m: %d" % stats)
	if best.is_empty():
		print("no falls")
		return
	var isl: Dictionary = gen.world.islands[best[0]]
	var pts: Array = best[1].pts
	print("biggest fall %.0f m, island %s radius %.0f peak %.0f" % [drop, isl.name, isl.radius, isl.peak])
	for k in range(maxi(best[2] - 6, 0), mini(best[2] + 8, pts.size())):
		var p := Vector2(pts[k][0], pts[k][1])
		var n := Vector2(pts[mini(k + 1, pts.size() - 1)][0], pts[mini(k + 1, pts.size() - 1)][1]) - Vector2(pts[maxi(k - 1, 0)][0], pts[maxi(k - 1, 0)][1])
		var side := n.normalized().orthogonal()
		var line := ""
		for d: float in [-40.0, -20.0, -8.0, 0.0, 8.0, 20.0, 40.0]:
			var q := p + side * d
			line += " %4.0f/%-4.0f" % [t.height(q.x, q.y), t._ground(best[0], isl, q.x, q.y)]
		print("k%d surf %4.0f w %2.0f |%s" % [k, pts[k][2], pts[k][3], line])
