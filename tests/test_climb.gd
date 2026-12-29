extends "res://tests/test_base.gd"
## Climbing: up a wall and over its top, letting go, kicking off, vaulting, stamina, and roofs you can stand on.


class Hull extends Node3D:
	func hit_radius() -> float:
		return 4.0


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	main.add_child(body)
	body.global_position = at + Vector3(0, size.y / 2.0, 0)
	return body


func _tap(action: String) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)


## Stand the player 0.6 m south of a face at z, looking north at it.
func _stand(at: Vector3) -> void:
	player.climb.stop(0.0)
	player.global_position = at
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	player._face(Vector3.FORWARD, 1.0)
	player.stamina = 100.0
	await wait(20)


func run() -> void:
	await wait(10)
	await remove_npcs([])
	var floor_y := 60.0
	_wall(Vector3(0, floor_y - 1, 200), Vector3(60, 1, 60))
	_wall(Vector3(0, floor_y, 196), Vector3(4, 7, 4))  # a tower: its south face at z = 198
	_wall(Vector3(0, floor_y, 184), Vector3(4, 7, 20))  # a deep top behind it, to walk on
	await wait(5)
	var start := Vector3(0, floor_y + 0.05, 198.7)

	await _stand(start)
	await _tap("jump")
	check(player.climb.active, "jumping at a wall grabs it")
	Input.action_press("move_forward")
	await wait(60)
	check(player.global_position.y > floor_y + 1.2, "holding forward climbs (%.1f m up)" % (player.global_position.y - floor_y))
	check(absf(player.global_position.z - 198.45) < 0.1, "the body hangs just off the face")
	var least := 100.0
	for i in 240:
		await wait(1)
		least = minf(least, player.stamina)
		if not player.climb.active:
			break
	Input.action_release("move_forward")
	await wait(20)
	check(not player.climb.active and player.is_on_floor() and absf(player.global_position.y - floor_y - 7.0) < 0.2, "over the top and standing on it (%.2f)" % (player.global_position.y - floor_y))
	check(least < 95.0, "climbing cost stamina (down to %.0f)" % least)

	await _stand(start)
	await _tap("jump")
	Input.action_press("move_forward")
	await wait(40)
	Input.action_release("move_forward")
	var held := player.global_position.y
	await wait(30)
	check(player.climb.active and absf(player.global_position.y - held) < 0.01, "no key: you hang where you are")
	await _tap("dive")
	await wait(60)
	check(not player.climb.active and player.global_position.y < floor_y + 0.3, "letting go drops you")

	await _stand(start)
	await _tap("jump")
	Input.action_press("move_right")
	await wait(90)
	Input.action_release("move_right")
	check(player.climb.active and player.global_position.x > 2.1 and player.global_position.z < 198.0, "sideways, round the corner (x %.2f z %.2f)" % [player.global_position.x, player.global_position.z])

	await _stand(start)
	await _tap("jump")
	Input.action_press("move_forward")
	await wait(40)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await _tap("jump")
	Input.action_release("move_back")
	await wait(15)
	check(not player.climb.active and player.global_position.z > 199.0, "jump with back kicks off the wall (z %.2f)" % player.global_position.z)

	await _stand(start)
	await _tap("jump")
	player.stamina = 0.2
	await wait(20)
	check(not player.climb.active, "worn out, you fall")

	_wall(Vector3(10, floor_y, 197), Vector3(3, 1.1, 2))  # a low block
	await wait(5)
	await _stand(Vector3(10, floor_y + 0.05, 198.7))
	await _tap("jump")
	await wait(50)
	check(absf(player.global_position.y - floor_y - 1.1) < 0.2, "something low: straight up onto it (%.2f)" % (player.global_position.y - floor_y))

	# a mountainside that leans back (2026-12-29: only upright walls could be climbed): 60 degrees up, flat on top
	var hill := StaticBody3D.new()
	hill.name = "Chunk_test"
	var hc := CollisionShape3D.new()
	var hs := ConvexPolygonShape3D.new()
	hs.points = PackedVector3Array([Vector3(-4, 0, 0), Vector3(4, 0, 0), Vector3(-4, 6, -3.464), Vector3(4, 6, -3.464), Vector3(-4, 0, -14), Vector3(4, 0, -14), Vector3(-4, 6, -14), Vector3(4, 6, -14)])
	hc.shape = hs
	hill.add_child(hc)
	main.add_child(hill)
	hill.global_position = Vector3(-14, floor_y, 198)
	await wait(5)
	await _stand(Vector3(-14, floor_y + 0.05, 198.6))
	await _tap("jump")
	Input.action_press("move_forward")
	await wait(45)
	check(player.climb.active and player._model.rotation.x < -0.35, "a slope of 60 degrees: you hang on it, leaning with the rock (%.0f deg)" % rad_to_deg(-player._model.rotation.x))
	var gap: float = (player.global_position - Vector3(-14, floor_y, 198)).dot(Vector3(0, 0.5, 0.866))
	check(gap > 0.3 and gap < 0.6, "feet off the rock, not in it (%.2f m)" % gap)
	for i in 300:
		await wait(1)
		if not player.climb.active and player.is_on_floor():
			break
	Input.action_release("move_forward")
	await wait(10)
	check(absf(player.global_position.y - floor_y - 6.0) < 0.2 and player._model.rotation.x == 0.0, "and up onto its top, upright again (%.2f)" % (player.global_position.y - floor_y))

	var roofs := 0
	var tried := 0
	for h: Node3D in get_nodes_in_group("building"):
		if not h.has_meta("half"):
			continue
		var half: Vector3 = h.get_meta("half")
		tried += 1
		var q := PhysicsRayQueryParameters3D.create(h.global_position + Vector3(0.3, half.y * 2.0 + 8.0, 0.3), h.global_position + Vector3(0.3, 0.5, 0.3), 1)
		var hit := h.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.position.y > h.global_position.y + half.y * 2.0 - 0.05:
			roofs += 1
	check(tried > 0 and roofs == tried, "every house has a roof you can stand on (%d of %d)" % [roofs, tried])

	# up a ship's mast
	var ship := Hull.new()
	ship.add_to_group("hull")
	var model := Node3D.new()
	model.name = "Model"
	model.set_meta("masts", [[Vector3(0, 0, 0), 8.0]])
	ship.add_child(model)
	main.add_child(ship)
	ship.global_position = Vector3(20, floor_y, 210)
	_wall(Vector3(20, floor_y - 1, 210), Vector3(8, 1, 8))
	await wait(5)
	await _stand(Vector3(20, floor_y + 0.05, 210.8))
	await _tap("jump")
	check(player.climb.up_mast, "jump beside a mast takes you up it")
	Input.action_press("move_forward")
	await wait(120)
	Input.action_release("move_forward")
	check(player.global_position.y > floor_y + 3.5, "forward climbs the rigging (%.1f m)" % (player.global_position.y - floor_y))
	ship.global_position += Vector3(2, 0, 0)
	await wait(3)
	check(absf(player.global_position.x - 22.0) < 0.2, "the mast carries you as she moves")
	Input.action_press("dive")
	await wait(90)
	Input.action_release("dive")
	await wait(20)
	check(not player.climb.up_mast and player.global_position.y < floor_y + 0.5, "slide down to the deck")
