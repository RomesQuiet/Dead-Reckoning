extends RefCounted
## Sea routes like a map app, but for sailing ships (ADR-005): A* over a grid of 320 m sea cells, where a step costs
## its length divided by how fast a ship sails on that heading in this wind (data/boats/sloop.json polar). Straight
## into the wind is nearly impossible, so routes tack (zigzag) upwind and run straight downwind, and go round islands.
## The search itself is C# (csharp/Sim/SeaRoute.cs, 2026-12-25): this file keeps the land, the weather and the caches.
## Pure: the world says which points are land (a Callable on the sea plane), the wind is a Vector2 ("blows to").
## Routes are cached by start cell, end cell and the wind's direction (16 sectors).
##
## Since 2026-12-12 the sea has real weather (sea_climate.gd): `plan(from, to, when)` takes either a Vector2 (one wind
## for the whole sea, no current: the old behaviour, tests) or a float (game minutes): then the wind and the current
## differ from place to place (sampled on a 4 km grid made once per 3 game hours), a step costs its length over the
## speed made good ALONG it (sail speed in the local wind + the current pushing along or against), so routes ride
## favourable currents and fair winds, dodge headwinds and calms, and take different tacks on different days.

const Sailing := preload("res://src/sim/sailing.gd")
const Climate := preload("res://src/sim/sea_climate.gd")
const CELL := 320.0  ## (160 until the sea doubled, 2026-12-10: the same number of cells to search for twice the way)
const EXTENT := 101000.0  ## the grid covers -EXTENT..EXTENT on x and z (the storm wall, 100.7 km, is inside)
const MIN_SPEED := 0.12  ## share of top speed straight into the wind (a ship can still claw its way, slowly)
const MAX_EXPAND := 45000  ## A* gives up after this many cells (then: the straight line, pushed off land by the caller)

const TOP := 14.0  ## m/s: the top speed the costs are relative to (data/boats/sloop.json max_speed)
const GRID := 4000.0  ## the weather grid (m)
const GRID_SIDE := 51  ## ceil(2 x EXTENT / GRID)
const GRIDS_MAX := 24  ## weather grids kept (ships on voyages left at different hours: with 4 they were made again and again)
const SOON_MAX := 600  ## routes plan_soon remembers
const BUCKET := 180.0  ## game minutes one weather grid serves

var climate_seed := -1  ## the world seed (world_gen sets it): without it a float `when` falls back to the old single wind
var size: int
var land := PackedByteArray()  ## 1 = no ship goes here
var _uniform := Vector2.ZERO  ## the wind of this call when there is no field
var _field_w := PackedVector2Array()  ## the grid of this call (empty = uniform)
var _field_c := PackedVector2Array()
var _grids := {}  ## bucket -> [winds, currents]
var polar: Array = []
var _cache := {}
var _soon := {}  ## plan_soon's routes: [from, to, weather bucket] -> its job
var _lock := Mutex.new()  ## guards _grids
var _bridge: RefCounted = load("res://src/bridge/SeaRouteBridge.cs").new()


## islands: [{pos: [x, z], radius}] (only cells near them are asked about); is_land: func(Vector2) -> bool.
func _init(islands: Array, is_land: Callable, boat_polar: Array = []) -> void:
	size = int(ceil(EXTENT * 2.0 / CELL))
	land.resize(size * size)
	land.fill(0)
	polar = boat_polar if not boat_polar.is_empty() else [[0, 0.75], [60, 0.9], [100, 1.0], [135, 0.6], [150, 0.0], [180, 0.0]]
	for isl: Dictionary in islands:
		var c := Vector2(isl.pos[0], isl.pos[1])
		var r := float(isl.radius) + 260.0
		var lo := _cell(c - Vector2(r, r))
		var hi := _cell(c + Vector2(r, r))
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var p := _point(Vector2i(x, y))
				if p.distance_to(c) <= r and is_land.call(p):
					land[y * size + x] = 1
	# A cell is land if ANY of it is: a sea cell next to land also checks points all over it (a coast can cut ~220 m into a
	# cell whose centre is wet, and a leg through it would clip the island). Only coastal cells: loading stays quick.
	var coast: Array[Vector2i] = []
	for isl: Dictionary in islands:
		var c := Vector2(isl.pos[0], isl.pos[1])
		var r := float(isl.radius) + 260.0
		var lo := _cell(c - Vector2(r, r))
		var hi := _cell(c + Vector2(r, r))
		for y in range(maxi(lo.y, 1), mini(hi.y, size - 2) + 1):
			for x in range(maxi(lo.x, 1), mini(hi.x, size - 2) + 1):
				if land[y * size + x] == 0 and (land[y * size + x - 1] == 1 or land[y * size + x + 1] == 1 or land[(y - 1) * size + x] == 1 or land[(y + 1) * size + x] == 1):
					coast.append(Vector2i(x, y))
	for q: Vector2i in coast:
		var p := _point(q)
		for k in 25:  # a 5 x 5 net over the cell, 80 m apart
			if is_land.call(p + (Vector2(k % 5, k / 5) / 4.0 - Vector2(0.5, 0.5)) * CELL):
				land[q.y * size + q.x] = 1
				break
	var angles := PackedFloat64Array()
	var shares := PackedFloat64Array()
	for p: Array in polar:
		angles.append(p[0])
		shares.append(p[1])
	_bridge.Setup(land, size, CELL, EXTENT, angles, shares, MAX_EXPAND)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x + EXTENT) / CELL), 0, size - 1), clampi(int((p.y + EXTENT) / CELL), 0, size - 1))


