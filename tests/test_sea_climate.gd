extends SceneTree
## Pure test of src/sim/sea_climate.gd + the weather-aware sea routes (developer 2026-12-12: real currents, many wind directions).
const Climate := preload("res://src/sim/sea_climate.gd")
const SeaRoute := preload("res://src/sim/sea_route.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var seed := 20261201
	# 1. the wind: many directions over the sea, never dead, coherent over short distances, same answer every time
	var dirs := {}
	var lo := 9.0
	var hi := 0.0
	for i in 400:
		var p := Vector2(float(hash([i, 1]) % 180000) - 90000.0, float(hash([i, 2]) % 180000) - 90000.0)
		var w := Climate.wind_at(seed, p, 600.0)
		dirs[snappedf(rad_to_deg(w.angle()), 45.0)] = true
		lo = minf(lo, w.length())
		hi = maxf(hi, w.length())
	_check(dirs.size() >= 6, "the wind blows from many directions over the sea (%d of 8 octants)" % dirs.size())
	_check(lo >= Climate.WIND_FLOOR and hi <= 1.0 and hi - lo > 0.4, "wind strength varies from calm patches to stiff bands (%.2f..%.2f)" % [lo, hi])
	var p0 := Vector2(1000, 2000)
	var near := absf(Climate.wind_at(seed, p0, 100.0).angle_to(Climate.wind_at(seed, p0 + Vector2(300, 0), 100.0)))
	_check(near < 0.25, "the wind is nearly the same 300 m away (%.2f rad)" % near)
	_check(Climate.wind_at(seed, p0, 100.0) == Climate.wind_at(seed, p0, 100.0) and Climate.wind_at(seed, p0, 100.0) != Climate.wind_at(seed + 1, p0, 100.0), "same seed, same place, same time = same wind; another seed differs")
	_check(Climate.wind_at(seed, p0, 100.0) != Climate.wind_at(seed, p0, 5000.0), "the wind changes with the hours")
	# 1b. (2026-12-13, developer: "slow and then in a second fast") no jumps: over one real second (= 1 game minute) the
	# wind's strength changes by at most a few hundredths anywhere, storm edges included; gusts take tens of seconds.
	var jump := 0.0
	var at_storm_edge := 0
	for i in 300:
		var q := Vector2(float(hash([i, 7]) % 180000) - 90000.0, float(hash([i, 8]) % 180000) - 90000.0)
		for m in [100.0, 2000.0, 9000.0]:
			var st := Climate.storm_at(seed, q, m)
			if st > 0.0 and st < 0.3:
				at_storm_edge += 1
			for s in 60:
				var t: float = m + float(s)
				jump = maxf(jump, absf(Climate.wind_at(seed, q, t + 1.0).length() - Climate.wind_at(seed, q, t).length()))
	_check(jump < 0.03, "the wind never jumps: at most %.3f change in strength per second (storm edges sampled: %d)" % [jump, at_storm_edge])
	var g_flips := 0
	var g_prev := Climate.gust_at(seed, p0, 0.0)
	for s in 600:
		var g := Climate.gust_at(seed, p0, float(s + 1))
		if signf(g) != signf(g_prev):
			g_flips += 1
		g_prev = g
	_check(g_flips >= 4 and g_flips <= 40, "gusts come and go over tens of seconds (%d lulls/puffs in 10 minutes)" % g_flips)
	_check(Climate.mean_wind_at(seed, p0, 100.0) != Climate.wind_at(seed, p0, 100.0) and absf(Climate.mean_wind_at(seed, p0, 100.0).length() - Climate.wind_at(seed, p0, 100.0).length()) < 0.15, "the sea's mean wind is the wind without its gusts")
	# 2. the current: swirls (no net source/sink), bounded, slower than a ship, differs by place
	var e := 50.0
	var worst := 0.0
	var top := 0.0
	for i in 40:
		var q := Vector2(float(hash([i, 3]) % 180000) - 90000.0, float(hash([i, 4]) % 180000) - 90000.0)
		var div := (Climate.current_at(seed, q + Vector2(e, 0), 5.0).x - Climate.current_at(seed, q - Vector2(e, 0), 5.0).x + Climate.current_at(seed, q + Vector2(0, e), 5.0).y - Climate.current_at(seed, q - Vector2(0, e), 5.0).y) / (2.0 * e)
		worst = maxf(worst, absf(div))
		top = maxf(top, Climate.current_at(seed, q, 5.0).length())
	_check(worst < 0.0005, "the current goes round in loops, it never piles up or drains away (divergence %.6f)" % worst)
	_check(top <= Climate.MAX_CURRENT + 0.001 and top > 0.3, "currents are real but slower than a ship (top %.2f m/s)" % top)
	# 3. routes: a ship plans through the weather. With a river-in-the-sea (a strong current along the way) the same trip is
	#    cheaper with it than against it, by exactly the speed the current adds.
	var r := SeaRoute.new([], func(_p: Vector2) -> bool: return false)
	r.climate_seed = seed
	var a := Vector2(-20000, 0)
	var b := Vector2(20000, 0)
	var pf := r.plan(a, b, 600.0)
	var pb := r.plan(b, a, 600.0)
	var tf: float = r.timing(pf, 600.0)[1]
	var tb: float = r.timing(pb, 600.0)[1]
	_check(pf.size() >= 2 and tf > 0.0 and tb > 0.0, "routes plan through the real weather (%d legs, cost %.0f / %.0f)" % [pf.size() - 1, tf, tb])
	_check(not is_equal_approx(tf, tb), "the way there and the way back cost different (wind and current are not the same both ways)")
	var pl := r.plan(a, b, 600.0 + 4000.0)
	_check(r.plan(a, b, 600.0) == pf and pl.size() >= 2, "same hour = the same route; a day later the weather has moved on and the route may differ")
	# the current's help is counted: sailing a leg along the stream is cheaper than against it
	r._begin(600.0)
	var best_gain := 0.0
	for i in 60:
		var q2 := Vector2(float(hash([i, 5]) % 100000) - 50000.0, float(hash([i, 6]) % 100000) - 50000.0)
		var c := r.current_here(q2)
		if c.length() < 1.0:
			continue
		var along := c.normalized() * 2000.0
		var with_it := r._cost(q2, q2 + along)
		var against := r._cost(q2 + along, q2)
		best_gain = maxf(best_gain, absf(against - with_it))
	_check(best_gain > 100.0, "a leg costs less with the current than against it (best gap %.0f)" % best_gain)
	# 4. Storms: a tenth or so of the sea, a gale inside, and a sea state that builds big waves.
	var inside := 0
	var gale_ok := true
	for i in 600:
		var q := Vector2(float(hash([i, 7]) % 180000) - 90000.0, float(hash([i, 8]) % 180000) - 90000.0)
		var st := Climate.storm_at(seed, q, 2000.0)
		if st > 0.5:
			inside += 1
			if Climate.wind_at(seed, q, 2000.0).length() < 0.78:
				gale_ok = false
	_check(inside >= 12 and inside <= 220, "storms cover part of the open sea, not all of it (%d of 600 spots)" % inside)
	_check(gale_ok, "inside a storm the wind is a gale")
	var Waves := load("res://src/sim/waves.gd")
	Waves.state = 6.0
	var big: Array[Vector4] = Waves.uniforms(5.0)
	var tallest := 0.0
	for i in 400:
		tallest = maxf(tallest, absf(Waves.height(float(i) * 7.3, float(i) * 3.1, big)))
	Waves.state = 1.0
	_check(tallest > 2.5, "a storm sea throws waves taller than a house floor (%.1f m above the mean)" % tallest)
	# a swimmer rides the swell in every sea (2026-12-12): a storm's is tall, a light sea's small
	Waves.state = 5.0
	var lo_s := 9.0
	var hi_s := -9.0
	for i in 200:
		var hs: float = Waves.surface_at(float(i) * 9.1, float(i) * 4.7)
		lo_s = minf(lo_s, hs)
		hi_s = maxf(hi_s, hs)
		await process_frame
	Waves.state = 1.0
	await process_frame
	var lo_l := 9.0
	var hi_l := -9.0
	for i in 200:
		var hl: float = Waves.surface_at(float(i) * 9.1, float(i) * 4.7)
		lo_l = minf(lo_l, hl)
		hi_l = maxf(hi_l, hl)
	_check(hi_s - lo_s > 1.5 and hi_l - lo_l > 0.1 and hi_l - lo_l < (hi_s - lo_s) * 0.35, "swimmers rise and fall with the swell: %.1f m in a storm, %.1f m in a light sea" % [hi_s - lo_s, hi_l - lo_l])
	# 5. A long hull averages the waves out; a small one is thrown about (the same sea, 400 places).
	Waves.state = 5.0
	var Floating := load("res://src/view/floating.gd")
	var pitched := {}
	for len_ in [7.0, 20.0, 69.0]:
		var holder := Node3D.new()
		var fl: Node3D = Floating.new()
		fl.length = len_
		fl.beam = len_ * 0.3
		holder.add_child(fl)
		root.add_child(holder)
		await process_frame
		var most := 0.0
		for i in 300:
			holder.global_position = Vector3(float(i) * 11.7, 0.0, float(i) * 5.3)
			holder.rotation.y = float(i) * 0.37
			fl._at = Vector3.INF
			fl._x = Vector3.ZERO
			fl._v = Vector3.ZERO
			for k in 40:
				fl._process(0.05)
			most = maxf(most, absf(fl._x.y))
		pitched[len_] = most
		holder.queue_free()
	Waves.state = 1.0
	_check(pitched[7.0] > pitched[69.0] * 1.5 and pitched[7.0] > 0.08, "on one storm sea a 7 m launch pitches %.2f rad, a 69 m ship only %.2f" % [pitched[7.0], pitched[69.0]])
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)
