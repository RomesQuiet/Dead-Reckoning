extends Node3D
## The sea's traffic you can see (rules: src/sim/traffic.gd): trading ships between neighbouring islands and fishing
## boats round every coast. Only those within DRAW metres of you exist as nodes; the rest are just numbers.
## They are looks (no cargo, no boarding); the ships you can rob are the shipments drawn by world_gen.gd.

const Traffic := preload("res://src/sim/traffic.gd")
const Assets := preload("res://src/view/assets.gd")
const WATER_Y := -0.3
const DRAW := 1700.0
const GONE := 2000.0

var islands: Array = []
var _all: Array = []
var _nodes := {}  ## id -> Node3D
var _check_left := 0.0


func setup(world_seed: int, isles: Array) -> void:
	islands = isles
	_all = Traffic.make(world_seed, isles)


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or _all.is_empty():
		return
	var now: float = get_node("/root/World").clock.minutes
	var here := Vector2(player.global_position.x, player.global_position.z)
	_check_left -= delta
	var recheck := _check_left <= 0.0
	if recheck:
		_check_left = 0.5
	for t: Dictionary in _all:
		var w := Traffic.where(t, now, islands)
		var node: Node3D = _nodes.get(t.id)
		var d: float = (w.pos as Vector2).distance_to(here)
		if node == null:
			if recheck and d < DRAW:
				node = _spawn(t)
				_nodes[t.id] = node
			else:
				continue
		elif recheck and d > GONE:
			node.queue_free()
			_nodes.erase(t.id)
			continue
		var p := Vector3(w.pos.x, WATER_Y, w.pos.y)
		node.global_position = p
		node.look_at(p + Vector3(w.dir.x, 0.0, w.dir.y), Vector3.UP)


func visible_count() -> int:
	return _nodes.size()


func _spawn(t: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = String(t.id)
	add_child(n)
	var slot := "boat_fishing" if t.kind == "fish" else ("boat_viking" if float(t.size) > 0.75 else "ship_merchant")
	var seed := int(float(t.size) * 1000.0)
	if Assets.dress(n, slot, seed) == null:  # no model: a plain hull so there is still something to see
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(3.0, 1.2, 9.0) if t.kind == "lane" else Vector3(1.6, 0.8, 4.5)
		mi.mesh = box
		n.add_child(mi)
	return n
