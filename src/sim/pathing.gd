extends RefCounted
## Walking routes like a map app: A* over a grid of cells, with a straight-line shortcut and string pulling.
## Pure logic: the world tells it which points are blocked (a Callable taking a Vector2 on the ground plane).
## Nothing here knows about nodes, so tests can feed it a pretend wall.

const CELL := 1.2  ## metres per grid cell
const MAX_NODES := 700  ## a search gives up (and returns the way to the closest cell reached) after this many


## True when a straight walk from a to b touches nothing blocked (sampled every half cell).
static func line_clear(a: Vector2, b: Vector2, blocked: Callable) -> bool:
	var n := int(ceil(a.distance_to(b) / (CELL * 0.5)))
	var last := Vector2i(roundi(a.x / CELL), roundi(a.y / CELL))
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var c := Vector2i(roundi(p.x / CELL), roundi(p.y / CELL))
		if c == last:
			continue
		last = c
		# The cell's centre, built as A* builds it: walkers remember these (src/sim/walk_map.gd), not points between.
		if blocked.call(Vector2(c.x * CELL, c.y * CELL)):
			return false
	return not blocked.call(b)  # the end as itself too: it may be the real goal, not a cell centre


## Waypoints from `start` to `goal` (without start), around whatever `blocked` says is solid. If the goal itself is
## blocked or unreachable the route ends at the closest point that could be reached. Empty = already there.
static func find(start: Vector2, goal: Vector2, blocked: Callable) -> PackedVector2Array:
	if start.distance_to(goal) < CELL:
		return PackedVector2Array()
	if line_clear(start, goal, blocked):
		return PackedVector2Array([goal])
	var cache := {}
	var is_blocked := func(p: Vector2) -> bool:
		var key := Vector2i(roundi(p.x / CELL), roundi(p.y / CELL))
		if not cache.has(key):
			cache[key] = blocked.call(Vector2(key.x * CELL, key.y * CELL))
		return cache[key]
	var s := Vector2i(roundi(start.x / CELL), roundi(start.y / CELL))
	var g := Vector2i(roundi(goal.x / CELL), roundi(goal.y / CELL))
	var open := [[_h(s, g), 0.0, s]]  # a tiny binary heap of [f, g_cost, cell]
	var came := {s: s}
	var cost := {s: 0.0}
	var best := s
	var best_h := _h(s, g)
	var expanded := 0
	while not open.is_empty() and expanded < MAX_NODES:
		var cur: Array = _pop(open)
		var c: Vector2i = cur[2]
		if cur[1] > float(cost[c]):
			continue
		expanded += 1
		var h := _h(c, g)
		if h < best_h:
			best_h = h
			best = c
		if c == g:
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nb := c + d
			if is_blocked.call(Vector2(nb.x * CELL, nb.y * CELL)):
				continue
			if d.x != 0 and d.y != 0 and (is_blocked.call(Vector2((c.x + d.x) * CELL, c.y * CELL)) or is_blocked.call(Vector2(c.x * CELL, (c.y + d.y) * CELL))):
				continue  # no squeezing diagonally between two wall corners
			var step := float(cost[c]) + (1.414 if d.x != 0 and d.y != 0 else 1.0)
			if not cost.has(nb) or step < float(cost[nb]):
				cost[nb] = step
				came[nb] = c
				_push(open, [step + _h(nb, g), step, nb])
	var cells: Array[Vector2] = []
	var at := best
	while at != s:
		cells.push_front(Vector2(at.x * CELL, at.y * CELL))
		at = came[at]
	if best == g:
		cells[cells.size() - 1] = goal  # the real goal, not the cell centre
	return _pull(start, cells, blocked)


## String pulling: from each anchor jump to the farthest later waypoint that can be walked to in a straight line.
static func _pull(start: Vector2, cells: Array[Vector2], blocked: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	var anchor := start
	var i := 0
	while i < cells.size():
		var far := i
		for j in range(cells.size() - 1, i - 1, -1):
			if line_clear(anchor, cells[j], blocked):
				far = j
				break
		out.append(cells[far])
		anchor = cells[far]
		i = far + 1
	return out


static func _h(a: Vector2i, b: Vector2i) -> float:  ## octile distance
	var dx := absf(a.x - b.x)
	var dy := absf(a.y - b.y)
	return maxf(dx, dy) + 0.414 * minf(dx, dy)


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if heap[p][0] <= heap[i][0]:
			break
		var t = heap[p]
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
			var t = heap[m]
			heap[m] = heap[i]
			heap[i] = t
			i = m
	return top
