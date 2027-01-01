extends Node
## Who you meet out at sea (2026-12-28, developer: "improve ship spawn on sea"). In 39 places of 40 on the open water there was
## nobody in sight: every ship keeps to its island, and the sea is 200 km across. So on a voyage, when you have been alone for a
## while, a ship crosses your way: a REAL one (a crew, a Marine unit, a trader of a lane, all with their own names and books,
## ADR-009), of those whose waters are nearest; where she was at that minute you could not know (ADR-013). She comes up over the
## horizon, passes, and goes back to her own business once she is out of sight. Child of OrderShips.

const Order := preload("res://src/sim/order.gd")
const Traffic := preload("res://src/sim/traffic.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const FROM := 1620.0  ## metres off she comes in sight (order.json view.sight is 1700)
const ALONE := [70.0, 150.0]  ## seconds of empty sea before somebody comes
const OFFSHORE := 1100.0  ## metres off every coast before it counts as open sea
const PASS := [130.0, 420.0]  ## how close she comes by
const WAY := 6.0  ## metres a second she makes (a game minute is a second)
const REACH := 60000.0  ## whose home waters are further than this does not come here
const BEGINNER := 5  ## below this level nobody far stronger crosses your way

var on := {}  ## key -> {e, plan, from}: order ships on their way past you
var traders: Array = []  ## tracks lent to the traffic (ambient_ships.gd): [track, the lane's own id]
var _alone := 0.0
var _due := 90.0
var _look := 0.0
var _last := ""  ## not the same one twice running
var _roll := RandomNumberGenerator.new()


func _gen() -> Node:
	return get_parent().get_parent()


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or get_tree().paused:
		return
	_look = 1.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var gen := _gen()
	if p == null or gen == null or gen.get("order") == null or gen.order == null or gen.world.is_empty():
		return
	var here := Vector2(p.global_position.x, p.global_position.z)
	_tidy(here)
	if p._boat == null or p._boat.moored or p._boat.sinking >= 0.0 or p.guide.get("lesson", "") != "" or not open_sea(here) or company(here):
		_alone = maxf(_alone - 0.5, 0.0) if p._boat != null else 0.0
		return
	_alone += 1.0
	if _alone >= _due:
		meet(p, here)


## Off every coast?
func open_sea(here: Vector2) -> bool:
	for isl: Dictionary in _gen().world.islands:
		if here.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) + OFFSHORE:
			return false
	return true


## Is there anybody in sight already?
func company(here: Vector2) -> bool:
	if not on.is_empty() or not traders.is_empty():
		return true
	for h: Node3D in get_tree().get_nodes_in_group("hull"):
		if not h.is_in_group("boat") and here.distance_to(Vector2(h.global_position.x, h.global_position.z)) < 1500.0:
			return true
	return false


## Somebody comes. Returns her name-key ("" = nobody could).
func meet(p: Node3D, here: Vector2) -> String:
	_alone = 0.0
	_due = _roll.randf_range(ALONE[0], ALONE[1])
	var b: Node3D = p._boat
	var bow := Vector2(-b.global_basis.z.x, -b.global_basis.z.z).normalized()
	var line := crossing(here, bow, float(b._speed))
	if line.is_empty():
		return ""
	var kind := _roll.randf()
	var key := ""
	if kind < 0.45:
		key = _trader(here, line)
	if key == "":
		key = _crew("marine" if kind > 0.78 else "pirate", p, here, line)
	if key == "":
		key = _trader(here, line)
	if key != "":
		_last = key
		get_node("/root/SaveGame").say(tr("A sail on the horizon, to the %s!") % tr(WorldGen.compass(line[0] - here)))
	return key


## A line over the sea that passes near you: [from, to]. From somewhere ahead, all of it water. [] = no room here.
func crossing(here: Vector2, bow: Vector2, speed: float) -> Array:
	var router: RefCounted = _gen().router
	for tries in 12:
		var from := here + bow.rotated(_roll.randf_range(-1.1, 1.1)) * FROM
		var meets := here + bow * speed * (FROM / (WAY + maxf(speed, 0.0))) * 0.7  # (about where you will be when she gets there)
		var side := (meets - from).normalized().orthogonal() * _roll.randf_range(PASS[0], PASS[1]) * (1.0 if _roll.randf() < 0.5 else -1.0)
		var way := (meets + side - from).normalized()
		var to := from + way * 5200.0
		var clear := true
		for k in 27:
			if router and not router.is_sea(from + way * 200.0 * k):
				clear = false
				break
		if clear:
			return [from, to]
	return []


