extends RefCounted
## Walking routes like a map app: A* over a grid of cells, with a straight-line shortcut and string pulling.
## Pure logic: the world tells it which points are blocked (a Callable taking a Vector2 on the ground plane).
## Nothing here knows about nodes, so tests can feed it a pretend wall.
## The work runs in C# (csharp/Sim/Pathing.cs via src/bridge/PathingBridge.cs, 2026-12-06: ported line by line, the same
## routes on 300 random worlds, ~4x faster); this file only forwards. Any Callable works (lambdas too: see _Check).

const CELL := 1.2  ## metres per grid cell
const MAX_NODES := 700  ## a search gives up (and returns the way to the closest cell reached) after this many


static var _bridge: RefCounted = null


## Godot's C# can't call GDScript lambdas, only methods on objects: this carries any Callable to C#.
class _Check:
	extends RefCounted
	var fn: Callable

	func check(p: Vector2) -> bool:
		return fn.call(p)


static func _cs(blocked: Callable) -> Array:
	if _bridge == null:
		_bridge = load("res://src/bridge/PathingBridge.cs").new()
	if not blocked.is_custom():
		return [_bridge, blocked]
	var c := _Check.new()
	c.fn = blocked
	return [_bridge, Callable(c, "check"), c]  # (c stays in the array: a Callable doesn't keep its object alive)


## True when a straight walk from a to b crosses no solid cell (the cell centres it passes) and b itself is free.
## (Cell centres: what walkers remember, src/sim/walk_map.gd.)
static func line_clear(a: Vector2, b: Vector2, blocked: Callable) -> bool:
	var cs := _cs(blocked)
	return cs[0].LineClear(a, b, cs[1])


## The same two, reading what is known of the ground from a walk map (src/sim/walk_map.gd) and asking `blocked` only for the rest.
static func line_clear_on(map: RefCounted, a: Vector2, b: Vector2, blocked: Callable, now: float) -> bool:
	var cs := _cs(blocked)
	return map.store.LineClear(a, b, cs[1], now)


static func find_on(map: RefCounted, start: Vector2, goal: Vector2, blocked: Callable, now: float) -> PackedVector2Array:
	var cs := _cs(blocked)
	return PackedVector2Array(map.store.Find(start, goal, cs[1], now))


## Waypoints from `start` to `goal` (without start), around whatever `blocked` says is solid. If the goal itself is
## blocked or unreachable the route ends at the closest point that could be reached. Empty = already there.
static func find(start: Vector2, goal: Vector2, blocked: Callable) -> PackedVector2Array:
	var cs := _cs(blocked)
	return PackedVector2Array(cs[0].Find(start, goal, cs[1]))
