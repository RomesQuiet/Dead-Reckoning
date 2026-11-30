extends "res://tests/test_base.gd"
## M1.8 sailing v2: wind + trim, bobbing (looks only), crash damage + sinking, docking.

const Sailing := preload("res://src/sim/sailing.gd")


func _sail(frames: int) -> float:
	var start: Vector3 = boat.global_position
	Input.action_press("move_forward")
	await wait(frames)
	Input.action_release("move_forward")
	return Vector2(boat.global_position.x - start.x, boat.global_position.z - start.z).length()


func _place(where: Vector3, yaw: float) -> void:
	boat.global_position = Vector3(where.x, -0.3, where.z)
	boat.rotation.y = yaw
	boat._speed = 0.0
	await wait(2)


func run() -> void:
	var world: Node = root.get_node("World")
	var stats: Dictionary = boat.stats
	await remove_npcs()

	# 1. Pure rules.
	check(Sailing.wind_at(5, 100.0) == Sailing.wind_at(5, 100.0) and Sailing.wind_at(5, 100.0) != Sailing.wind_at(5, 400.0), "wind is seeded and drifts over time")
	var w := Vector2(1, 0)
	var down := Sailing.target_speed(stats, Vector2(1, 0), w, Sailing.ideal_trim(0.0))
	var reach := Sailing.target_speed(stats, Vector2(0, 1), w, Sailing.ideal_trim(90.0))
	var up := Sailing.target_speed(stats, Vector2(-1, 0), w, 1.0)
	check(reach > down and down > up and up == stats.row_speed, "beam reach %.1f > downwind %.1f > into the wind %.1f (= rowing)" % [reach, down, up])
	check(Sailing.target_speed(stats, Vector2(0, 1), w, 0.0) < reach * 0.6, "wrong trim is much slower")

	# 2. In the world: downwind is far faster than into the wind (physics, open sea).
	world.wind_locked = true
	world.wind = Vector2(1, 0)  # blows toward +X
	player.global_position = Vector3(60, 0, -60)
	await wait(2)
	await _place(Vector3(60, 0, -60), -PI / 2)  # bow toward +X = downwind
	player._toggle_boat()
	boat.trim = Sailing.ideal_trim(0.0)
	var d_down := await _sail(300)
	await _place(Vector3(60, 0, -60), PI / 2)  # bow toward -X = into the wind
	var d_up := await _sail(300)
	check(d_down > d_up * 2.5, "5 s downwind: %.1f units, into the wind: %.1f units" % [d_down, d_up])
	check(absf(boat.global_position.y + 0.3) < 0.001, "the physics hull stays exactly at water height (y=%.3f)" % boat.global_position.y)

	# 3. Bobbing is looks only: the model moves, the body doesn't.
	var ys := []
	for i in 30:  # ~1 s of real time: the bob follows the clock, and headless frames can be very fast
		await create_timer(0.03).timeout
		ys.append(boat.get_node("Model").position.y)
	check(ys.max() - ys.min() < 0.001, "the boat sits still on the water: no bobbing (it confused navigation) (range %.3f)" % (ys.max() - ys.min()))

	# 4. Crash damage: ramming the island downwind hurts the hull; a slow bump doesn't.
	await _place(Vector3(-45, 0, 0), -PI / 2)  # west of StartIsland (edge x=-30), heading +X downwind
	boat.hull = 100.0
	await _sail(240)
	check(boat.hull < 100.0 and boat.global_position.x < -29.0, "ramming the island at speed damages the hull (%d%%)" % int(boat.hull))
	var after_crash: float = boat.hull
	world.wind = Vector2(-1, 0)  # now we can only row toward the island
	await _place(Vector3(-36, 0, 0), -PI / 2)
	await _sail(240)
	check(boat.hull == after_crash, "a slow rowing bump does no damage")

	# 5. Sinking: a wreck is towed back to the start and you swim home.
	world.wind = Vector2(1, 0)
	await _place(Vector3(-45, 0, 0), -PI / 2)
	boat.hull = 5.0
	Input.action_press("move_forward")
	for i in 240:  # sail until it sinks, then let go of W at once (or you'd walk on after respawning)
		await wait(1)
		if player._boat == null:
			break
	Input.action_release("move_forward")
	await wait(5)
	check(boat.hull == stats.hull and boat.global_position.distance_to(Vector3(0, -0.3, -33)) < 0.5, "the wreck is towed back to its start, repaired")
	check(player._boat == null and player.global_position.length() < 1.0, "and you are back at the start, off the boat (boat=%s pos=%s)" % [player._boat, player.global_position])

	# 6. Docking: get off next to the Start dock (x=-16, z -23..-38) -> moored alongside, you on the dock.
	await _place(Vector3(-21, 0, -32), 0.0)
	player.global_position = boat.global_position + Vector3(0, 0.7, 0)
	await wait(2)
	player._toggle_boat()  # board
	boat.hull = 50.0
	player._toggle_boat()  # get off near the dock
	await wait(30)
	check(boat.moored and absf(boat.global_position.x - (-16.0 - 1.25 - 1.4)) < 0.1, "the boat ties up alongside the dock (x=%.2f)" % boat.global_position.x)
	check(player.is_on_floor() and absf(player.global_position.y) < 0.1 and absf(player.global_position.x + 16.0) < 0.6, "you step onto the dock (y=%.2f)" % player.global_position.y)
	await wait(120)
	check(boat.hull > 60.0, "a moored boat gets repaired (%d%%)" % int(boat.hull))

	# 7. Saves keep hull, trim and mooring.
	var saves: Node = root.get_node("SaveGame")
	boat.trim = 0.8
	saves.save_game("user://test_sailing.json")
	boat.trim = 0.1
	boat.moored = false
	saves.load_game("user://test_sailing.json")
	check(absf(boat.trim - 0.8) < 0.001 and boat.moored, "save/load keeps trim and mooring")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_sailing.json"))
	world.wind_locked = false
