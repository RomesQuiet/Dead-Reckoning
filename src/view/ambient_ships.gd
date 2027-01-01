extends Node3D
## The sea's traffic you can see (rules: src/sim/traffic.gd): trading ships between neighbouring islands and fishing
## boats round every coast. Only those within DRAW metres of you exist as nodes; the rest are just numbers.
## They are looks (no cargo, no boarding); the ships you can rob are the shipments drawn by world_gen.gd.

const Traffic := preload("res://src/sim/traffic.gd")
const Assets := preload("res://src/view/assets.gd")
const TrafficMerchant := preload("res://src/view/traffic_merchant.gd")
const TrafficBoat := preload("res://src/view/traffic_boat.gd")
const GOODS := ["timber", "iron", "cloth"]
const WATER_Y := -0.3
const Sight := preload("res://src/view/sight.gd")
var _arrived := false
const DRAW := 1700.0
const GONE := 2000.0

var islands: Array = []
var _all: Array = []
var _nodes := {}  ## id -> Node3D
var _gone := {}  ## ids of ships sunk or robbed this session: they stay gone
var _check_left := 0.0
var _scale := 1.0  ## x DRAW and GONE (Settings "view_distance")


func setup(world_seed: int, isles: Array) -> void:
	islands = isles
	_all = Traffic.make(world_seed, isles)


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or _all.is_empty():
		return
	var now: float = get_node("/root/World").clock.minutes
	var here := Vector2(player.global_position.x, player.global_position.z)
	_check_left -= delta / maxf(Engine.time_scale, 1.0)
	if _check_left <= 0.0:
		_check_left = 0.5
		_arrived = Sight.just_arrived(player.global_position)
		var settings := get_node_or_null("/root/Settings")
		_scale = settings.view_scale() if settings else 1.0  # Settings "view_distance"
	# Every ship twice a second, a few of them each step: all at once was a hitch of several ms.
	_turn += float(_all.size()) * minf(delta / 0.5, 1.0)
	var many := mini(int(_turn), _all.size())
	_turn -= many
	for k in many:
		_next = (_next + 1) % _all.size()
		var t: Dictionary = _all[_next]
		if _gone.has(t.id) or (not _nodes.has(t.id) and not _there(t)):
			continue
		var was: Variant = _nodes.get(t.id)  # (untyped: a freed ship can't go into a typed variable, that was an error a frame)
		if _nodes.has(t.id) and not is_instance_valid(was):  # sunk, or robbed and gone (they free themselves)
			_gone[t.id] = true
			_nodes.erase(t.id)
			continue
		var node: Node3D = was
		if node == null and _surely_far(t, here):
			continue
		var pos: Vector2 = Traffic.where(t, now, islands).pos if node == null else Vector2(node.global_position.x, node.global_position.z)
		var d: float = pos.distance_to(here)
		if node == null:
			if d < DRAW * _scale + 800.0 and t.kind == "lane" and not t.has("route"):
				var gen := get_parent()
				if not Traffic.route_lane(t, gen.get("router") if gen else null, get_node("/root/World").weather_for(now)):
					continue  # (its way is being worked out: it appears at a later check)
			if d < DRAW * _scale and (_arrived or not Sight.watched(self, Vector3(pos.x, 0.0, pos.y))):  # (round a headland, out of the haze, or behind your back: never out of nothing)
				_nodes[t.id] = _spawn(t)
		elif d > GONE * _scale and not _busy(node) and not Sight.watched(self, node.global_position):
			node.queue_free()
			_nodes.erase(t.id)


## Nowhere on its round could it be in sight: no need to work out where it is (most of the sea's boats, most of the time).
func _surely_far(t: Dictionary, here: Vector2) -> bool:
	if t.kind == "fish":
		return here.distance_to(t.c) > float(t.r) + DRAW * _scale + 200.0
	var a: Vector2 = t.a
	var b: Vector2 = t.b
	return here.distance_to((a + b) / 2.0) > a.distance_to(b) * 0.9 + DRAW * _scale + 1500.0


var _havens := {}  ## island -> [share of its fishing boats, of its traders], asked once a game day
var _havens_day := -1


## An island shows its boats in proportion to those it still has (ADR-009): none left = an empty sea off its coast.
func _there(t: Dictionary) -> bool:
	var gen := get_parent()
	if gen == null or gen.get("order") == null:
		return true
	var day := int(get_node("/root/World").clock.minutes / 1440.0)
	if day != _havens_day:
		_havens_day = day
		_havens = {}
		_gone = {}  # (what the yards have built since sails again; what is missing is missing from the count)
	var i := int(t.get("island", t.get("from_i", -1)))
	if not _havens.has(i):
		var h: Dictionary = gen.order.Haven(i)
		_havens[i] = [1.0, 1.0] if h.is_empty() else [float(h.fishers) / maxf(float(h.fishers_full), 1.0), float(h.traders) / maxf(float(h.traders_full), 1.0)]
	return float(int(t.n) + 0.5) / float(t.of) < _havens[i][0 if t.kind == "fish" else 1] * 1.05


var _turn := 0.0
var _next := 0


## Held by a boarding or a fight: it must not vanish just because you drifted away.
func _busy(node: Node3D) -> bool:
	return node.get("_held_at") != null and float(node.get("_held_at")) >= 0.0


func visible_count() -> int:
	return _nodes.size()


func _spawn(t: Dictionary) -> Node3D:
	var n: Node3D
	if t.kind == "lane":
		n = TrafficMerchant.new()
		var h := absi(hash(t.id))
		var from_id: String = str(islands[int(t.from_i)].get("id", "gen_%d" % int(t.from_i)))
		var to_id: String = str(islands[int(t.to_i)].get("id", "gen_%d" % int(t.to_i)))
		n.ship = {"id": String(t.id), "from": from_id, "to": to_id, "good": GOODS[h % GOODS.size()], "amount": float(10 + h / 3 % 30),
			"depart": 0.0, "arrive": 1.0, "fx": 0.0, "fz": 0.0, "tx": 0.0, "tz": 0.0, "robbed": false}
	else:
		n = TrafficBoat.new()
	n.track = t
	n.islands = islands
	n.name = String(t.id)
	add_child(n)
	if t.kind != "lane":  # (the merchant ship dresses itself)
		Assets.dress(n, "boat_fishing", int(float(t.size) * 1000.0))
	return n
