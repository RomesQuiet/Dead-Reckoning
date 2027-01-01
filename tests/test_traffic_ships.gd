extends "res://tests/test_base.gd"
## The sea's traffic is part of the game, not scenery: a trading ship of a lane can be shot, boarded and robbed like any
## merchant, it freezes while held, and your boat cannot sail through it (nor through a fishing boat).
const TrafficMerchant := preload("res://src/view/traffic_merchant.gd")
const TrafficBoat := preload("res://src/view/traffic_boat.gd")


func _track(at: Vector2, size := 0.2) -> Dictionary:
	return {"id": "t_" + str(at), "kind": "lane", "a": at - Vector2(60, 0), "b": at + Vector2(60, 0), "phase": 0.25, "speed": 0.0, "size": size, "from_i": 0, "to_i": 1}


func _ship(at: Vector2, size := 0.2) -> Node3D:
	var s: Node3D = TrafficMerchant.new()
	s.ship = {"id": "t_" + str(at), "from": "x", "to": "y", "good": "timber", "amount": 20.0, "depart": 0.0, "arrive": 1.0, "fx": 0.0, "fz": 0.0, "tx": 0.0, "tz": 0.0, "robbed": false}
	s.track = _track(at, size)
	s.islands = []
	main.add_child(s)
	return s


