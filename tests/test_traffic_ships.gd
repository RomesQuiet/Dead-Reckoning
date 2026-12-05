extends "res://tests/test_base.gd"
## The sea's traffic is part of the game, not scenery: a trading ship of a lane can be shot, boarded and robbed like any
## merchant, it freezes while held, and your boat cannot sail through it (nor through a fishing boat).
const TrafficMerchant := preload("res://src/view/traffic_merchant.gd")
const TrafficBoat := preload("res://src/view/traffic_boat.gd")


func _track(at: Vector2) -> Dictionary:
	return {"id": "t_" + str(at), "kind": "lane", "a": at - Vector2(60, 0), "b": at + Vector2(60, 0), "phase": 0.25, "speed": 0.0, "size": 0.2, "from_i": 0, "to_i": 1}


func _ship(at: Vector2) -> Node3D:
	var s: Node3D = TrafficMerchant.new()
	s.ship = {"id": "t_" + str(at), "from": "x", "to": "y", "good": "timber", "amount": 20.0, "depart": 0.0, "arrive": 1.0, "fx": 0.0, "fz": 0.0, "tx": 0.0, "tz": 0.0, "robbed": false}
	s.track = _track(at)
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
		closest = minf(closest, boat.global_position.z - wall.global_position.z)
	Input.action_release("move_forward")
	check(boat.global_position.z > -62.0 and closest > 5.0, "the boat stops at the ship instead of sailing through it (closest %.1f m between middles)" % closest)
	check(boat.hull < 100.0, "and the crash costs hull (%d left)" % int(boat.hull))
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
