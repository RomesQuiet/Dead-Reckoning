extends RefCounted
## Where walkers can go, remembered: a grid of CELL-metre cells (the same grid as src/sim/pathing.gd), kept in TILE-metre
## tiles of one byte per cell (UNKNOWN / FREE / SOLID). A cell is asked of the world once (the Callable `probe`, the real
## physics check) and then just read: route plans stop casting rays over streets already known.
## Changes in the world clear only the tiles they touch (forget_area); a tile older than MAX_AGE is asked again anyway
## (a safety net for things that move). Pure logic: no nodes, the caller gives the clock and the probe.
## The store itself is C# (csharp/Sim/WalkGrid.cs, 2026-12-25), so a route search reads it without coming back here.

const CELL := 1.2  ## metres per cell: MUST match Pathing.CELL (A* asks for exactly these cell centres)
const TILE_CELLS := 27  ## cells per tile side (27 x 1.2 = 32.4 m)
const TILE := CELL * TILE_CELLS
const MAX_AGE := 90.0  ## seconds a tile is trusted before it is asked again (each tile gets up to twice this, so they never all expire together)
const UNKNOWN := 0
const FREE := 1
const SOLID := 2
const PROBES_PER_FRAME := 24  ## new cells asked per physics frame, everyone together (each is a ray and a ball: ~0.1 ms)
static var _budget_frame := -1
static var _budget_used := 0

var store: RefCounted = load("res://src/bridge/WalkGridBridge.cs").new()
var asked := 0  ## cells asked of the world (for tests and probes)
var _later := {}  ## cells somebody wanted when this frame's questions were used up (work_off asks them)
var rough := false  ## the search since begin() had to guess somewhere: plan again soon


## The cell index of a ground point (x, z).
static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.y / CELL))


## True when `p` is exactly a cell centre (what A* asks); other points (string pulling) are not stored.
static func on_grid(p: Vector2) -> bool:
	var c := cell_of(p)
	return p == Vector2(c.x * CELL, c.y * CELL)  # (built the way A* builds it: Vector2 holds 32-bit floats)


## Is the cell at `p` solid? Asks `probe` (Callable(Vector2) -> bool) only the first time, or after the tile was forgotten.
func blocked(p: Vector2, now: float, probe: Callable, budgeted := false) -> bool:
	var c := cell_of(p)
	var v: int = store.Get(c.x, c.y, now)
	if v == UNKNOWN:
		if budgeted and not _may_ask():
			_later[c] = true
			rough = true
			store.SetSpent(true)
			return false  # not asked yet: open for now, not stored (work_off asks it in the next frames)
		v = _ask(c, now, probe)
	return v == SOLID


func _ask(c: Vector2i, now: float, probe: Callable) -> int:
	asked += 1
	_budget_used += 1
	var v: int = SOLID if probe.call(Vector2(c.x * CELL, c.y * CELL)) else FREE
	store.Set(c.x, c.y, v, now)
	return v


static func _may_ask() -> bool:
	var frame := Engine.get_physics_frames()  # (2026-12-17 stutter pass: a burst of new routes asked hundreds a frame)
	if frame != _budget_frame:
		_budget_frame = frame
		_budget_used = 0
	return _budget_used < PROBES_PER_FRAME


## Before a search: forget that the last one ran out of questions.
func begin() -> void:
	rough = false
	store.SetSpent(not _may_ask())
	if not _may_ask():
		rough = true


## Somebody walked into something here that the probe had missed (small, or between two cells): solid from now on.
func bumped(p: Vector2, now: float) -> void:
	var c := cell_of(p)
	store.Set(c.x, c.y, SOLID, now)


## Each frame, whoever comes first: ask what the searches had to leave open.
func work_off(now: float, probe: Callable) -> void:
	if _later.is_empty():
		return
	for c: Vector2i in _later.keys():
		if not _may_ask():
			return
		_later.erase(c)
		if store.Get(c.x, c.y, now) == UNKNOWN:
			_ask(c, now, probe)
	if _later.size() > 3000:
		_later.clear()


## Something solid appeared or went within `radius` metres of `center`: forget those tiles (asked again when needed).
func forget_area(center: Vector2, radius: float) -> void:
	store.Forget(center, radius)


func forget_all() -> void:
	store.Clear()
	_later.clear()


func tile_count() -> int:
	return store.Count()
