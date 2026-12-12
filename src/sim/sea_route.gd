extends RefCounted
## Sea routes like a map app, but for sailing ships (ADR-005): A* over a grid of 320 m sea cells, where a step costs
## its length divided by how fast a ship sails on that heading in this wind (data/boats/sloop.json polar). Straight
## into the wind is nearly impossible, so routes tack (zigzag) upwind and run straight downwind, and go round islands.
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
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2)]

const TOP := 14.0  ## m/s: the top speed the costs are relative to (data/boats/sloop.json max_speed)
const GRID := 4000.0  ## the weather grid (m)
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
	if not _grids.has(bucket):
		if _grids.size() > 3:
			_grids.clear()
		var n := int(ceil(EXTENT * 2.0 / GRID))
		var ws := PackedVector2Array()
		var cs := PackedVector2Array()
		ws.resize(n * n)
		cs.resize(n * n)
		var t := (bucket + 0.5) * BUCKET
		for y in n:
			for x in n:
				var p := Vector2((x + 0.5) * GRID - EXTENT, (y + 0.5) * GRID - EXTENT)
				ws[y * n + x] = Climate.wind_at(climate_seed, p, t)
				cs[y * n + x] = Climate.current_at(climate_seed, p, t)
		_grids[bucket] = [ws, cs]
	_field_w = _grids[bucket][0]
	_field_c = _grids[bucket][1]
	return bucket


func _cellg(p: Vector2) -> int:
	var n := int(ceil(EXTENT * 2.0 / GRID))
	return clampi(int((p.y + EXTENT) / GRID), 0, n - 1) * n + clampi(int((p.x + EXTENT) / GRID), 0, n - 1)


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


## Time cost of sailing a → b (straight) in this wind, in "metres at full speed".
func cost(a: Vector2, b: Vector2, wind: Vector2) -> float:
	return a.distance_to(b) / speed(b - a, wind) if a != b else 0.0  # (one wind, no current: tests)


## True when the straight line a → b crosses no land cell.
func clear(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / (CELL * 0.5)))
	for i in range(1, n):
		if not is_sea(a.lerp(b, float(i) / n)):
			return false
	return true


func _nearest_sea(c: Vector2i) -> Vector2i:
	if land[c.y * size + c.x] == 0:
		return c
	for ring in range(1, 12):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var q := Vector2i(clampi(c.x + dx, 0, size - 1), clampi(c.y + dy, 0, size - 1))
				if land[q.y * size + q.x] == 0:
					return q
	return c


## The way from `from` to `to` in this wind: points to sail through (the first is `from`, the last is `to`).
func plan(from: Vector2, to: Vector2, when: Variant) -> PackedVector2Array:
	var tag := _begin(when)
	var wind := _uniform
	var sector := int(round(fposmod(wind.angle(), TAU) / TAU * 16.0)) % 16 if (tag < 0 and wind.length() > 0.01) else -1
	var s := _nearest_sea(_cell(from))
	var g := _nearest_sea(_cell(to))
	var key := Vector4i(s.x * 4096 + s.y, g.x * 4096 + g.y, sector, tag)
	if _cache.has(key):
		var cached: PackedVector2Array = _cache[key].duplicate()
		cached[0] = from
		cached[cached.size() - 1] = to
		return cached
	if tag < 0:
		_uniform = Vector2.from_angle(sector / 16.0 * TAU) * wind.length() if sector >= 0 else Vector2.ZERO  # the sector's wind: same route for the whole sector
	var w := _uniform
	var cells := _astar(s, g, w)
	var pts := PackedVector2Array([from])
	for i in range(1, cells.size() - 1):
		pts.append(_point(cells[i]))
	pts.append(to)
	pts = _boards(_smooth(pts, w))
	if _cache.size() > 400:
		_cache.clear()
	_cache[key] = pts.duplicate()
	return pts


## Drops corners that a straight leg sails past as fast (never one that saves a tack: that's the wind's doing).
func _smooth(pts: PackedVector2Array, wind: Vector2) -> PackedVector2Array:
	if pts.size() <= 2:
		return pts
	var out := PackedVector2Array([pts[0]])
	var i := 0
	while i < pts.size() - 1:
		var best := i + 1
		var via := _cost(pts[i], pts[i + 1])
		for j in range(i + 2, mini(i + 24, pts.size())):
			via += _cost(pts[j - 1], pts[j])
			if clear(pts[i], pts[j]) and _cost(pts[i], pts[j]) <= via * 1.02:
				best = j
		out.append(pts[best])
		i = best
	return out