func _point(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL - EXTENT, (c.y + 0.5) * CELL - EXTENT)


func is_sea(p: Vector2) -> bool:
	var c := _cell(p)
	return land[c.y * size + c.x] == 0


## Picks the weather of a call: a Vector2 (one wind) or minutes (the field). Returns a cache tag.
func _begin(when: Variant) -> int:
	if when is Vector2:
		_field_w = PackedVector2Array()
		_field_c = PackedVector2Array()
		_uniform = when
		return -1
	var minutes := float(when)
	if climate_seed < 0:
		_field_w = PackedVector2Array()
		_field_c = PackedVector2Array()
		_uniform = Sailing.wind_at(0, minutes)
		return -2
	var bucket := int(floor(minutes / BUCKET))
	var field := _grid(climate_seed, bucket, _grids, _lock)
	_field_w = field[0]
	_field_c = field[1]
	return bucket


## The weather grid of one 3-hour bucket: [winds, currents]. From any thread: `lock` guards `grids`.
static func _grid(seed_: int, bucket: int, grids: Dictionary, lock: Mutex) -> Array:
	lock.lock()
	if not grids.has(bucket):
		if grids.size() >= GRIDS_MAX:
			grids.erase(grids.keys()[0])  # the oldest
		var ws := PackedVector2Array()
		var cs := PackedVector2Array()
		ws.resize(GRID_SIDE * GRID_SIDE)
		cs.resize(GRID_SIDE * GRID_SIDE)
		var t := (bucket + 0.5) * BUCKET
		for y in GRID_SIDE:
			for x in GRID_SIDE:
				var p := Vector2((x + 0.5) * GRID - EXTENT, (y + 0.5) * GRID - EXTENT)
				ws[y * GRID_SIDE + x] = Climate.wind_at(seed_, p, t)
				cs[y * GRID_SIDE + x] = Climate.current_at(seed_, p, t)
		grids[bucket] = [ws, cs]
	var out: Array = grids[bucket]
	lock.unlock()
	return out


func _cellg(p: Vector2) -> int:
	return clampi(int((p.y + EXTENT) / GRID), 0, GRID_SIDE - 1) * GRID_SIDE + clampi(int((p.x + EXTENT) / GRID), 0, GRID_SIDE - 1)


## The wind and the current at p for the call in progress.
func wind_here(p: Vector2) -> Vector2:
	return _field_w[_cellg(p)] if not _field_w.is_empty() else _uniform


func current_here(p: Vector2) -> Vector2:
	return _field_c[_cellg(p)] if not _field_c.is_empty() else Vector2.ZERO


## Cost of a leg in the weather of the call in progress, in "metres at full speed": its length over the speed made good ALONG it
## (sail speed in the wind there, plus the current pushing with or against).
func _cost(a: Vector2, b: Vector2) -> float:
	if a == b:
		return 0.0
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var w := wind_here(mid)
	var share := speed(dir, w)
	if _field_c.is_empty():
		return a.distance_to(b) / share
	var made := share * TOP + current_here(mid).dot(dir)
	return a.distance_to(b) * TOP / maxf(made, MIN_SPEED * TOP * 0.5)


## Share of top speed on this heading in this wind (0 downwind .. 180 straight into it), never below MIN_SPEED.
func speed(dir: Vector2, wind: Vector2) -> float:
	if wind.length() < 0.01:
		return 1.0
	return maxf(Sailing.polar_at(polar, Sailing.wind_angle(dir.normalized(), wind)), MIN_SPEED)


