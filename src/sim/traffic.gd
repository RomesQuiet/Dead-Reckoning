extends RefCounted
## Ships and boats that sail the sea whether or not you are watching (pure, from the world seed and the clock).
## Lanes: a ship sails back and forth between two neighbouring islands. Fishing boats circle an island's coast.
## Where each one is only depends on the game minute, so every run and every save sees the same traffic.
## (These are looks only: the cargo ships you can board are the shipments in world_gen.gd.)

const SeaRoute := preload("res://src/sim/sea_route.gd")
const SPEED := 5.0  ## metres per game minute of a trading ship (a game minute lasts one real second at normal rate)
const FISH_SPEED := 2.5
const OFFSHORE := 90.0  ## how far from a shore a lane starts/ends
const KEEP_OFF := 70.0  ## ships never come closer to an island's middle than radius + this


## Every boat: {"id", "kind": "lane"|"fish", "a", "b" (lane ends), "c", "r" (circle), "phase" 0..1, "speed", "size": 0..1}.
static func make(world_seed: int, islands: Array) -> Array:
	var out: Array = []
	var seen := {}
	for i in islands.size():
		var ci := _centre(islands[i])
		var near: Array = []
		for j in islands.size():
			if j != i:
				near.append([_centre(islands[j]).distance_to(ci) - float(islands[j].radius), j])
		near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for k in mini(2, near.size()):
			var j: int = near[k][1]
			var key := "%d-%d" % [mini(i, j), maxi(i, j)]
			if seen.has(key):
				continue
			seen[key] = true
			var cj := _centre(islands[j])
			var d := (cj - ci).normalized()
			var a: Vector2 = ci + d * (float(islands[i].radius) + OFFSHORE)
			var b: Vector2 = cj - d * (float(islands[j].radius) + OFFSHORE)
			if a.distance_to(b) < 150.0:
				continue
			var count := 1 + int(absi(hash([world_seed, key])) % 2)
			for n in count:
				var h := absi(hash([world_seed, key, n]))
				out.append({"id": "lane_%s_%d" % [key, n], "kind": "lane", "a": a, "b": b, "from_i": i, "to_i": j, "n": n, "of": count, "phase": float(h % 1000) / 1000.0,
					"speed": SPEED * (0.8 + float(h / 7 % 40) / 100.0), "size": float(h / 13 % 100) / 100.0})
		var boats := 4 if float(islands[i].radius) > 1500.0 else 2  # (how many you may see: ambient_ships.gd draws them while the island has them)
		for n in boats:
			var h := absi(hash([world_seed, "fish", i, n]))
			out.append({"id": "fish_%d_%d" % [i, n], "kind": "fish", "island": i, "c": ci, "n": n, "of": boats, "r": float(islands[i].radius) + 110.0 + 70.0 * (n % 2) + float(h % 60),
				"phase": float(h / 5 % 1000) / 1000.0, "speed": FISH_SPEED, "size": float(h / 11 % 100) / 100.0, "dir": 1.0 if h % 2 == 0 else -1.0})
	return out


## {"pos": Vector2, "dir": Vector2 (the way its bow points)} of one boat at `minutes`.
static func where(t: Dictionary, minutes: float, islands: Array) -> Dictionary:
	var pos := Vector2.ZERO
	var dir := Vector2.UP
	if t.kind == "lane" and t.has("route"):  # (a wind-aware route round the islands: ADR-005; set when it comes near you)
		var L: float = t.length
		var share := fposmod(minutes * float(t.speed) / (2.0 * L) + float(t.phase), 1.0)
		var back := share > 0.5
		var at: Dictionary = SeaRoute.along(t.route, t.acc, 2.0 - 2.0 * share if back else 2.0 * share)
		return {"pos": at.pos, "dir": -at.dir if back else at.dir}
	if t.kind == "lane":
		var a: Vector2 = t.a
		var b: Vector2 = t.b
		var d := a.distance_to(b)
		var s := fposmod(minutes * float(t.speed) + float(t.phase) * 2.0 * d, 2.0 * d)
		var back := s > d
		if back:
			s = 2.0 * d - s
		pos = a.lerp(b, s / d)
		dir = (b - a).normalized() * (-1.0 if back else 1.0)
	else:
		var r: float = t.r
		var ang: float = float(t.phase) * TAU + float(t.dir) * minutes * float(t.speed) / r
		var c: Vector2 = t.c
		pos = c + Vector2.from_angle(ang) * r
		dir = Vector2.from_angle(ang + float(t.dir) * PI * 0.5)
	return {"pos": push_out(pos, islands, t.c if t.kind == "fish" else Vector2.INF), "dir": dir}


## Which way a lane's ship is going and how long she still has on it: {back, left (game minutes)}.
static func leg(t: Dictionary, minutes: float) -> Dictionary:
	var far: float = t.length if t.has("route") else (t.a as Vector2).distance_to(t.b)
	var share := fposmod(minutes * float(t.speed) / (2.0 * far) + float(t.phase), 1.0)
	return {"back": share > 0.5, "left": (1.0 - fposmod(share * 2.0, 1.0)) * far / float(t.speed)}


## Give a lane its sea route (router: sea_route.gd, the wind now): it sails round headlands and tacks upwind
## instead of the straight line. Positions are then measured along the route (same speed, same phase).
## false = the route is still being worked out on a worker thread: ask again later, don't draw the ship yet.
static func route_lane(t: Dictionary, router: RefCounted, wind: Variant) -> bool:
	if t.kind != "lane" or t.has("route") or router == null:
		return true
	var way: Array = router.plan_soon(t.a, t.b, wind)
	if way.is_empty():
		return false
	var pts: PackedVector2Array = way[0]
	var length := 0.0
	for i in range(1, pts.size()):
		length += pts[i - 1].distance_to(pts[i])
	t.route = pts
	t.acc = way[1]
	t.length = maxf(length, 1.0)
	return true


## A point that would be on (or too near) an island is moved out to its limit; `own` = the island a fishing boat circles.
static func push_out(pos: Vector2, islands: Array, own := Vector2.INF) -> Vector2:
	for isl: Dictionary in islands:
		var c := _centre(isl)
		var lim := float(isl.radius) + KEEP_OFF
		if pos.distance_to(c) < lim and c != own:
			pos = c + (pos - c).normalized() * lim
	return pos


## A scared boat runs from the threat: its offset from its lane grows away from it (up to MAX_FLEE metres); when calm it
## drifts back. Returns the new offset.
const MAX_FLEE := 500.0
static func flee_step(offset: Vector2, here: Vector2, threat: Vector2, alarmed: bool, speed: float, delta: float) -> Vector2:
	if alarmed:
		var away := (here - threat).normalized() if here.distance_to(threat) > 0.5 else Vector2.RIGHT
		return (offset + away * speed * delta).limit_length(MAX_FLEE)
	return offset.move_toward(Vector2.ZERO, speed * 0.3 * delta)


static func _centre(isl: Dictionary) -> Vector2:
	return Vector2(isl.pos[0], isl.pos[1])