## A grid tacks every cell or two; real ships sail long boards. A run of legs on only two headings (at most
## BOARD_RUN metres of way made) becomes two long legs on the same headings: the same time, far fewer tacks.
const BOARD_RUN := 3000.0


func _boards(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() <= 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	var i := 0
	while i < pts.size() - 1:
		var h1 := (pts[i + 1] - pts[i]).normalized()
		var h2 := Vector2.ZERO
		var j := i + 1
		while j + 1 < pts.size():
			var h := (pts[j + 1] - pts[j]).normalized()
			if h.is_equal_approx(h1) or (h2 != Vector2.ZERO and h.is_equal_approx(h2)):
				pass
			elif h2 == Vector2.ZERO:
				h2 = h
			else:
				break
			if pts[i].distance_to(pts[j + 1]) > BOARD_RUN:
				break
			j += 1
		if h2 == Vector2.ZERO or j - i < 3:
			out.append(pts[i + 1])
			i += 1
			continue
		# pts[j] = pts[i] + h1 * a + h2 * b: solve for a, b
		var d := pts[j] - pts[i]
		var det := h1.x * h2.y - h1.y * h2.x
		var corner := pts[i] + h1 * ((d.x * h2.y - d.y * h2.x) / det) if absf(det) > 0.001 else pts[j]
		if absf(det) > 0.001 and clear(pts[i], corner) and clear(corner, pts[j]):
			out.append(corner)
			out.append(pts[j])
		else:
			for k in range(i + 1, j + 1):
				out.append(pts[k])
		i = j
	return out


func _astar(s: Vector2i, g: Vector2i, wind: Vector2) -> Array:
	if s == g:
		return [s, g]
	var cur_max := Climate.MAX_CURRENT / TOP if not _field_c.is_empty() else 0.0  # a current can only help by this much of top speed
	_vmg = PackedFloat32Array()  # best speed made good toward each of 64 directions in this wind (the heuristic)
	for k in 64:
		var toward := Vector2.from_angle(k / 64.0 * TAU)
		var best := MIN_SPEED
		for j in 72:
			var h := Vector2.from_angle(j / 72.0 * TAU)
			best = maxf(best, speed(h, wind) * h.dot(toward))
		_vmg.append(best if _field_w.is_empty() else 1.0 + cur_max)  # (with a weather field the wind differs by place: only "full speed + the best current" is a safe bound)
	var gcost := {s: 0.0}
	var came := {}
	var heap: Array = [[0.0, s]]
	var expanded := 0
	while not heap.is_empty() and expanded < MAX_EXPAND:
		var top: Array = _pop(heap)
		var c: Vector2i = top[1]
		if c == g:
			var path: Array = [g]
			while came.has(path[-1]):
				path.append(came[path[-1]])
			path.reverse()
			return path
		expanded += 1
		var base: float = gcost[c]
		var pc := _point(c)
		for d: Vector2i in DIRS:
			var n := c + d
			if n.x < 0 or n.y < 0 or n.x >= size or n.y >= size or land[n.y * size + n.x] == 1:
				continue
			if absi(d.x) + absi(d.y) == 3 and (land[c.y * size + n.x] == 1 or land[n.y * size + c.x] == 1):
				continue  # a knight's move must not cut a corner of land
			var ng: float = base + _cost(pc, _point(n))
			if ng < gcost.get(n, INF):
				gcost[n] = ng
				came[n] = c
				_push(heap, [ng + _h(n, g), n])
	return [s, g]  # no way found in time: straight (the caller keeps it off land)


var _vmg := PackedFloat32Array()


## Distance over the best speed you can make toward the goal in this wind (tacking included): a tight lower bound.
func _h(a: Vector2i, b: Vector2i) -> float:
	var d := _point(b) - _point(a)
	if d == Vector2.ZERO:
		return 0.0
	var k := int(round(fposmod(d.angle(), TAU) / TAU * 64.0)) % 64
	return d.length() / (_vmg[k] if not _vmg.is_empty() else 1.0) * 1.15  # (x1.15: a little greedy, so the many equal zigzags don't all get tried)


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t: Array = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < heap.size() and heap[l][0] < heap[m][0]:
				m = l
			if r < heap.size() and heap[r][0] < heap[m][0]:
				m = r
			if m == i:
				break
			var t: Array = heap[m]
			heap[m] = heap[i]
			heap[i] = t
			i = m
	return top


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
