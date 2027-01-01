extends "res://tests/test_base.gd"
## Terrain angle for walkers (data/slopes.json): pure rules + the real terrain's steepness distribution.
const Slope := preload("res://src/sim/slope.gd")


func run() -> void:
	var flat := Vector3.UP
	var a30 := Vector3(sin(deg_to_rad(30)), cos(deg_to_rad(30)), 0)  # surface faces +x = downhill is +x
	check(absf(Slope.angle(a30) - 30.0) < 0.01, "angle of a 30 degree normal")
	check(Slope.factor(flat, Vector3.RIGHT) == 1.0, "flat ground: full speed")
	check(Slope.factor(a30, Vector3.LEFT) < 1.0, "uphill on 30 deg is slower")
	check(Slope.factor(a30, Vector3.RIGHT) > 1.0, "downhill is faster")
	check(is_equal_approx(Slope.factor(a30, Vector3.FORWARD), 1.0), "across a slope: unchanged")
	var top := Vector3(sin(deg_to_rad(42)), cos(deg_to_rad(42)), 0)
	check(absf(Slope.factor(top, Vector3.LEFT) - float(Slope.cfg().uphill_min)) < 0.01, "steepest walkable slope uphill = uphill_min")
	check(not Slope.steep(top) and Slope.steep(Vector3(sin(deg_to_rad(50)), cos(deg_to_rad(50)), 0)), "42 walkable, 50 not")
	check(Slope.can_sprint(a30, Vector3.LEFT) and Slope.can_sprint(a30, Vector3.RIGHT), "you can run up 30 deg too (developer, 2026-12-30)")
	# real terrain: how much of each island's land is steeper than the walk limit
	var gen: Node = main.get_node("Generated")
	var t = gen.terrain.terrain
	var worst := 0.0
	for isl: Dictionary in gen.world.islands.slice(0, 6):
		var n := 0
		var bad := 0
		var steep_sum := 0
		for k in 400:
			var x: float = isl.pos[0] + (hash([k, 1]) % 2000 - 1000) / 1000.0 * isl.radius * 0.8
			var z: float = isl.pos[1] + (hash([k, 2]) % 2000 - 1000) / 1000.0 * isl.radius * 0.8
			var h: float = t.height(x, z)
			if h < 0.5:
				continue
			n += 1
			var nx: float = t.height(x + 1.0, z) - t.height(x - 1.0, z)
			var nz: float = t.height(x, z + 1.0) - t.height(x, z - 1.0)
			if Slope.steep(Vector3(-nx / 2.0, 1.0, -nz / 2.0).normalized()):
				bad += 1
		var frac := float(bad) / maxf(n, 1)
		worst = maxf(worst, frac)
		print("  %s %s r=%d land samples %d, too steep %.0f%%" % [isl.get("name", "?"), t._form[gen.world.islands.find(isl)].style if t.get("_form") is Array else "", isl.radius, n, frac * 100.0])
	check(worst < 0.5, "half of every island at least can be walked, a mountain range too (worst %.0f%% too steep)" % (worst * 100.0))
