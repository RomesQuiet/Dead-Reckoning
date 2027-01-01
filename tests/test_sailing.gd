extends "res://tests/test_base.gd"
## M1.8 sailing v2: wind + trim, riding the waves (looks only), weight, crash damage + sinking, docking.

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

	# 2b. The sea itself moves: a current carries her (and you) along, without changing her speed through the water.
	await _place(Vector3(60, 0, -60), PI / 2)
	boat.holding = true
	world.forced_current = Vector2(2.0, 0.0)
	var drift_from: Vector3 = boat.global_position
	await wait(120)  # 2 s, nobody on the throttle
	var drift := Vector2(boat.global_position.x - drift_from.x, boat.global_position.z - drift_from.z).length()
	check(drift > 3.2 and drift < 4.8 and boat.global_position.x > 62.5, "a 2 m/s current carries her about 4 m in 2 s (%.1f)" % drift)
	check(absf(boat._speed) < 0.5, "the current is not her own speed through the water (%.2f)" % boat._speed)
	world.forced_current = null
	boat.holding = false

	# 3. She rides the waves: the model heaves and the helm with it; the physics body stays level.
	var Waves := load("res://src/sim/waves.gd")
	Waves.state = 1.0
	var ys := []
	var tilts := []
	var model: Node3D = boat.get_node("Model/Model")
	for i in 200:  # ~6 s of real time (2 s were less than half a swell when the PC was busy): the waves follow the clock, and headless frames can be very fast
		await create_timer(0.03).timeout
		Waves.state = 1.0
		ys.append(model.position.y)
		tilts.append(model.rotation.x)
	check(ys.max() - ys.min() > 0.1 and tilts.max() - tilts.min() > 0.02, "in a rough sea she heaves %.2f m and pitches %.1f degrees" % [ys.max() - ys.min(), rad_to_deg(tilts.max() - tilts.min())])
	check(absf(boat.seat.position.y - (model.motion * Vector3(0, 0.3, 2.3)).y) < 0.05 and absf(boat.global_position.y + 0.3) < 0.001, "the helm rides with the hull, the physics body doesn't move")
	var w4: Array[Vector4] = Waves.uniforms(12.0)
	check(absf(Waves.height(10.0, 20.0, w4)) <= (w4[0].z + w4[1].z + w4[2].z + w4[3].z) + 0.0001 and Waves.height(10.0, 20.0, w4) != Waves.height(30.0, 20.0, w4), "waves are bounded and differ from place to place")
	# a heavy ship answers more slowly than a launch
	await _place(Vector3(60, 0, -60), -PI / 2)
	var small := await _sail(90)
	boat.apply_class("frigate", {})
	await _place(Vector3(60, 0, -60), -PI / 2)
	var big := await _sail(90)
	check(big < small * 0.75, "a frigate gathers way more slowly than the launch (%.1f against %.1f m in 1.5 s)" % [big, small])
	boat.apply_class("boat", {})
	boat.hull = stats.hull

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

	# 5. Sinking: she goes down where she is with you at the helm, then she is a wreck on the sea floor.
	world.wind = Vector2(1, 0)
	await _place(Vector3(-45, 0, 0), -PI / 2)
	boat.hull = 5.0
	Input.action_press("move_forward")
	for i in 240:  # sail until she is holed
		await wait(1)
		if boat.sinking >= 0.0:
			break
	Input.action_release("move_forward")
	check(boat.sinking >= 0.0 and player._boat == boat, "holed: she is going down and you are still aboard")
	for i in 120:
		if not is_instance_valid(boat):
			break
		await wait(30)
	check(not is_instance_valid(boat), "she is lost: nobody tows her back")
	check(player._boat == null, "and the sea took you off her")
	boat = load("res://src/view/fleet.gd").make(self, "boat")
	load("res://src/view/fleet.gd").make_own(player, boat)

	# 6. Docking: get off next to the Start dock (x=-16, z -23..-38) -> moored alongside, you on the dock.
	await _place(Vector3(-21, 0, -32), 0.0)
	player.global_position = boat.global_position + Vector3(0, 0.7, 0)
	await wait(2)
	player._toggle_boat()  # board
	boat.hull = 50.0
	player._toggle_boat()  # get off near the dock
	await wait(30)
	check(boat.moored and absf(boat.global_position.x - (-16.0 - 1.25 - 1.8)) < 0.1, "the boat ties up alongside the dock (x=%.2f)" % boat.global_position.x)
	check(player.is_on_floor() and absf(player.global_position.y) < 0.1 and absf(player.global_position.x + 16.0) < 0.6, "you step onto the dock (y=%.2f)" % player.global_position.y)
	await wait(120)
	check(boat.hull < 51.0, "a moored boat does not mend itself out of nothing (%d%%)" % int(boat.hull))
	boat.cargo["timber"] = 30
	await wait(600)
	check(boat.hull > 55.0 and int(boat.cargo.get("timber", 0)) < 30, "with timber aboard your hands mend her (%d%%, %d timber left)" % [int(boat.hull), int(boat.cargo.get("timber", 0))])
	boat.cargo.erase("timber")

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
