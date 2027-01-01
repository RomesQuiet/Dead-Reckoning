extends RefCounted
## Things you put down (2026-12-30, developer: "dropping items, all of that isn't implemented"). What you drop lies there, really, until
## you pick it up again: player.dropped (saved) is the truth, the nodes are only there while you are near. Static.

const Props := preload("res://src/view/props.gd")
const Weapons := preload("res://src/view/weapons.gd")
const NEAR := 70.0
static var _nodes := {}  ## which one (its number) -> node


## Why you can't put anything down here ("" = you can).
static func refused(p: Node3D) -> String:
	if p._boat != null:
		return "Not at sea: it would be over the side with the next wave."
	if p.swimming or not p.is_on_floor():
		return "Not here: you need ground under your feet."
	return ""


static func drop(p: Node3D, id: String, n: int) -> String:
	var why := refused(p)
	n = mini(n, int(p.bag.get(id, 0)))
	if why != "" or n <= 0:
		return why
	p.bag[id] = int(p.bag[id]) - n
	if int(p.bag[id]) <= 0:
		p.bag.erase(id)
	var ahead: Vector3 = -p.get_node("Model").global_basis.z * 0.9 + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	lay(p, id, n, p.global_position + ahead, p)
	return ""


## `who` (you, or anybody who lets go of what they hold) puts a thing down at `at`: it lies there like what you drop yourself.
static func lay(p: Node3D, id: String, n: int, at: Vector3, who: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(who.global_position + Vector3.UP * 1.2, at + Vector3.UP * 0.6, 1 | 4 | 128)
	if not who.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		at = who.global_position  # (a wall in the way: at their feet)
	var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 3.0, 1 | 4)
	var hit: Dictionary = who.get_world_3d().direct_space_state.intersect_ray(down)
	if not hit.is_empty():
		at = hit.position
	left(p, id, n, at, "player" if who == p else str(who.get("id")))
	preload("res://src/view/sfx.gd").play(who, "step_wood", -2.0, 1.2)
	return true


## It lies there from now on. by: who let go of it ("" = nobody knows).
static func left(p: Node3D, id: String, n: int, at: Vector3, by := "") -> void:
	p.drops_made += 1
	p.dropped.append({"no": p.drops_made, "id": id, "n": n, "x": at.x, "y": at.y, "z": at.z, "by": by, "t": p.get_node("/root/World").clock.minutes})
	tick(p)


## It lies elsewhere now: shown there.
static func moved(p: Node3D, no: int) -> void:
	if is_instance_valid(_nodes.get(no)):
		_nodes[no].free()
	_nodes.erase(no)
	tick(p)


## Somebody picks it up (chore.gd): what it was ({} = it is gone already).
static func taken(p: Node3D, no: int) -> Dictionary:
	for d: Dictionary in p.dropped if p else []:
		if int(d.no) == no:
			p.dropped.erase(d)
			tick(p)
			return d
	return {}


## The node it is while you are near (null = not built).
static func node_of(no: int) -> Node3D:
	return _nodes[no] if _nodes.has(no) and is_instance_valid(_nodes[no]) else null


## Once a second: what lies near you is there to be seen, the rest is only in the books.
static func tick(p: Node3D) -> void:
	var gen := p.get_tree().get_first_node_in_group("world_gen")
	if gen == null:
		return
	var there := {}
	for d: Dictionary in p.dropped:
		there[int(d.no)] = true
		var at := Vector3(d.x, d.y, d.z)
		var near: bool = at.distance_to(p.global_position) < NEAR
		var had: bool = is_instance_valid(_nodes.get(int(d.no)))
		if near and not had:
			_nodes[int(d.no)] = _make(gen, d, at)
		elif had and not near:
			_nodes[int(d.no)].queue_free()
			_nodes.erase(int(d.no))
	for no: int in _nodes.keys():
		if not there.has(no):
			if is_instance_valid(_nodes[no]):
				_nodes[no].queue_free()
			_nodes.erase(no)


static func _make(gen: Node, d: Dictionary, at: Vector3) -> Node3D:
	var it: Dictionary = gen.get_node("/root/Errands").items.items.get(d.id, {})
	var node := Node3D.new()
	node.name = "Dropped"
	var thing := Node3D.new()
	if it.get("kind", "") in ["weapon", "gun", "thrown"]:
		Weapons.fill(thing, str(it.get("look", "")))
		thing.rotation = Vector3(PI / 2.0, 0, 0)  # (flat on the ground)
		thing.position.y = 0.04
	else:
		var bag: Node3D = Props.goods("sack" if it.get("kind", "") != "food" else "basket")
		bag.scale *= 0.34
		thing.add_child(bag)
	node.add_child(thing)
	node.add_to_group("interactable")
	node.set_meta("kind", "dropped")
	node.set_meta("no", int(d.no))
	node.set_meta("title", "%s%s" % [str(it.get("name", d.id)), " x%d" % int(d.n) if int(d.n) > 1 else ""])
	gen.add_child(node, true)
	node.global_position = at
	node.rotation.y = float(posmod(int(d.no) * 97, 628)) / 100.0
	return node


## E on it: back into your bag.
static func pick(p: Node3D, node: Node3D) -> void:
	for d: Dictionary in p.dropped:
		if int(d.no) == int(node.get_meta("no")):
			p.bag[d.id] = int(p.bag.get(d.id, 0)) + int(d.n)
			p.dropped.erase(d)
			p.get_node("/root/SaveGame").say(p.tr("Picked up: %s.") % p.tr(str(node.get_meta("title"))))
			break
	tick(p)


static func clean(data: Variant) -> Array:
	return data.filter(func(d: Variant) -> bool: return d is Dictionary and d.get("id") is String and ["no", "n", "x", "y", "z"].all(func(k: String) -> bool: return d.get(k) is float or d.get(k) is int) and int(d.n) > 0) if data is Array else []
