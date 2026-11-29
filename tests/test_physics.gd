extends "res://tests/test_base.gd"
## Collision & physics rules. Every change to movement or collision adds a check here.
## Layers: 1 world, 2 player, 3 boats, 4 characters (see CLAUDE.md).


func run() -> void:
	await remove_enemies()
	await wait(30)

	# 1. Player can't walk through the boat. Boat (z -35..-31) sits in the water north of StartIsland.
	player.global_position = Vector3(0, -1.0, -39)
	Input.action_press("move_back")  # camera faces -Z, so "back" walks toward +Z
	await wait(180)
	Input.action_release("move_back")
	var z := player.global_position.z
	check(z > -36.0 and z < -35.0, "player is blocked by the boat hull (z=%.2f)" % z)

	# 2. Boat can't sail into an island, and loses its speed when it hits.
	boat.rotation.y = PI  # bow toward StartIsland (+Z)
	player._toggle_boat()
	Input.action_press("move_forward")
	await wait(240)
	var bz := boat.global_position.z
	check(bz > -32.3 and bz < -31.5, "boat stops at the shore (z=%.2f)" % bz)
	check(absf(boat._speed) < 1.0, "boat loses speed against land (%.2f)" % boat._speed)
	Input.action_release("move_forward")
	player._toggle_boat()

	# 3. From the water you can kick up and climb back onto the island.
	player.global_position = Vector3(-8, -1.0, -31)
	await wait(30)
	check(player.global_position.y < -1.0, "player stands on the sea floor (y=%.2f)" % player.global_position.y)
	Input.action_press("move_back")
	for i in 40:
		Input.action_press("jump")
		await wait(1)
		Input.action_release("jump")
		await wait(4)
	Input.action_release("move_back")
	await wait(60)
	check(player.global_position.y > -0.1 and player.is_on_floor(), "player climbed out of the water (y=%.2f)" % player.global_position.y)

	# 4. Boats stay inside the world edge.
	boat.global_position = Vector3(185, boat.global_position.y, 0)
	boat.rotation.y = -PI / 2  # bow toward +X
	boat.driver = player  # drive it remotely; no need to sit in it
	Input.action_press("move_forward")
	await wait(300)
	Input.action_release("move_forward")
	boat.driver = null
	var r := Vector2(boat.global_position.x, boat.global_position.z).length()
	check(r > 188.0 and r <= 190.01, "boat is held at the world edge (r=%.1f)" % r)

	# 5. Boat never leaves the water height, whatever it hit.
	check(absf(boat.global_position.y + 0.3) < 0.01, "boat stays at water height (y=%.2f)" % boat.global_position.y)

	# 6. Falling off the world puts the player back at the start.
	player.global_position = Vector3(250, 5, 0)
	await wait(150)
	check(player.global_position.length() < 2.0, "player respawns after falling off the world")
