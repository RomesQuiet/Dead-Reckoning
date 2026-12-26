extends "res://tests/test_base.gd"
## How the game answers your hands (2026-12-26): a press a blink too early still counts, a jump just past an edge still
## goes, your eyes stay on one opponent, a crew trims the sails; and houses joined into one piece for the distance.

const Sailing := preload("res://src/sim/sailing.gd")


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)


func run() -> void:
	await remove_npcs(["Brawler"])
	var foe: CharacterBody3D = main.get_node("Brawler")
	foe.set_physics_process(false)
	foe.global_position = Vector3(0, 0, -6)
	player.global_position = Vector3.ZERO
	await wait(40)
	# 1. Buffer: a second press in the middle of the first swing becomes the second blow.
	player.stamina = player.STAMINA_MAX
	await _tap("attack")
	check(player.combo_step == 1 and player._punch_cooldown_left > 0.1, "the first blow of a combo")
	while player._punch_cooldown_left > 0.12:
		await physics_frame
	await _tap("attack")
	check(player.combo_step == 1, "...pressed again while still swinging: not yet")
	await wait(14)
	check(player.combo_step == 2, "...but it isn't lost: the second blow follows by itself")
	await wait(90)
	var steps: int = player.combo_step
	check(player._wishes.attack == 0.0 and player.combo_step == steps, "and one press is one blow, never two")
	# 2. An edge: a moment after your feet leave the ground a jump still goes; later it doesn't.
	var box := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 3, 4)
	box.add_child(shape)
	main.add_child(box)
	box.global_position = Vector3(20, 1.5, 0)
	for late: Array in [[3, true], [14, false]]:
		player.global_position = Vector3(20, 3.1, 0)
		player.velocity = Vector3.ZERO
		await wait(20)
		player.global_position.x = 22.6  # off the edge
		await wait(late[0])
		await _tap("jump")
		check((player.velocity.y > 2.0) == late[1], "%d frames past the edge a jump %s (%.1f m/s)" % [late[0], "still goes" if late[1] else "comes too late", player.velocity.y])
		await wait(60)
	box.queue_free()
	# 3. Eyes on one opponent.
	player.global_position = Vector3.ZERO
	foe.global_position = Vector3(5, 0, 5)  # behind your right shoulder
	foe.add_to_group("enemy")
	await wait(5)
	await _tap("lock_on")
	check(player.lock == foe, "Tab fixes the opponent")
	await wait(80)
	var ahead: Vector3 = -player._pivot.global_basis.z
	var to := (foe.global_position - player.global_position).normalized()
	check(Vector2(ahead.x, ahead.z).normalized().dot(Vector2(to.x, to.z)) > 0.97, "the camera turns to them and stays")
	Input.action_press("move_left")
	await wait(40)
	Input.action_release("move_left")
	var facing: Vector3 = -player._model.global_basis.z
	to = (foe.global_position - player.global_position).normalized()
	check(Vector2(facing.x, facing.z).normalized().dot(Vector2(to.x, to.z)) > 0.9, "stepping sideways you still face them")
	foe.knocked_out = true
	await wait(5)
	check(player.lock == null, "down they go, and your eyes are free")
	foe.knocked_out = false
	# 4. A crew trims her; alone you do it yourself.
	var boat := get_first_node_in_group("boat") as Node3D
	player.global_position = boat.global_position + Vector3(2, 1, 0)
	await wait(5)
	player._toggle_boat()
	var world: Node = root.get_node("World")
	world.wind_locked = true
	world.wind = Vector2(0, 0.6)
	await wait(5)
	var best := Sailing.ideal_trim(Sailing.wind_angle(boat.forward_2d(), world.wind_at(Vector2(boat.global_position.x, boat.global_position.z))))
	boat.trim = 0.0 if best > 0.5 else 1.0
	var was: float = boat.trim
	await wait(200)
	check(absf(boat.trim - was) < 0.01, "alone nobody touches the sheets for you")
	player.crew = ["a", "b", "c", "d"]
	await wait(420)
	check(absf(boat.trim - best) < 0.06, "a crew hauls the sail to where it pulls best (%.2f, best %.2f)" % [boat.trim, best])
	player.crew = []
	# 5. A house in one piece.
	var bridge: RefCounted = load("res://src/bridge/FarHouseBridge.cs").new()
	var cube := BoxMesh.new()
	cube.size = Vector3(4, 3, 5)
	var a := cube.surface_get_arrays(0)
	for k in 2:
		bridge.Add(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], Transform3D(Basis(), Vector3(k * 6.0, 1.5, 0)), Color.WHITE, PackedFloat32Array([2, 2, 1, 1, 0, 0, 0, 0, 0]))
	check(bridge.Triangles() == 24, "two boxes joined: 24 triangles")
	var one: ArrayMesh = bridge.Done()
	check(one.get_surface_count() == 1 and one.get_aabb().is_equal_approx(AABB(Vector3(-2, 0, -2.5), Vector3(10, 3, 5))), "one piece, in the same place (%s)" % one.get_aabb())
