extends "res://tests/test_base.gd"
## From 25 times up fast-forward stops by itself for dangers and ships (src/view/hurry.gd), soon enough to act.


class Ship extends Node3D:
	func hit_radius() -> float:
		return 8.0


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

	# from 25 on it stops by itself: at each speed, for each danger
	for n in [2, 3, 4]:
		var x := int(hurry.STEPS[n])
		var out: Array = []
		for what: String in ["fight", "hit", "storm", "ship"]:
			_put(sea, sea + Vector3(0, 0, -100))
			await wait(3)
			hurry.set_step(-1)
			hurry.set_step(n)
			await create_timer(0.3, true, false, true).timeout
			if not hurry.on:
				out.append(what + ": not even running")
				continue
			var ship: Node3D = null
			match what:
				"fight":
					naval.set_process(false)  # (no real fight behind it)
					naval.set_physics_process(false)
					naval.fight = {"test": true, "ship": boat}
				"hit":
					boat.hull -= 3.0
				"storm":
					world.storm = 0.9
				"ship":
					ship = Ship.new()
					main.add_child(ship)
					ship.global_position = boat.global_position + Vector3(0, 0, -(200.0 + x * 6.0))
					ship.add_to_group("hull")
			var t := Time.get_ticks_msec()
			while hurry.on and Time.get_ticks_msec() - t < 1500:
				if what == "storm":
					world.storm = 0.9
				await process_frame
			if hurry.on or Engine.time_scale != 1.0:
				out.append(what)
			if what == "fight":
				hurry.set_step(1)
				hurry.set_step(n)
				if Engine.time_scale != 8.0:
					out.append("fight: let you speed up again")
			elif what == "ship":
				hurry.set_step(n)
				await create_timer(0.25, true, false, true).timeout
				if not hurry.on:
					out.append("the same ship stops you twice")
			naval.fight = {}
			naval.set_process(true)
			naval.set_physics_process(true)
			world.storm = 0.0
			if ship:
				ship.free()
		check(out.is_empty(), "%d times: a fight, a hit, a storm and a ship each stop it (%s)" % [x, str(out)])
		hurry.set_step(-1)
		gen.get_node("OrderShips").process_mode = Node.PROCESS_MODE_DISABLED  # (an empty sea: only the land can stop her now)
		gen.get_node("Traffic").process_mode = Node.PROCESS_MODE_DISABLED
		gen.get_node("Hazards").process_mode = Node.PROCESS_MODE_DISABLED
		gen.get_node("Hazards")._data.clear()
		for s: Node in get_nodes_in_group("hull"):
			if s != boat:
				s.free()
		var to: Dictionary = gen.world.islands[3]
		var c := Vector3(to.pos[0], 0, to.pos[1])
		var shoal := float(to.radius) + 500.0  # (the first one on her course: the island has deep bays; she starts further off than she looks ahead at this speed)
		while shoal > 100.0 and gen.terrain.terrain.height(c.x + 0.6 * shoal, c.z + 0.8 * shoal) < hurry.SHALLOW:
			shoal -= 20.0
		boat._speed = 9.0
		var off: float = shoal + maxf(2500.0, hurry._reach(player, float(x), 0.0) * 1.3 + 300.0)
		_put(c + Vector3(0.6, 0, 0.8) * off, c)
		world.wind = Vector2(-0.6, -0.8)
		boat.trim = 0.0
		await wait(3)
		hurry.last_why = ""
		hurry.set_step(n)
		for k in 60:  # (the storm of a moment ago may still be dying down)
			if hurry.on:
				break
			await wait(3)
			hurry.last_why = ""
			hurry.set_step(n)
		var began: bool = hurry.on
		var t1 := Time.get_ticks_msec()
		while not hurry.last_why.contains("land") and Time.get_ticks_msec() - t1 < 90000:
			await process_frame
			if not hurry.on:
				hurry.set_step(n)  # (a ship on the way stopped it: you look, and go on)
				boat._speed = 9.0
				if not hurry.on and hurry.ahead(player, float(x)).contains("land"):
					hurry.last_why = "land ahead"  # (the land came into reach while you looked: it refuses to go fast again)
			boat.look_at(Vector3(c.x, boat.global_position.y, c.z), Vector3.UP)
		var tip: Vector3 = boat.global_position - boat.global_basis.z * boat.hit_radius()
		check(began and not hurry.on and hurry.last_why.contains("land") and gen.terrain.terrain.height(tip.x, tip.z) < -1.6, "%d times: it stops before the land, still afloat (%.0f m from the island's edge, %.1f m of water; %s)" % [x, errands.mates.coast(boat.global_position), -0.4 - gen.terrain.terrain.height(tip.x, tip.z), hurry.last_why])