## The way from `from` to `to` in this wind: points to sail through (the first is `from`, the last is `to`). At once:
## a long way can take a noticeable moment, so ships that come into sight use plan_soon.
func plan(from: Vector2, to: Vector2, when: Variant) -> PackedVector2Array:
	var tag := _begin(when)
	var wind := _uniform
	var sector := int(round(fposmod(wind.angle(), TAU) / TAU * 16.0)) % 16 if (tag < 0 and wind.length() > 0.01) else -1
	var s := _cell(from)
	var g := _cell(to)
	var key := Vector4i(s.x * 4096 + s.y, g.x * 4096 + g.y, sector, tag)
	if _cache.has(key):
		var cached: PackedVector2Array = _cache[key].duplicate()
		cached[0] = from
		cached[cached.size() - 1] = to
		return cached
	if tag < 0:
		_uniform = Vector2.from_angle(sector / 16.0 * TAU) * wind.length() if sector >= 0 else Vector2.ZERO  # the sector's wind: same route for the whole sector
	var pts: PackedVector2Array = _bridge.Plan(from, to, _field_w, _field_c, GRID_SIDE, GRID, Climate.MAX_CURRENT, _uniform)
	if _cache.size() > 400:
		_cache.clear()
	_cache[key] = pts.duplicate()
	return pts


## The way and its timing, [points, timing()[0]], worked out on a worker thread: [] = not ready yet, ask again later
## (2026-12-25: planned on the game's own thread, the lanes of a new island froze the game for seconds).
func plan_soon(from: Vector2, to: Vector2, when: Variant) -> Array:
	if when is Vector2 or climate_seed < 0:  # one wind for the whole sea (tests, cheats): at once
		var pts := plan(from, to, when)
		return [pts, timing(pts, when)[0]]
	var bucket := int(floor(float(when) / BUCKET))
	var key := [from, to, bucket]
	if not _soon.has(key):
		if _soon.size() >= SOON_MAX:  # forget the oldest one that is done
			for k: Array in _soon:
				if _soon[k].task == -1:
					_soon.erase(k)
					break
		Climate.wind_at(climate_seed, from, 0.0)  # (these two fill the climate's table of random numbers here, so the
		Climate.current_at(climate_seed, from, 0.0)  # worker threads only ever read it)
		var job := {"from": from, "to": to, "bucket": bucket, "seed": climate_seed, "bridge": _bridge, "grids": _grids, "lock": _lock, "out": []}
		job.task = WorkerThreadPool.add_task(_work.bind(job), false, "sea route")
		_soon[key] = job
	var j: Dictionary = _soon[key]
	if j.task != -1:
		if not WorkerThreadPool.is_task_completed(j.task):
			return []
		WorkerThreadPool.wait_for_task_completion(j.task)
		j.task = -1
	return j.out


## (on a worker thread; static: it touches nothing but its job)
static func _work(job: Dictionary) -> void:
	var field: Array = _grid(job.seed, job.bucket, job.grids, job.lock)
	var pts: PackedVector2Array = job.bridge.Plan(job.from, job.to, field[0], field[1], GRID_SIDE, GRID, Climate.MAX_CURRENT, Vector2.ZERO)
	job.out = [pts, job.bridge.Timing(pts, field[0], field[1], GRID_SIDE, GRID, Climate.MAX_CURRENT, Vector2.ZERO)]


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:  # (every task must be collected)
		for j: Dictionary in _soon.values():
			if j.task != -1:
				WorkerThreadPool.wait_for_task_completion(j.task)


# ---------------------------------------------------------------- following a route

## Lengths of a route's legs as sailing time (cost), and the total: [PackedFloat32Array of cumulative cost, total].
func timing(pts: PackedVector2Array, when: Variant) -> Array:
	_begin(when)
	var acc := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, pts.size()):
		total += _cost(pts[i - 1], pts[i])
		acc.append(total)
	return [acc, total]


## Where along a route a ship is at share `t` (0..1) of its sailing time: {"pos", "dir"}. Slower legs take longer.
static func along(pts: PackedVector2Array, acc: PackedFloat32Array, t: float) -> Dictionary:
	if pts.size() < 2:
		return {"pos": pts[0] if pts.size() > 0 else Vector2.ZERO, "dir": Vector2.UP}
	var want := clampf(t, 0.0, 1.0) * acc[acc.size() - 1]
	for i in range(1, pts.size()):
		if want <= acc[i] or i == pts.size() - 1:
			var span := maxf(acc[i] - acc[i - 1], 0.001)
			var f := clampf((want - acc[i - 1]) / span, 0.0, 1.0)
			var dir := (pts[i] - pts[i - 1]).normalized()
			return {"pos": pts[i - 1].lerp(pts[i], f), "dir": dir if dir != Vector2.ZERO else Vector2.UP}
	return {"pos": pts[-1], "dir": Vector2.UP}
