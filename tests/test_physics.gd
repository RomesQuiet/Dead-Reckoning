extends "res://tests/test_base.gd"
## Collision & physics rules. Every change to movement or collision adds a check here.
## Layers: 1 world, 2 player, 3 boats, 4 characters (see CLAUDE.md).


func run() -> void:
	# 0. Enemies stand on the ground, and the player can't walk through one.
	await remove_npcs(["Brawler"])
	var brawler: CharacterBody3D = main.get_node("Brawler")
	brawler.global_position = Vector3(0, 0, -3)
	await wait(30)
	check(brawler.is_on_floor(), "enemy stands on the ground")
	brawler.set_physics_process(false)  # stand still (still solid) so only the player moves
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	var gap := Vector2(player.global_position.x - brawler.global_position.x, player.global_position.z - brawler.global_position.z).length()
	check(gap > 0.7 and gap < 0.85, "player is blocked by the enemy body (gap %.2f, radii sum 0.75)" % gap)

	await remove_npcs()
	player.global_position = Vector3.ZERO
	player.health.heal_full()
	await wait(30)

	# 1. Player can't walk through the boat. Boat (z -38.5..-31.5, 7 m real-scale sloop) sits in the water north of StartIsland.
	player.global_position = Vector3(0, -1.0, -42)
	Input.action_press("move_back")  # camera faces -Z, so "back" walks toward +Z
	await wait(180)
	Input.action_release("move_back")
	var z := player.global_position.z
	check(z > -39.2 and z < -38.5, "player is blocked by the boat hull (z=%.2f)" % z)

	# 2. Boat can't sail into an island, and loses its speed when it hits.
	boat.rotation.y = PI  # bow toward StartIsland (+Z)
	player._toggle_boat()
	Input.action_press("move_forward")
	await wait(240)
	var bz := boat.global_position.z
	check(bz > -33.8 and bz < -33.0, "boat stops at the shore (z=%.2f)" % bz)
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
	boat.global_position = Vector3(6195, boat.global_position.y, 0)  # the sea is 6200 m wide (M2.1)
	boat.rotation.y = -PI / 2  # bow toward +X
	boat.driver = player  # drive it remotely; no need to sit in it
	Input.action_press("move_forward")
	await wait(300)
	Input.action_release("move_forward")
	boat.driver = null
	var r := Vector2(boat.global_position.x, boat.global_position.z).length()
	check(r < 6195.0 and r <= 6200.01, "the storm wall at the edge pushes the boat back inside (r=%.1f)" % r)

	# 5. Boat never leaves the water height, whatever it hit.
	check(absf(boat.global_position.y + 0.3) < 0.01, "boat stays at water height (y=%.2f)" % boat.global_position.y)

	# 6. The sea is kilometres wide now (M2.1): far from any island the sea floor is still under you.
	player.global_position = Vector3(3000, 1, 2500)
	await wait(120)
	check(player.is_on_floor() and absf(player.global_position.y + 1.2) < 0.1, "3 km out at sea you stand on the sea floor (y=%.2f)" % player.global_position.y)
	# Safety net: if anything ever drops you below the world, you're put back at the start.
	player.global_position = Vector3(3000, -30, 2500)
	await wait(5)
	check(player.global_position.length() < 2.0, "falling below the world puts you back at the start")
