extends "res://tests/test_base.gd"
## Getting on and off boats on their own legs (src/view/transit.gd): nobody pops up anywhere.

const Transit := preload("res://src/view/transit.gd")


func run() -> void:
	Transit.animate = true
	var npc: CharacterBody3D = get_nodes_in_group("npc")[0]
	var mate: CharacterBody3D = get_nodes_in_group("npc")[1]
	await remove_npcs([String(npc.name), String(mate.name)])

	npc.global_position = Vector3(0, 0.1, -5)
	npc.set_physics_process(true)
	var ship := Node3D.new()
	main.add_child(ship)
	ship.global_position = Vector3(6, 0, -5)
	var there := [false]
	Transit.go(npc, [Transit.leg(Vector3(6, 1, -5), "jump", ship)], 0.2, func() -> void: there[0] = true)
	await wait(2)
	check(Transit.moving(npc) and npc.global_position.distance_to(Vector3(0, 0.1, -5)) < 0.2 and not npc.is_physics_processing(), "they wait their turn, and don't think on the way")
	var top := 0.0
	var steps := 0
	var biggest := 0.0
	var last := npc.global_position
	while Transit.moving(npc) and steps < 400:
		ship.global_position.z -= 0.02  # she sails on meanwhile
		await physics_frame
		steps += 1
		top = maxf(top, npc.global_position.y)
		biggest = maxf(biggest, npc.global_position.distance_to(last))
		last = npc.global_position
	check(there[0] and npc.global_position.distance_to(ship.global_position + Vector3(0, 1, 0)) < 0.3, "they land on the ship where she is now (%.2f m off)" % npc.global_position.distance_to(ship.global_position + Vector3(0, 1, 0)))
	check(top > 0.9 and biggest < 0.5 and steps > 30, "over on a rope, not a pop and not a flight: %.1f m high, %.2f m a step at most, %d steps" % [top, biggest, steps])
	await wait(2)
	check(npc.is_physics_processing(), "and think again after")

	# Your own boat: aboard with a leap, ashore over the side.
	player.global_position = boat.global_position + Vector3(2.6, 1.0, 0)
	await wait(2)
	player._toggle_boat(boat)
	check(player._boat == null and Transit.moving(player), "you don't pop to the helm: you jump")
	await wait(200)
	check(player._boat == boat and not Transit.moving(player), "and take it when you land")
	player._toggle_boat()
	var mid := player.global_position
	await wait(90)
	check(player._boat == null and mid.distance_to(player.global_position) > 0.8, "ashore the same way")
	# Pirates over your rail: the fight waits for them to get there.
	var naval: Node = root.get_node("Naval")
	var gen: Node = main.get_node("Generated")
	player._toggle_boat(boat)
	await wait(300)
	var foe: Node3D = load("res://src/view/merchant_ship.gd").new()
	var home: String = gen.ledger.keys()[1]
	var minutes: float = root.get_node("World").clock.minutes
	var at: Vector3 = boat.global_position + Vector3(14, 0, 0)
	foe.ship = {"id": 901, "from": home, "to": home, "good": "grain", "amount": 10.0, "depart": minutes, "arrive": minutes + 100000.0, "fx": at.x, "fz": at.z, "tx": at.x, "tz": at.z + 1.0, "robbed": false}
	gen.add_child(foe)
	foe.global_position = at
	foe.hold_still(true)
	await wait(90)
	player.god = true
	naval._grapple(player, foe, true)
	var far: float = naval.fight.crew[-1].global_position.distance_to(boat.global_position)
	await wait(int(naval.YIELD_AFTER * 60.0) + 180)
	var over: bool = not naval.fight.is_empty() and naval.fight.crew.all(func(n: Node) -> bool: return not Transit.moving(n) and n.global_position.distance_to(boat.global_position) < 9.0)
	check(over and far > 5.0, "they come across from %.0f m off and then fight on your deck" % far)
	if not naval.fight.is_empty():
		for n: Node in naval.fight.crew:
			n.knocked_out = true
		await wait(90)
	Transit.animate = true
	var doomed := Node3D.new()
	main.add_child(doomed)
	var stood := mate.global_position
	Transit.go(mate, [Transit.leg(Vector3(3, 1, -5), "jump", doomed)])
	doomed.free()
	await wait(5)
	check(not Transit.moving(mate) and mate.global_position.distance_to(stood) < 1.0, "the ship they made for is gone: they stop where they are")
	Transit.animate = false

	Transit.go(mate, [Transit.leg(Vector3(1, 1, 1), "walk")])
	check(not Transit.moving(mate) and mate.global_position.distance_to(Vector3(1, 1, 1)) < 0.05, "where nobody looks it is over at once")
