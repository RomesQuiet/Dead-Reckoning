extends "res://tests/test_base.gd"
## Fast-forward at the helm (src/view/hurry.gd), up to 75 times: the whole engine runs faster, nothing blows up, she never
## goes through land or another body, fights and storms only bring advice up to 8 times, and stop it by themselves from 25.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _put(at: Vector3, toward: Vector3) -> void:
	boat.global_position = Vector3(at.x, -0.3, at.z)
	boat.look_at(Vector3(toward.x, -0.3, toward.z), Vector3.UP)
	boat._yaw_rate = 0.0
	boat._speed = 9.0


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var naval: Node = root.get_node("Naval")
	var world: Node = root.get_node("World")
	var hurry: Node = errands.hurry
	var gen: Node = main.get_node("Generated")
	await wait(30)
	var ticks := Engine.physics_ticks_per_second
	var steps := Engine.max_physics_steps_per_frame
	world.wind_locked = true
	boat.moored = false
	gen.get_node("OrderShips").process_mode = Node.PROCESS_MODE_DISABLED  # (pirates who board you take you from the helm: another test's business)
	player.god = true
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	player._toggle_boat(boat)
	var sea := Vector3(0, -0.3, -9000)
	while errands.mates.coast(sea) < 4000.0 or errands.mates.coast(sea + Vector3(0, 0, -5000)) < 3000.0:
		sea.x += 900.0
	_put(sea, sea + Vector3(0, 0, -100))
	world.wind = Vector2(0, -1)
	Input.action_press("move_forward")
	await wait(30)

	var seen: Array = []
	for i in 5:
		hurry.faster()
		seen.append(int(Engine.time_scale))
	check(seen == [3, 8, 25, 50, 75], "Shift: a step faster each time (%s)" % str(seen))
	hurry.slower()
	check(Engine.time_scale == 50.0, "Ctrl: a step slower")
	hurry.faster()
	hurry.faster()
	check(Engine.time_scale == 75.0, "and no further")
	hurry.careful = false  # (first: does she hold together)

	var m0: float = world.clock.minutes
	var from := boat.global_position
	var beat: float = gen._living_minutes
	var beats := 0
	var gap := 0.0
	var seconds := 0.0
	var turned := 0.0
	var yaw := boat.global_rotation.y
	for i in 600:
		await physics_frame
		seconds += boat.get_physics_process_delta_time()
		turned = maxf(turned, absf(wrapf(boat.global_rotation.y - yaw, -PI, PI)))
		if gen._living_minutes != beat:
			if beats > 0:
				gap = maxf(gap, gen._living_minutes - beat)
			beat = gen._living_minutes
			beats += 1
	var way := boat.global_position.distance_to(from)
	check(seconds > 20.0 and way > seconds, "she sails %.0f m in %.0f game seconds" % [way, seconds])
	check(world.clock.minutes - m0 > 30.0, "the clock runs with it (%.0f minutes)" % (world.clock.minutes - m0))
	check(beats > 2 and gap < 120.0, "the world's own life keeps pace: %d beats, at most %.0f game minutes apart" % [beats, gap])
	check(boat.global_position.is_finite() and player.global_position.is_finite() and absf(boat.global_position.y + 0.3) < 0.1 and turned < 1.0, "nothing flies apart (turned %.2f)" % turned)

	# a storm, a hit and a fight: a word of advice only (up to 8 times)
	hurry.careful = true
	hurry.set_step(1)
	boat.hull -= 3.0
	world.storm = 0.9
	naval.fight = {"test": true}
	var r: Dictionary = hurry.reasons(player)
	check(r.has("fight") and r.has("storm") and r.has("hit"), "it names what would be wise to slow down for")
	naval.fight = {}
	world.storm = 0.0
	await process_frame
	check(hurry.on and Engine.time_scale == 8.0, "at 8 times it goes on as fast as you asked")

	world.wind = Vector2(0, -1)
	hurry.careful = false
	hurry.set_step(4)

	# straight at islands at 75 times, nobody stopping her
	var land: RefCounted = gen.terrain.terrain
	var worst := -INF
	var reached := -INF  # (how shallow she got: she must really get to a shore)
	for n in [3, 7, 11]:
		var isl: Dictionary = gen.world.islands[n % gen.world.islands.size()]
		var mid := Vector3(isl.pos[0], 0, isl.pos[1])
		_put(mid + Vector3(0.6, 0, 0.8) * (float(isl.radius) + 1500.0), mid)
		world.wind = Vector2(-0.6, -0.8)
		for i in 1500:
			await physics_frame
			if errands.mates.coast(boat.global_position) > 300.0:  # (a helmsman)
				boat.look_at(Vector3(mid.x, boat.global_position.y, mid.z), Vector3.UP)
			worst = maxf(worst, land.height(boat.global_position.x, boat.global_position.z))
			var tip: Vector3 = boat.global_position - boat.global_basis.z * boat.hit_radius()
			reached = maxf(reached, land.height(tip.x, tip.z))
	check(reached > -3.0, "she gets to a shore (ground at her bow %.1f m)" % reached)
	check(worst < 0.5, "she never goes up on land (highest ground under her %.1f m)" % worst)

	# a body in the way
	sea.x += 20000.0
	while errands.mates.coast(sea) < 1500.0:
		sea.x += 900.0
	var hulk := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 12, 10)
	shape.shape = box
	hulk.add_child(shape)
	main.add_child(hulk)
	hulk.global_position = sea + Vector3(0, 0, -400)
	_put(sea, hulk.global_position)
	world.wind = Vector2(0, -1)
	var near := INF
	var through := false
	for i in 900:
		await physics_frame
		near = minf(near, boat.global_position.distance_to(hulk.global_position))
		if boat.global_position.z < hulk.global_position.z - 10.0:
			through = absf(boat.global_position.x - hulk.global_position.x) < 30.0
			break
	check(not through and near < 30.0, "a body still stops her (she came to %.0f m from its middle)" % near)
	hulk.free()

	for i in 5:
		hurry.slower()
	check(Engine.time_scale == 1.0, "Ctrl five times: usual speed")
	Input.action_release("move_forward")
	player.leave_helm()
	for i in 3:
		await process_frame
	check(not hurry.on and Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == ticks and Engine.max_physics_steps_per_frame == steps, "leaving the helm: everything as usual")

	# the townspeople waited while it was fast, and live those hours now
	check(gen._folk_owed > 1.0, "at speed only the books and the sea ran (the townspeople are owed %.0f hours)" % gen._folk_owed)
	gen.live()
	check(gen._folk_owed == 0.0, "and they live them at usual speed")
