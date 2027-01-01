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
	brawler.global_position = Vector3(0, brawler.global_position.y, -3)  # (he may have strolled sideways in those frames: the new world's seed made him)
	brawler.set_physics_process(false)  # stand still (still solid) so only the player moves
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	var gap := Vector2(player.global_position.x - brawler.global_position.x, player.global_position.z - brawler.global_position.z).length()
	check(gap > 0.7 and gap < 0.85, "player is blocked by the enemy body (gap %.2f, radii sum 0.75)" % gap)

	# (2026-12-07: someone standing still skips the physics step; being moved or pushed must wake it again)
	player.global_position = Vector3(12, 0, 8)  # (out of his sight and reach)
	brawler.set_physics_process(true)
	await wait(20)
	var stood := brawler.global_position.y
	brawler._set_action("idle")
	brawler.global_position.y += 2.0
	await wait(90)
	check(brawler.is_on_floor() and absf(brawler.global_position.y - stood) < 0.05, "lifted into the air, he falls back to the ground (%.2f, was %.2f)" % [brawler.global_position.y, stood])
	var was := brawler.global_position
	brawler.velocity.x = 5.0
	await wait(20)
	check(brawler.global_position.distance_to(was) > 0.3, "a push moves someone who stood still (%.2f m)" % brawler.global_position.distance_to(was))
	await remove_npcs()
	player.global_position = Vector3.ZERO
	player.health.heal_full()
	await wait(30)

	# 1. Player can't walk through the boat. Boat (z -38.5..-31.5, 7 m real-scale sloop) sits in the water north of StartIsland.
	player.global_position = Vector3(-6, -1.0, boat.global_position.z)
	Input.action_press("move_right")  # camera faces -Z, so "right" goes toward +X, into her side
	await wait(180)
	Input.action_release("move_right")
	var x := player.global_position.x - boat.global_position.x
	var half := 0.0  # her half beam where the swimmer is (the waves carry them along her side, and she narrows to the bow)
	for up: float in [-0.4, -0.2, 0.0, 0.2, 0.4, 0.6, 0.8]:
		var from := Vector3(boat.global_position.x - 5.0, player.global_position.y + 0.9 + up, player.global_position.z)
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.RIGHT * 5.0, boat.collision_layer)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit:
			half = maxf(half, boat.global_position.x - hit.position.x)
	check(half > 0.5 and x > -half - 0.55 and x < -half - 0.1,  # (a swimmer meets her low, on the rounded top of the body)
		 "player is blocked by the boat hull (%.2f from her middle, half beam %.2f)" % [x, half])

	# 2. Boat can't sail into an island, and loses its speed when it hits.
	boat.rotation.y = PI  # bow toward StartIsland (+Z)
	player._toggle_boat()
	Input.action_press("move_forward")
	var peak := 0.0
	var low := 100.0  # slowest once under way: her pointed bow meets the round shore and she glances off
	for i in 240:
		await wait(1)
		peak = maxf(peak, boat._speed)
		if peak > 2.0:
			low = minf(low, boat._speed)
	var bz := boat.global_position.z
	check(bz > -33.8 and bz < -32.75, "boat stops at the shore (z=%.2f)" % bz)
	check(low < peak * 0.5, "boat loses speed against land (%.2f, was %.2f)" % [low, peak])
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
	boat.global_position = Vector3(100695, boat.global_position.y, 0)  # the sea ends at 100700 m (boat.gd WORLD_RADIUS)
	boat.rotation.y = -PI / 2  # bow toward +X
	boat.driver = player  # drive it remotely; no need to sit in it
	Input.action_press("move_forward")
	await wait(300)
	Input.action_release("move_forward")
	boat.driver = null
	var r := Vector2(boat.global_position.x, boat.global_position.z).length()
	check(r < 100695.0 and r <= 100700.01, "the storm wall at the edge pushes the boat back inside (r=%.1f)" % r)

	# 5. Boat never leaves the water height, whatever it hit.
	check(absf(boat.global_position.y + 0.3) < 0.01, "boat stays at water height (y=%.2f)" % boat.global_position.y)

	# 6. The sea is kilometres wide now (M2.1): far from any island the sea floor is still under you.
	player.global_position = Vector3(3000, 1, 2500)
	await wait(120)
	check(player.is_on_floor() and absf(player.global_position.y + 1.2) < 0.1, "3 km out at sea you stand on the sea floor (y=%.2f)" % player.global_position.y)
	# Safety net: if anything ever drops you below the world, you come up again right there (ADR-023, law 3: never at the far start).
	player.global_position = Vector3(3000, -70, 2500)
	await wait(120)
	var back: Vector3 = player.global_position
	check(Vector2(back.x - 3000.0, back.z - 2500.0).length() < 2.0 and back.y > -1.4 and player.is_on_floor(), "falling below the world puts you back on the ground above, right there (%s)" % back)

	# 7. Houses (2026-12-04): every storey is a room. You walk up the stairs (a ramp along the left wall, low end at
	# the front) to the next storey and stand on its floor; the storeys above you hide. A hill house's door ramp
	# takes you from the street up to its floor. Built on a slab above the sea, so water plays no part.
	player._yaw = 0.0  # (she glanced off the shore: you stepped off her looking askew)
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(40, 1, 40)
	ground.add_child(col)
	main.add_child(ground)
	ground.global_position = Vector3(3000, 4.5, 2600)  # top at y = 5
	var props: Node = main.get_node("Props")
	props.build([{"type": "house", "name": "StairsHouse", "pos": [3000, 2600], "y": 5.0, "rot": 0, "size": [6.0, 10.6, 9.0], "floors": 3,
		"color": "#b08a64", "roof": "#b5523b", "clutter": false},
		{"type": "house", "name": "HillHouse", "pos": [3012, 2600], "y": 5.6, "rot": 0, "size": [6.0, 3.9, 7.0], "floors": 1,
		"color": "#b08a64", "roof": "#b5523b", "clutter": false, "plinth": 0.9, "step": 0.6},
		{"type": "house", "name": "StoopTest", "pos": [700.0, 700.0], "y": 303.0, "rot": 0.0, "size": [9.0, 3.4, 7.0], "floors": 1, "color": "#c9b79a", "roof": "#b5523b", "plinth": 3.3, "step": 3.0, "clutter": false}])
	var house: Node3D = props.get_node("StairsHouse")
	check(house.has_node("Storey1") and house.has_node("Storey2"), "a 3-storey house has two upper storeys")
	player.global_position = Vector3(3000 - 3.0 + 0.3 + 0.55, 5.3, 2600 + 4.5 - 0.9)  # at the foot of the stairs, just inside
	player.velocity = Vector3.ZERO
	await wait(20)
	check(player.indoors == house and player.indoor_storey == 0 and not house.get_node("Storey1").visible and not house.get_node("Top").visible,
		"on the ground floor the storeys above and the roof are hidden")
	Input.action_press("move_forward")  # toward -Z: up the stairs to the back wall
	await wait(150)
	Input.action_release("move_forward")
	await wait(20)
	var up := player.global_position.y - 5.0
	check(player.is_on_floor() and up > 3.2 and up < 3.7, "walked up the stairs to the first storey (%.2f m up, storey is 3.4)" % up)
	Input.action_press("move_right")  # off the stairs, onto the storey's floor
	await wait(40)
	Input.action_release("move_right")
	await wait(20)
	up = player.global_position.y - 5.0
	check(player.is_on_floor() and absf(up - 3.4) < 0.15, "stands on the first storey's floor (%.2f m up)" % up)
	await wait(15)
	check(player.indoor_storey == 1 and house.get_node("Storey1").visible and not house.get_node("Storey2").visible,
		"upstairs you see your own storey, not the one above (storey %d)" % player.indoor_storey)
	# The hill house: from the street (on the slab, 0.6 m below its floor) up its door ramp and in.
	player.global_position = Vector3(3012, 5.3, 2600 + 3.5 + 3.0)
	player.velocity = Vector3.ZERO
	await wait(20)
	Input.action_press("move_forward")
	await wait(90)
	Input.action_release("move_forward")
	await wait(20)
	check(player.indoors == props.get_node("HillHouse") and absf(player.global_position.y - 5.6) < 0.2,
		"up the door ramp into a hill house (y %.2f, floor 5.6)" % player.global_position.y)
	# A door three metres up: steps along the wall to a landing, and the street stays free.
	var side := -1.0 if hash("StoopTest") % 2 else 1.0
	player.global_position = Vector3(700.0 + side * 3.5, 302.0, 704.25)
	player.velocity = Vector3.ZERO
	player._yaw = side * PI / 2.0
	player._apply_camera_rotation()
	Input.action_press("move_forward")
	await wait(70)
	Input.action_release("move_forward")
	check(absf(player.global_position.x - 700.0) < 1.5 and absf(player.global_position.y - 303.1) < 0.15, "up the steps onto the landing (%.2f from the door, y %.2f)" % [player.global_position.x - 700.0, player.global_position.y])