func _crew(kind: String, p: Node3D, here: Vector2, line: Array) -> String:
	var gen := _gen()
	var now: float = get_node("/root/World").clock.minutes
	var level: int = preload("res://src/sim/progression.gd").level_for(p.xp)
	var found: Array = []
	for e: Dictionary in gen.order.Drawable(here.x, here.y, REACH, now, 3, -1):
		var key: String = get_parent()._key(e)
		if e.kind != kind or str(e.get("ship", "")) == "" or key == _last or float(get_parent()._lost.get(key, -INF)) > now or e.get("player", false) or get_parent().has_node("OrderShip_" + key):
			continue
		if kind == "marine" and not e.mode in ["patrol", "hunt", "war", "voyage"]:
			continue
		var isl: Dictionary = gen.world.islands[int(e.island)]
		var far := here.distance_to(Vector2(isl.pos[0], isl.pos[1])) / 1000.0
		if level < BEGINNER:
			far += maxf(float(e.power) / maxf(float(p.power()), 1.0) - 3.0, 0.0) * 25.0  # (beginners meet their like)
		found.append([far, key, e])
	if found.is_empty():
		return ""
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var pick: Array = found[_roll.randi() % mini(found.size(), 4)]
	var minutes: float = (line[0] as Vector2).distance_to(line[1]) / WAY
	on[pick[1]] = {"e": pick[2], "from": now, "plan": {"kind": "route", "pts": PackedVector2Array(line), "acc": PackedFloat32Array([0.0, (line[0] as Vector2).distance_to(line[1])]), "depart": now, "arrive": now + minutes}}
	return pick[1]


## A trader of the nearest lanes: her own track is lent another line for as long as you can see her.
func _trader(here: Vector2, line: Array) -> String:
	var sea := _gen().get_node_or_null("Traffic")
	if sea == null:
		return ""
	var best := {}
	var near := REACH
	for t: Dictionary in sea._all:
		var far := here.distance_to((t.a + t.b) * 0.5) if t.kind == "lane" else INF
		if far < near and str(t.id) != _last and not sea._gone.has(t.id) and not sea._nodes.has(t.id) and sea._there(t):
			near = far
			best = t
	if best.is_empty():
		return ""
	var lent: Dictionary = best.duplicate()
	var length: float = (line[0] as Vector2).distance_to(line[1])
	var now: float = get_node("/root/World").clock.minutes
	lent.merge({"id": "met_" + str(best.id), "a": line[0], "b": line[1], "route": PackedVector2Array(line), "acc": PackedFloat32Array([0.0, length]), "length": length, "speed": WAY}, true)
	lent.phase = fposmod(-now * WAY / (2.0 * length), 1.0)
	sea._gone[best.id] = true  # (she is not in two places)
	sea._all.append(lent)
	traders.append([lent, best.id])
	return str(best.id)


## Those who have passed go back to their own business.
func _tidy(here: Vector2) -> void:
	var now: float = get_node("/root/World").clock.minutes
	for key: String in on.keys():
		var node := get_parent().get_node_or_null("OrderShip_" + key) as Node3D
		var at: Vector2 = Vector2(node.global_position.x, node.global_position.z) if node else get_parent().place(on[key].plan, now).pos
		if at.distance_to(here) > 1750.0 or now > float(on[key].plan.arrive) or float(get_parent()._lost.get(key, -INF)) > now:
			if node == null or not node.busy():
				on.erase(key)
	var sea := _gen().get_node_or_null("Traffic")
	for r: Array in traders.duplicate():
		var id: String = r[0].id
		var node: Variant = sea._nodes.get(id) if sea else null
		var sunk: bool = sea != null and (sea._gone.has(id) or sea._nodes.has(id) and not is_instance_valid(node))
		var at: Vector2 = Vector2(node.global_position.x, node.global_position.z) if is_instance_valid(node) else Traffic.where(r[0], now, []).pos
		if sea == null or sunk or at.distance_to(here) > 2100.0 and not (is_instance_valid(node) and preload("res://src/view/sight.gd").watched(self, node.global_position)):
			traders.erase(r)
			if sea:
				if is_instance_valid(node):
					node.queue_free()
				sea._nodes.erase(id)
				sea._all.erase(r[0])
				if not sunk:
					sea._gone.erase(r[1])
