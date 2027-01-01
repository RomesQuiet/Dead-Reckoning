extends RefCounted
## What lies hidden in the ground and in old wrecks (ADR-023, laws 0 and 1). gen.hoards [{key, x, y, z, coins, by: the crew that hid it
## (-1 = nobody alive), day, ship: the wreck's name or "", island}], saved: it is there whether you have a map or not. Coins come out of a
## crew's purse, or off the sea floor; a treasure map only says where one of them is. Static.

const Books := preload("res://src/sim/books.gd")
const Save := preload("res://src/sim/save.gd")
const NEAR := 130.0
const GONE := 170.0
const DIG_UP := 12  ## days until a crew comes back for its own
const MOST := 60

static var _nodes := {}  ## key -> chest


static func find(gen: Node, key: String) -> Dictionary:
	for h: Dictionary in gen.hoards:
		if h.key == key:
			return h
	return {}


static func bury(gen: Node, key: String, at: Vector3, coins: int, by := -1, ship := "") -> Dictionary:
	var h := find(gen, key)
	if not h.is_empty():
		return h
	h = {"key": key, "x": at.x, "y": at.y, "z": at.z, "coins": coins, "by": by, "day": gen.get_node("/root/World").clock.day(), "ship": ship, "island": gen.island_near(at)}
	gen.hoards.append(h)
	while gen.hoards.size() > MOST:  # (the oldest: silted over, nobody will find it)
		var old: Dictionary = gen.hoards.pop_front()
		if gen.order:
			gen.order.Sink(float(old.coins))
	return h


## One that somebody has hidden and you have no map of: their own crew's first ({} = none).
static func unknown(gen: Node, p: Node, by := -1) -> Dictionary:
	var had: Array = p.maps.map(func(m: Dictionary) -> String: return str(m.key))
	var free: Array = gen.hoards.filter(func(h: Dictionary) -> bool: return not h.key in had and int(h.coins) > 0)
	if by >= 0:
		free = free.filter(func(h: Dictionary) -> bool: return int(h.by) == by)
	return {} if free.is_empty() else free[posmod(hash([p.maps.size(), gen.get_node("/root/World").clock.day()]), free.size())]


## The chest itself, while you are near.
static func tick(gen: Node, p: Node3D) -> void:
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	if raids == null:
		return
	var me := Vector2(p.global_position.x, p.global_position.z)
	for key: String in _nodes.keys():
		var n: Variant = _nodes[key]
		if not is_instance_valid(n):
			_nodes.erase(key)
		elif Vector2(n.global_position.x, n.global_position.z).distance_to(me) > GONE:
			n.queue_free()
			_nodes.erase(key)
	for h: Dictionary in gen.hoards:
		if not _nodes.has(h.key) and Vector2(h.x, h.z).distance_to(me) < NEAR:
			_nodes[h.key] = raids._chest(Vector3(h.x, h.y, h.z), h.key)


static func node(key: String) -> Node3D:
	return _nodes.get(key) if is_instance_valid(_nodes.get(key)) else null


## Somebody empties it: how much was in it. The open chest stays where it is as long as you are about.
static func take(gen: Node, key: String) -> int:
	var h := find(gen, key)
	gen.hoards.erase(h)
	if node(key):
		_nodes[key].remove_from_group("interactable")
	return int(h.get("coins", 0))


## Once a day: a crew digs up again what it hid some time ago, if you are not about; of a crew that is no more it stays there.
static func morning(gen: Node) -> void:
	var day: int = gen.get_node("/root/World").clock.day()
	var me := gen.get_tree().get_first_node_in_group("player") as Node3D
	for h: Dictionary in gen.hoards.duplicate():
		if int(h.by) < 0 or day - int(h.day) < DIG_UP:
			continue
		if gen.order.CrewInfo(int(h.by)).is_empty():
			h.by = -1
		elif me == null or Vector2(h.x - me.global_position.x, h.z - me.global_position.z).length() > 1500.0:
			gen.order.GivePurse(int(h.by), float(h.coins), "", 0.0)
			gen.hoards.erase(h)


static func coins(gen: Node) -> float:
	return gen.hoards.reduce(func(a: float, h: Dictionary) -> float: return a + float(h.coins), 0.0)


static func forget() -> void:
	for n: Variant in _nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()


static func clean(d: Variant) -> Array:
	var out: Array = []
	for h: Variant in d if d is Array else []:
		if h is Dictionary and h.get("key") is String and ["x", "y", "z", "coins", "by", "day"].all(func(k: String) -> bool: return h.get(k) is float or h.get(k) is int):
			out.append({"key": h.key, "x": float(h.x), "y": float(h.y), "z": float(h.z), "coins": clampi(int(h.coins), 0, 1000000), "by": int(h.by), "day": int(h.day), "ship": str(h.get("ship", "")).left(40), "island": str(h.get("island", ""))})
	return out.slice(0, MOST)
