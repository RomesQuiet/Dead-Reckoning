extends RefCounted
## Whose ship is whose (ADR-023, law 3): every ship is a boat.gd of her own that lies or sails somewhere. ONE of them is your own ship
## (`prize` false, named "Boat", or none at all); the others you took, bought before or were given (`prize` true, with `kept` = her
## fittings and paint). Making another one your own changes papers, never hulls or places. A ship that goes down is lost.
## Ships that are bought, built or given lie at a dock or are sailed there by somebody.

const Order := preload("res://src/sim/order.gd")
const ShipStyle := preload("res://src/sim/ship_style.gd")
const Sight := preload("res://src/view/sight.gd")
const Transit := preload("res://src/view/transit.gd")


static func own(tree: SceneTree) -> Node3D:
	for b: Node3D in tree.get_nodes_in_group("boat"):
		if not b.prize and not b.is_queued_for_deletion():
			return b
	return null


static func _world(tree: SceneTree) -> Node:
	var gen := tree.get_first_node_in_group("world_gen")
	return gen.get_parent() if gen else tree.root


## A new hull on the water (the caller has taken her out of the books): nobody's papers yet.
static func make(tree: SceneTree, cls: String, slot := "", called := "Ship") -> Node3D:
	var boat: Node3D = load("res://src/view/boat/boat.tscn").instantiate()
	var home := _world(tree)
	var k := 1
	while home.has_node("%s%d" % [called, k]):
		k += 1
	boat.name = "%s%d" % [called, k]
	boat.prize = true
	boat.slot = slot if slot != "" else slot_of(cls)
	boat.position.y = -0.3
	home.add_child(boat)
	boat.apply_class(cls, {})
	return boat


static func slot_of(cls: String) -> String:
	return "boat_player" if cls == "boat" else "pirate_" + cls


## Hers are the papers now: class, fittings, name and paint on the player are this ship's. Your old one stays where she is, as she is.
static func make_own(p: Node3D, boat: Node3D) -> void:
	var mine := own(p.get_tree())
	if mine == boat:
		return
	var called := String(boat.name)
	if mine:
		mine.kept = {"upgrades": p.upgrades.duplicate(), "look": p.ship_look.duplicate(true)}
		mine.prize = true
		if mine.slot == "":
			mine.slot = slot_of(p.ship_class)
	var look: Dictionary = p.ship_look.duplicate(true) if mine else ShipStyle.fresh()
	look.name = ""  # (the name stays with the ship that had it)
	p.ship_class = boat.ship_class
	p.upgrades = boat.kept.get("upgrades", {}).duplicate()
	p.ship_look = ShipStyle.clean(boat.kept.get("look", look))
	boat.kept = {}
	boat.prize = false
	boat.gift = false
	boat.name = "Papers"
	if mine:
		mine.name = called
	boat.name = "Boat"
	boat.apply_class(p.ship_class, p.upgrades, p.ship_style())


## Your own ship is gone: until you have another there is none.
static func lost(p: Node3D) -> void:
	p.ship_class = "boat"  # (what the lists of ships for sale start from; own() says whether there is one)
	p.upgrades = {}
	p.ship_look = ShipStyle.fresh()


## Where a ship lies alongside a dock, on the side she is on: {pos, yaw (the nearer way round), sea (true = that is bow to the open
## sea), side: away from the planks, step: where you step onto them}.
static func berth_at(boat: Node3D, dock: Node3D) -> Dictionary:
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var here := Vector3(boat.global_position.x, 0, boat.global_position.z)
	var on_line := Geometry3D.get_closest_point_to_segment(here, a, b)
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized()
	if (here - on_line).dot(side) < 0.0:
		side = -side
	var yaw := atan2(-along.x, -along.z)
	var sea := (-boat.global_basis.z).dot(along) >= 0.0
	var hull := maxf(2.8, float(Order.ship(boat.ship_class).length) * 0.25)
	return {"pos": on_line + side * (float(dock.get_meta("width")) / 2.0 + hull / 2.0 + 0.4), "yaw": yaw if sea else yaw + PI, "to_sea": yaw, "sea": sea, "side": side, "step": on_line + Vector3.UP}


## Somebody of that island sails her in from out of sight to the dock, ties her up and goes home. Where nobody looks (headless) she lies
## there at once. `where` = the island's name, for who is at her helm. Returns whether she is on her way (false: she lies there now).
static func bring(p: Node3D, boat: Node3D, dock: Node3D, where: String) -> bool:
	var end: Vector3 = dock.get_meta("to")
	var at := Vector2(end.x, end.z)
	var gone := Sight.off_stage(p, at, 160.0, 900.0) if Transit.shown() else Vector2.INF
	if not Transit.shown() or gone == Vector2.INF or not Sight.watched(p, end):
		return false  # (no eyes on that dock: she lies there already)
	boat.global_position = Vector3(gone.x, boat.global_position.y, gone.y)
	var to := at - gone
	boat.rotation.y = atan2(-to.x, -to.y)
	boat.moored = false
	boat.reset_physics_interpolation()
	var who := sailor(p.get_tree(), where, boat.global_position)
	boat.put_at_helm(who, dock)
	return true


## A real person of that island who can sail (or, where nobody is left, a hand signed on for the trip).
static func sailor(tree: SceneTree, island: String, at: Vector3) -> Node3D:
	var gen := tree.get_first_node_in_group("world_gen")
	if gen and gen.population and not gen.population.Busy:
		for row: int in gen.population.Pick(island, 12, hash([island, int(at.x), "helm"])):
			if not gen._bg.has(row):
				var n: Node3D = gen._spawn(row, at)
				if n:
					return n
	return tree.root.get_node("Naval").hand(200 + tree.get_nodes_in_group("npc").size(), at)


## Your ships that lie or drift somewhere and nobody else has (your own one with them).
static func yours(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("boat").filter(func(b: Node3D) -> bool:
		return b.sinking < 0.0 and b.captor == null and b.ferry == "" and not b.is_queued_for_deletion())


## Somebody without a ship is never stuck: an island lends one of its own small boats (or, if it has none left, the nearest that has).
## Returns the index of the island she comes from, -1 = there is no small boat left in the world.
static func lender(p: Node3D, at: Vector3) -> int:
	var gen := p.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("order") == null:
		return -1
	var best := -1
	var near := INF
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		var d := Vector2(isl.pos[0] - at.x, isl.pos[1] - at.z).length()
		if d < near and float(gen.order.Haven(i).get("fishers", 0.0)) >= 1.0:
			near = d
			best = i
	return best
