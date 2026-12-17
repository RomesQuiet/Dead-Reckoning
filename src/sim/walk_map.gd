extends RefCounted
## Where walkers can go, remembered: a grid of CELL-metre cells (the same grid as src/sim/pathing.gd), kept in TILE-metre
## tiles of one byte per cell (UNKNOWN / FREE / SOLID). A cell is asked of the world once (the Callable `probe`, the real
## physics check) and then just read: route plans stop casting rays over streets already known.
## Changes in the world clear only the tiles they touch (forget_area); a tile older than MAX_AGE is asked again anyway
## (a safety net for things that move). Pure logic: no nodes, the caller gives the clock and the probe.

const CELL := 1.2  ## metres per cell: MUST match Pathing.CELL (A* asks for exactly these cell centres)
const TILE_CELLS := 27  ## cells per tile side (27 x 1.2 = 32.4 m)
const TILE := CELL * TILE_CELLS
const MAX_AGE := 90.0  ## seconds a tile is trusted before it is asked again (each tile gets up to twice this, so they never all expire together)
const MAX_TILES := 4000  ## tiles kept (~2.9 MB); beyond it the store starts over
const UNKNOWN := 0
const FREE := 1
const SOLID := 2
const PROBES_PER_FRAME := 120  ## new cells asked per physics frame, everyone together
static var _budget_frame := -1
static var _budget_used := 0

var _tiles := {}  ## Vector2i tile -> PackedByteArray (TILE_CELLS^2)
var _born := {}  ## Vector2i tile -> seconds when it was started
var asked := 0  ## cells asked of the world (for tests and probes)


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
	var t := Vector2i(floori(float(c.x) / TILE_CELLS), floori(float(c.y) / TILE_CELLS))
	var cells: PackedByteArray
	if _tiles.has(t) and now - float(_born[t]) <= MAX_AGE * (1.0 + float(absi(t.x * 73 + t.y * 151) % 100) / 100.0):
		cells = _tiles[t]
	else:
		if _tiles.size() >= MAX_TILES:
			_tiles.clear()
			_born.clear()
		cells = PackedByteArray()
		cells.resize(TILE_CELLS * TILE_CELLS)
		_tiles[t] = cells
		_born[t] = now
	var i := (c.y - t.y * TILE_CELLS) * TILE_CELLS + (c.x - t.x * TILE_CELLS)
	var v := cells[i]
	if v == UNKNOWN:
		var frame := Engine.get_physics_frames()  # (2026-12-17 stutter pass: a burst of new routes asked hundreds a frame)
		if frame != _budget_frame:
			_budget_frame = frame
			_budget_used = 0
		if budgeted and _budget_used >= PROBES_PER_FRAME:
			return false  # not asked yet: open for now, not stored (asked next frame; a walker who meets a wall re-plans)
		_budget_used += 1
		asked += 1
		v = SOLID if probe.call(Vector2(c.x * CELL, c.y * CELL)) else FREE
		cells[i] = v  # (PackedByteArray is a value in a variable: write it back into the store)
		_tiles[t] = cells
	return v == SOLID


## Something solid appeared or went within `radius` metres of `center`: forget those tiles (asked again when needed).
func forget_area(center: Vector2, radius: float) -> void:
	var lo := Vector2i(floori((center.x - radius - CELL) / TILE), floori((center.y - radius - CELL) / TILE))
	var hi := Vector2i(floori((center.x + radius + CELL) / TILE), floori((center.y + radius + CELL) / TILE))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			_tiles.erase(Vector2i(x, z))
			_born.erase(Vector2i(x, z))


func forget_all() -> void:
	_tiles.clear()
	_born.clear()


func tile_count() -> int:
	return _tiles.size()
