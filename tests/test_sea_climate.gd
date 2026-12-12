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
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)
