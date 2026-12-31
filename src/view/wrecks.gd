extends Node3D
## Ships that went down lie where they went down (ADR-023: they were deleted under water). Every sinking leaves a note here (class,
## place, how she lies); where the sea is shallow enough to dive to, her hull is on the floor whenever you are near, and solid.
## Node "Generated/Wrecks", kept in the save.

const ShipModel := preload("res://src/view/ship_model.gd")
const SEA := -0.4
const DEEP := 38.0  ## metres: nobody dives further, so nobody sees more than the water there
const NEAR := 190.0
const MOST := 80  ## the oldest are silted over

var list: Array = []  ## [{kind, long, livery, x, z, yaw, lean, trim, name}]
var _wait := 0.0
var _nodes := {}  ## the note -> her node


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or list.is_empty():
		return
	_wait = 0.8
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	for w: Dictionary in list:
		var near := Vector2(w.x - p.global_position.x, w.z - p.global_position.z).length() < NEAR
		if near and not _nodes.has(w):
			_nodes[w] = _lay(w)
		elif not near and _nodes.has(w):
			if is_instance_valid(_nodes[w]):
				_nodes[w].queue_free()
			_nodes.erase(w)


## How deep the sea is there: a hull goes no further down than that.
static func floor_under(who: Node, x: float, z: float) -> float:
	var gen := who.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		return DEEP * 2.0
	return maxf(SEA - gen.terrain.terrain.height(x, z), 0.0)


## She has gone down there. `ship` still wears her model; `lean`, `trim` = how she came to lie (radians).
func note(ship: Node3D, yaw: float, lean: float, trim: float) -> void:
	var m := ShipModel.model_of(ship)
	if m == null:
		return
	var marine: bool = ship.is_in_group("navy_patrol") or ship.get("entry") is Dictionary and ship.entry.get("kind") == "marine" or str(ship.get("slot")).begins_with("marine_")
	list.append({"kind": str(m.get_meta("kind")), "long": float(m.get_meta("length")), "livery": "navy" if marine else ("merchant" if ship.is_in_group("merchant_ship") else "pirate"),
		"x": ship.global_position.x, "z": ship.global_position.z, "yaw": yaw, "lean": lean, "trim": trim})
	while list.size() > MOST:
		var old: Dictionary = list.pop_front()
		if _nodes.has(old):
			_nodes[old].queue_free()
			_nodes.erase(old)
	_wait = 0.0


func _lay(w: Dictionary) -> Node3D:
	var deep := floor_under(self, w.x, w.z)
	var n := Node3D.new()
	n.name = "OnTheFloor"
	add_child(n)
	if deep > DEEP:
		return n
	var m: Node3D = ShipModel.make(w.kind, w.long, w.livery)
	m.set_process(false)  # (floating.gd: she rides no waves any more)
	n.add_child(m)
	ShipModel.refine(m)
	for s: Node in m.find_children("Sail*", "Node3D", false, false):  # her canvas goes first
		(s as Node3D).visible = hash([w.x, s.name]) % 3 == 0
	n.global_transform = Transform3D(Basis(Vector3.UP, w.yaw) * Basis.from_euler(Vector3(w.trim * 0.35, 0.0, w.lean)), Vector3(w.x, SEA - deep + float(w.long) * 0.05, w.z))
	var body := StaticBody3D.new()
	body.name = "Solid"
	var col := CollisionShape3D.new()
	col.shape = ShipModel.solid(m)
	body.add_child(col)
	n.add_child(body)
	body.transform = m.transform
	return n


func save_state() -> Array:
	return list.duplicate(true)


func load_state(saved: Variant) -> void:
	for n: Variant in _nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	_nodes = {}
	list = []
	for w: Variant in saved if saved is Array else []:
		if w is Dictionary and w.get("kind") is String and ShipModel.CLASSES.has(w.kind) and w.get("livery") in ["navy", "merchant", "pirate"] \
				and ["long", "x", "z", "yaw", "lean", "trim"].all(func(k: String) -> bool: return w.get(k) is float or w.get(k) is int):
			list.append({"kind": w.kind, "livery": w.livery, "long": clampf(float(w.long), 4.0, 90.0), "x": float(w.x), "z": float(w.z), "yaw": float(w.yaw), "lean": clampf(float(w.lean), -1.2, 1.2), "trim": clampf(float(w.trim), -1.0, 1.0)})
			if list.size() >= MOST:
				break
