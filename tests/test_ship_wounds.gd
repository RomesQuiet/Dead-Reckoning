extends "res://tests/test_base.gd"
## Ships feel what hits them (ADR-023, laws 2 and 5): every ship is solid, balls leave holes, take masts and hurt the people on
## deck, water comes in until somebody stops it, and the books remember how she was.

const Force := preload("res://src/view/force.gd")
const Strength := preload("res://src/sim/strength.gd")
const Wounds := preload("res://src/view/ship_wounds.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
var gen: Node
var sea := Vector2.ZERO


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "6")


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 5))


func run() -> void:
	await wait(10)
	gen = get_first_node_in_group("world_gen")
	var start: Dictionary = gen.world.islands[0]
	sea = Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 900.0)
	player.global_position = Vector3(sea.x, 40, sea.y)
	player.god = true
	# the faction's pirate ship has a body at last
	var old: Node3D = load("res://src/view/pirate_ship.gd").new()
	old.home = sea
	gen.add_child(old)
	old.set_physics_process(false)
	old.global_position = Vector3(sea.x + 200, -0.3, sea.y)
	await wait(4)
	check(not _ray(old.global_position + Vector3(30, 1.0, 0), old.global_position + Vector3(0, 1.0, 0)).is_empty(), "a pirate ship is solid from the side")
	var deck: Dictionary = _ray(ShipModel.on_deck(old, 0.6, 0.5) + Vector3.UP * 1.5, ShipModel.on_deck(old, 0.6, 0.5) + Vector3.DOWN * 2.0)
	check(not deck.is_empty() and absf(deck.position.y - ShipModel.on_deck(old, 0.6, 0.5).y) < 0.5, "and has a deck to stand on")
	old.queue_free()
	# a fleet: each ship her own
	var unit: Dictionary = {}
	for id in 200:
		var u: Dictionary = gen.order.UnitInfo(id)
		if not u.is_empty() and int(u.get("hulls", 0)) >= 2:
			unit = u
			break
	check(not unit.is_empty(), "there is a Marine unit with more than one ship")
	var flag: Node3D = load("res://src/view/order_ship.gd").new()
	var e := unit.duplicate()
	e.merge({"kind": "marine", "ship": "frigate", "ships": 3, "escort": "brig", "mode": "patrol", "hull": 0.6}, true)
	flag.entry = e
	flag.key = "test_fleet"
	flag.plan = {"kind": "still", "pos": sea, "dir": Vector2(0, -1)}
	gen.order_view.set_physics_process(false)  # (it clears away ships it did not send)
	gen.add_child(flag)
	flag.set_physics_process(false)
	await wait(4)
	check(absf(flag.hull - flag.max_hull * 0.6) < 1.0, "she is as the books have her: %d of %d" % [int(flag.hull), int(flag.max_hull)])
	var escorts := get_nodes_in_group("escort_ship")
	check(escorts.size() == 2, "two escorts, ships of their own (%d)" % escorts.size())
	var one: Node3D = escorts[0]
	check(not _ray(one.global_position + Vector3(25, 1.0, 0), one.global_position + Vector3(0, 1.0, 0)).is_empty(), "solid too")
	var hulls := int(gen.order.UnitInfo(int(unit.id)).hulls)
	var ball: Node3D = load("res://src/view/cannonball.gd").new()
	ball.damage = 20
	main.add_child(ball)
	ball.global_position = one.global_position + Vector3(25, 1.2, 0)
	ball.velocity = Vector3.LEFT * 45.0
	var had: float = one.hull
	await wait(50)
	check(one.hull < had and flag.hull > flag.max_hull * 0.59, "a ball hits the escort it met, not the flagship")
	one.hit(100000, false)
	await wait(2)
	check(int(gen.order.UnitInfo(int(unit.id)).hulls) == hulls - 1 and int(flag.entry.ships) == 2, "sunk, the fleet has one ship fewer, in the books too")
	# holes, water, masts
	var m := ShipModel.model_of(flag)
	var side: Vector3 = m.global_transform * Vector3(float(m.get_meta("length")) * 0.13, 0.1, 0.0)
	had = flag.hull
	Force.hit(flag, side, Vector3.LEFT, 12.0 * Strength.SHOT_J, "x", "cannon")
	check(absf(had - flag.hull - 12.0) < 1.01, "twelve points of ball are twelve points of hull (%.0f)" % (had - flag.hull))
	var w: Dictionary = Wounds.of(flag)
	check(w.holes.size() == 1 and m.find_children("ShotHole*", "MeshInstance3D", false, false).size() == 1, "the hole is where it went in")
	check(float(w.leak) > 0.0, "under her waterline it lets the sea in")
	had = flag.hull
	for k in 30:
		Wounds.leak(flag, 2.0, 0.0)
	var alone: float = had - flag.hull
	check(alone > 1.0 and float(w.leak) < 0.001, "%d points of water, and no more than one hole can let in" % int(alone))
	Force.hit(flag, side, Vector3.LEFT, 12.0 * Strength.SHOT_J, "x", "cannon")
	had = flag.hull
	for k in 30:
		Wounds.leak(flag, 2.0, 4.0)
	check(had - flag.hull < alone * 0.5, "hands at it stop it sooner (%d, not %d)" % [int(had - flag.hull), int(alone)])
	flag.hull = flag.max_hull
	var before: int = (m.get_meta("masts") as Array).size()
	var foot: Vector3 = m.get_meta("masts")[1][0]
	var shots := 0
	while shots < 12 and Wounds.of(flag).lost.is_empty():
		m = ShipModel.model_of(flag)
		Force.hit(flag, m.global_transform * (foot + Vector3(0, 3.0, 0)), Vector3.LEFT, 15.0 * Strength.SHOT_J, "x", "cannon")
		shots += 1
	m = ShipModel.model_of(flag)
	check(shots in range(1, 9) and (m.get_meta("masts") as Array).size() == before and float(m.get_meta("masts")[1][1]) < 8.0, "a mast shot through goes over the side: a stump is left (%d hits, %.1f m)" % [shots, m.get_meta("masts")[1][1]])
	check(root.get_node("Naval").rigging(flag) < 1.0, "she is slower for it")
	check(get_nodes_in_group("floater").size() >= 2, "and the mast floats beside her")
	await wait(2)
	check(not _ray(flag.global_position + Vector3(30, 1.0, 3), flag.global_position + Vector3(0, 1.0, 3)).is_empty(), "she is still solid")
	flag.hull = flag.max_hull * 0.5
	flag.queue_free()
	await wait(3)
	check(absf(float(gen.order.UnitInfo(int(unit.id)).hull) - 0.5) < 0.02, "the books remember her as you left her")
	# people on deck
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y + 300)
	boat.rotation = Vector3.ZERO
	boat.set_physics_process(false)
	var who: Node3D = get_first_node_in_group("npc")
	who.set_physics_process(false)
	who.visible = true
	who.global_position = boat.global_position + Vector3(0, 0.9, 0)
	await wait(3)
	var hp: int = who.health.current
	ball = load("res://src/view/cannonball.gd").new()
	ball.damage = 12
	main.add_child(ball)
	ball.global_position = boat.global_position + Vector3(14, 1.5, 0)
	ball.velocity = Vector3.LEFT * 45.0
	await wait(40)
	check(not is_instance_valid(who) or who.health.current < hp, "a ball into a boat hurts whoever stands on her")
	# your own: mended with wood, kept in the save
	boat.apply_class("sloop", {})
	boat.hull = float(boat.stats.hull) * 0.5
	m = ShipModel.model_of(boat)
	Force.hit(boat, m.global_transform * Vector3(2.4, 1.2, 1.0), Vector3.LEFT, 8.0 * Strength.SHOT_J, "x", "cannon")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(boat.save_state()))
	check(saved.wounds.holes.size() == 1, "her holes are in the save")
	boat.remove_meta("wounds")
	boat.load_state(saved)
	check(Wounds.of(boat).holes.size() == 1, "and there again when it is loaded")
	var hull: float = boat.hull
	check(boat.mend(5.0) == 0.0 and boat.hull == hull, "no timber, no mending")
	boat.cargo = {"timber": 60}
	check(boat.mend(20.0) > 19.0 and int(boat.cargo.get("timber", 0)) < 60, "with timber she is mended (%d left of 60)" % int(boat.cargo.get("timber", 0)))
	# the yard does it for coins, out of the island's own timber
	var errands: Node = root.get_node("Errands")
	var sign: Node3D = Node3D.new()
	gen.add_child(sign)
	sign.global_position = boat.global_position + Vector3(20, 0, 0)
	var region: Dictionary = errands._region_named(gen.island_near(sign.global_position))
	region.market.timber = 5000.0
	boat.prize = false
	boat.cargo = {}
	player.coins = 1000000
	var deal: Dictionary = errands.mending(sign)
	check(not deal.is_empty() and deal.timber > 0 and deal.price > 0, "a yard names its price (%s)" % str([deal.get("timber"), deal.get("price")]))
	var all: float = gen.all_coins()  # (your own purse is in it)
	errands._mend_her(sign)
	check(boat.hull == float(boat.stats.hull) and not boat.has_meta("wounds"), "and she is whole")
	check(is_equal_approx(float(region.market.timber), 5000.0 - deal.timber) and absf(gen.all_coins() - all) < 1.0, "the timber came from the island, your coins went to it")
	# ramming: both take it
	var quay := gen.get_tree().get_first_node_in_group("dock") as Node3D
	check(quay != null and Force.what(quay, quay.global_position).what == "dock", "a dock is a thing that can be broken")
	var s: float = Force.Strength.ram(10.0, 20.0) * boat.RAM_SHARE
	var v: Dictionary = Force.hit(quay, quay.global_position, Vector3.FORWARD, s, "x", "ram")
	check(v.state == "broken", "a sloop at full speed breaks a stretch of it (%.0f kJ)" % (s / 1000.0))
	gen.breakage.settle()
	check(gen.broken[str(quay.name) if is_instance_valid(quay) else gen.broken.keys()[0]].gaps.size() == 1, "and that is written down")
