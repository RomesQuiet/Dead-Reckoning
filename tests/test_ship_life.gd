extends "res://tests/test_base.gd"
## Who is on each boat: real people on every ship near you, carried with her; they fight whoever boards, pirates
## board traders, and climbing or leaping aboard counts as boarding.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _trader(gen: Node, at: Vector3) -> Node3D:
	var m: Node3D = load("res://src/view/merchant_ship.gd").new()
	var home: String = gen.ledger.keys()[1]  # a ship's home is a ledger id
	var minutes: float = root.get_node("World").clock.minutes
	m.ship = {"id": 900, "from": home, "to": home, "good": "grain", "amount": 10.0, "depart": minutes, "arrive": minutes + 100000.0,
		"fx": at.x, "fz": at.z, "tx": at.x + 1.0, "tz": at.z, "robbed": false}
	gen.add_child(m)
	m.global_position = at
	m.hold_still(true)
	return m


func run() -> void:
	# (the town's crowd limit must leave crews alone)
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var life: Node = gen.get_node("ShipLife")
	var naval: Node = root.get_node("Naval")
	player.god = true
	var isl: Dictionary = gen.world.islands[0]
	var sea := Vector3(float(isl.pos[0]) + float(isl.radius) + 900.0, -0.3, float(isl.pos[1]))
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.moored = false
	boat.global_position = sea
	for s in get_nodes_in_group("boardable"):
		s.remove_from_group("boardable")
	var ship := _trader(gen, sea + Vector3(30, 0, 0))
	await wait(90)
	var people: Array = life.aboard(ship)
	check(people.size() >= 2, "a ship near you has her people on deck (%d)" % people.size())
	var names: Array = people.map(func(n: Node) -> String: return n.real_name)
	check(people.all(func(n: Node) -> bool: return n.get_meta("row", -1) >= 0 and n.real_name != "Sailor" and n.global_position.distance_to(ship.global_position) < 20.0 and n.global_position.y > ship.global_position.y), "named people, standing on her %s" % [names])
	ship.global_position += Vector3(0, 0, 6)
	await wait(5)
	check(people.all(func(n: Node) -> bool: return n.global_position.distance_to(ship.global_position) < 20.0), "they sail with her")
	boat.global_position = sea + Vector3(600, 0, 0)
	player.global_position = boat.global_position
	await wait(60)
	check(life.aboard(ship).is_empty(), "far away, they're data again")
	boat.global_position = sea
	boat.global_position = ship.global_position + ship.global_basis.x * 9.0
	player.global_position = boat.global_position
	await wait(90)
	var again: Array = life.aboard(ship).map(func(n: Node) -> String: return n.real_name)
	check(again == names, "the same people next time %s / %s" % [again, names])

	check(naval.in_leap(player) == ship, "close alongside you can leap aboard")
	check(naval.board_by_force(player, ship), "over the rail")
	await wait(10)
	check(not naval.fight.is_empty() and naval.fight.crew.size() >= 2 and naval.fight.crew.all(func(n: Node) -> bool: return n.real_name in names or n.is_in_group("npc")), "her people defend her (%d)" % naval.fight.get("crew", []).size())
	var struck: Array = naval.fight.crew.duplicate()
	for n: Node in naval.fight.crew:
		n.kill("player")
	await wait(30)
	check(naval.fight.is_empty() and struck.all(func(n: Variant) -> bool: return is_instance_valid(n) and n.dead), "all of them dead, the fight is over")

	var prey := _trader(gen, sea + Vector3(0, 0, 60))
	var pirates := _trader(gen, sea + Vector3(25, 0, 60))
	pirates.remove_from_group("merchant_ship")
	pirates.add_to_group("pirate_ship")
	boat.global_position = sea + Vector3(0, 0, 20)
	life._crew(prey)
	life._crew(pirates)
	life.start_raid(pirates, prey)
	await wait(120)
	check(not life.raid.is_empty() and life.raid.raiders.size() >= 2 and life.raid.defenders.size() >= 2, "pirates board a trader: two crews on one deck")
	check(life.raid.raiders.any(func(n: Node) -> bool: return is_instance_valid(n.foe) and n.foe in life.raid.defenders), "and they go for each other")
	for n: Variant in life.raid.get("defenders", []).filter(func(x: Variant) -> bool: return is_instance_valid(x)):
		n.kill("pirates")
	await wait(60)
	check(life.raid.is_empty() and not is_instance_valid(prey), "the pirates win: she is theirs")
	var taken: Array = main.get_tree().get_nodes_in_group("boat").filter(func(b: Node) -> bool: return b.prize and b.captor == pirates)
	check(taken.size() == 1, "and she sails off behind them")

	# pirates come over your own rail
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	await wait(3)
	if player._boat == null:
		player._toggle_boat()
	var foe := _trader(gen, boat.global_position + Vector3(18, 0, 0))
	await wait(60)
	naval._grapple(player, foe, true)
	await wait(40)
	check(not naval.fight.is_empty() and player._boat == null and player.global_position.distance_to(boat.global_position) < 8.0, "you fight them on your own deck")
	check(naval.fight.crew.all(func(n: Node) -> bool: return n.global_position.distance_to(boat.global_position) < 10.0 and n.global_position.y > -0.5), "and they are on it, not in the sea")
	var fell: Node3D = naval.fight.crew[0]
	fell.kill("player")
	for n: Node in naval.fight.crew:
		n.give_up(player)
	await wait(30)
	check(naval.fight.is_empty() and player._boat == null and player.global_position.distance_to(boat.global_position) < 10.0 and player.global_position.y > -0.5, "beaten off, you stand on your own deck: nobody put you at the wheel")
	player._toggle_boat(boat)
	check(player._boat == boat, "and you take her wheel again yourself (E)")
	check(fell.dead and fell.global_position.distance_to(boat.global_position) < 12.0 and boat.souls.any(func(r: Array) -> bool: return r[0] == fell), "the dead one lies on your deck, and goes where you go")
	root.get_node("Errands").bodies.over_the_side(fell, boat, player)
	await wait(120)
	check(not boat.souls.any(func(r: Array) -> bool: return is_same(r[0], fell)) and (not is_instance_valid(fell) or fell.global_position.y < 0.5), "you give them to the sea")

	# up a ship's side from the water
	player._toggle_boat()
	var tall := _trader(gen, boat.global_position + Vector3(60, 0, 0))
	await wait(30)
	player.climb.stop(0.0)
	player.global_position = tall.global_position + tall.global_basis.x * 4.3 + Vector3.DOWN
	player.velocity = Vector3.ZERO
	var toward: Vector3 = -tall.global_basis.x
	player._yaw = atan2(-toward.x, -toward.z)
	player._face(toward, 1.0)
	player.stamina = 100.0
	await wait(20)
	Input.action_press("jump")
	await wait(2)
	Input.action_release("jump")
	check(player.climb.active, "from the water you can catch hold of her side")
	Input.action_press("move_forward")
	for i in 300:
		await wait(1)
		if not naval.fight.is_empty():
			break
	Input.action_release("move_forward")
	check(not naval.fight.is_empty() and naval.fight.ship == tall, "over her rail: that's boarding")

	# she sails on while you fight, and the fight goes with her
	var one: Node3D = naval.fight.crew[0]
	var off: float = one.global_position.distance_to(tall.global_position)
	var on_deck: float = player.global_position.distance_to(tall.global_position)
	tall.ship.fx += 40.0
	tall.ship.tx += 40.0
	await wait(10)
	check(absf(one.global_position.distance_to(tall.global_position) - off) < 3.0 and absf(player.global_position.distance_to(tall.global_position) - on_deck) < 3.0 and not naval.fight.is_empty(), "she moves 40 m and everyone aboard moves with her")