func run() -> void:
	var s := _ship(Vector2(0, -200))
	await wait(5)
	check(s.is_in_group("hull") and s.is_in_group("boardable") and s.is_in_group("traffic_ship"), "a lane ship is a hull you can shoot and a ship you can board")
	check(absf(s.global_position.x) < 1.0 and absf(s.global_position.z + 200.0) < 1.0, "it sits where its lane says (%.1f, %.1f)" % [s.global_position.x, s.global_position.z])
	check(s.get_node("Solid").collision_layer & 1 == 1, "it is solid (world layer)")
	check(s.can_board() and s.crew_size() >= 1 and s.prize_value() >= 0.0, "boarding rules answer (crew %d)" % s.crew_size())
	var before := s.global_position
	s.hold_still(true)
	await wait(5)
	s.hold_still(false)
	check(s.global_position.distance_to(before) < 0.5, "held still, it stays where it was")
	s.hit(30, false)
	s.hit(40, false)
	await wait(3)
	check(not is_instance_valid(s) or s.is_queued_for_deletion(), "enough cannon hits sink it")

	# Weak merchants, hard warships: hulls by size, crews small, and a shot ship runs away from you.
	var small := _ship(Vector2(100, -300), 0.0)
	var big := _ship(Vector2(-100, -300), 1.0)
	await wait(3)
	var pirate_hull: float = preload("res://src/view/pirate_ship.gd").HULL
	check(small.hull < big.hull and big.hull < pirate_hull * 0.8, "a small trader is weaker than a big one, and both far weaker than a pirate ship (%d / %d / %d)" % [small.hull, big.hull, pirate_hull])
	check(small.crew_size() == 1 and big.crew_size() <= 3, "merchant crews are small (%d, %d)" % [small.crew_size(), big.crew_size()])
	check(not small.has_method("fire") and not big.has_method("fire"), "merchants have no guns")
	player.global_position = Vector3(100, 0.5, -280)
	var gap0 := Vector2(small.global_position.x - player.global_position.x, small.global_position.z - player.global_position.z).length()
	small.hit(2, true)
	await wait(420)  # (she has to come about and gather way first)
	var gap1 := Vector2(small.global_position.x - player.global_position.x, small.global_position.z - player.global_position.z).length()
	check(gap1 > gap0 + 12.0, "a ship you shot at runs away from you (%.0f m -> %.0f m)" % [gap0, gap1])
	check(absf(big.global_position.x + 100.0) < 0.5 and absf(big.global_position.z + 300.0) < 0.5, "an untouched ship stays on its lane (%.1f, %.1f)" % [big.global_position.x, big.global_position.z])
	small.queue_free()
	big.queue_free()

	# Your boat cannot sail through a trading ship.
	var wall := _ship(Vector2(0, -62))
	var boat: Node3D = get_nodes_in_group("boat")[0]
	boat.global_position = Vector3(0, boat.global_position.y, -33)
	boat.rotation = Vector3.ZERO
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	await wait(5)
	player._toggle_boat()
	await wait(5)
	boat.cheat_speed = 4.0
	boat._speed = 9.0
	Input.action_press("move_forward")
	var closest := 999.0
	for i in 400:
		await wait(1)
		if absf(boat.global_position.x - wall.global_position.x) < 4.5:  # (she may be shoved off and go round her: 2026-12-27)
			closest = minf(closest, boat.global_position.z - wall.global_position.z)
	Input.action_release("move_forward")
	check(closest > 5.0, "the boat stops at the ship instead of sailing through it (closest %.1f m between middles)" % closest)
	check(boat.hull < 100.0, "and the crash costs hull (%d left)" % int(boat.hull))
	# (2026-12-17, developer: "when my ship goes through another ship everything just gets out of place")
	print("AFTER CRASH: player %s boat %s player-boat %.1f m, boat rot %s, wall %s, on boat %s" % [player.global_position, boat.global_position,
		player.global_position.distance_to(boat.global_position), boat.rotation, wall.global_position, player._boat == boat])
	check(player._boat == boat and player.global_position.distance_to(boat.global_position) < 5.0 and absf(boat.rotation.x) + absf(boat.rotation.z) < 0.05,
		"after the crash you are still at your helm and the boat is level")
	player._toggle_boat()

	# A fishing boat is solid and sinks under fire.
	var f: Node3D = TrafficBoat.new()
	f.track = {"id": "f1", "kind": "fish", "c": Vector2(0, -400), "r": 100.0, "phase": 0.0, "speed": 0.0, "dir": 1.0, "size": 0.3}
	f.islands = []
	main.add_child(f)
	await wait(3)
	check(f.is_in_group("hull") and f.get_node("Solid").collision_layer & 1 == 1, "a fishing boat is a hull and solid")
	f.hit(30, true)
	await wait(3)
	check(not is_instance_valid(f) or f.is_queued_for_deletion(), "and it sinks when shot")

	# A fishing boat has a tiny crew (ADR-005): cripple it, board it, its skipper fights first; the catch is yours.
	wall.queue_free()  # (it is alongside your boat too)
	var g: Node3D = TrafficBoat.new()
	var gen: Node = main.get_node("Generated")
	var Books: GDScript = load("res://src/sim/books.gd")
	var home := -1  # (an island with people and a purse: the catch and the coins aboard are theirs)
	for i in gen.world.islands.size():
		if home < 0 and Books.purse(root.get_node("Errands")._region_named(gen.world.islands[i].name)) > 20000.0:
			home = i
	g.track = {"id": "f2", "kind": "fish", "c": Vector2(0, -400), "r": 100.0, "phase": 0.0, "speed": 0.0, "dir": 1.0, "size": 0.3, "island": home}
	g.islands = gen.world.islands
	main.add_child(g)
	load("res://src/view/assets.gd").dress(g, "boat_fishing", 300)  # (as ambient_ships.gd does)
	await wait(3)
	check(g.is_in_group("boardable") and not g.can_board() and g.crew_size() >= 1 and g.crew_size() <= 2, "a fishing boat: a skipper and at most one hand (%d)" % g.crew_size())
	g.hit(16, true)
	await wait(2)
	check(g.disabled() and g.can_board(), "crippled, it can be boarded")
	var boat2: Node3D = get_nodes_in_group("boat")[0]
	player.global_position = boat2.global_position + Vector3(2.0, 1.0, 0)
	await wait(3)
	if player._boat == null:
		player._toggle_boat()
	await wait(3)
	g.global_position = boat2.global_position + Vector3(8, 0, 0)
	var naval: Node = root.get_node("Naval")
	var coins0: int = player.coins
	var region: Dictionary = root.get_node("Errands")._region_named(gen.world.islands[home].name)
	var purse: float = Books.purse(region)
	check(naval.board(player) and naval.fight.crew.size() == g.crew_size() and String(naval.fight.crew[0].display_name).begins_with("Skipper"), "you board it: %s and crew" % (naval.fight.crew[0].display_name if not naval.fight.is_empty() else "nobody"))
	for n: Node in naval.fight.get("crew", []):
		n.take_hit(99999, player.global_position, 0.0, "player")
	await wait(10)
	check(naval.fight.is_empty() and player.coins > coins0 and absf(purse - Books.purse(region) - (player.coins - coins0)) < 1.0, "beaten: their catch and purse are yours (+%d coins), and their island has that much less" % (player.coins - coins0))
	check(not is_instance_valid(g) and get_nodes_in_group("boat").any(func(b: Node3D) -> bool: return b.prize and b.global_position.distance_to(boat2.global_position) < 20.0), "the boat herself is still there, a prize with nobody at her helm")

	# A drawn ship that is gone (sunk, robbed) is noted once and the rest of the traffic goes on (2026-12-25: a script error
	# every frame, and every ship after it in the list was never looked at again).
	var sea: Node = main.get_node("Generated/Traffic")
	sea.set_physics_process(false)
	var a: Dictionary = sea._all[0]
	var b: Dictionary = sea._all[1]
	for t: Dictionary in [a, b]:
		if not sea._nodes.has(t.id):
			sea._nodes[t.id] = sea._spawn(t)
	await wait(1)
	sea._nodes[a.id].free()
	sea._nodes[b.id].global_position = player.global_position + Vector3(90000, 0, 0)  # far away: the next check lets it go
	sea._check_left = 0.0
	sea._physics_process(0.5)  # (a whole round: each ship is looked at twice a second)
	check(sea._gone.has(a.id) and not sea._nodes.has(a.id), "a sunk ship is struck off the list")
	check(not sea._nodes.has(b.id), "and the ship after it is still looked after")

	# A ship that comes into sight never makes the game wait for its route: the way is worked out on a worker thread.
	var router: RefCounted = main.get_node("Generated").router
	var t0 := Time.get_ticks_usec()
	var way: Array = router.plan_soon(Vector2(-60000, -60000), Vector2(60000, 60000), 99999.0)
	var asked := (Time.get_ticks_usec() - t0) / 1000.0
	check(way.is_empty() and asked < 20.0, "asking for a long route answers at once: not ready (%.1f ms)" % asked)
	for i in 1200:
		await process_frame
		way = router.plan_soon(Vector2(-60000, -60000), Vector2(60000, 60000), 99999.0)
		if not way.is_empty():
			break
	check(way.size() == 2 and way[0] == router.plan(Vector2(-60000, -60000), Vector2(60000, 60000), 99999.0) and way[1].size() == way[0].size(), "and a moment later it is there, the same as one planned at once")
