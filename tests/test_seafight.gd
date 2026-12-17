extends "res://tests/test_base.gd"
## Enemy ships fight like ships (2026-12-17, developer: "enhance and fix the in-ocean fighting", Naval.sail_at): a
## pirate ship closes in, comes round broadside on, fires only when its side bears on you, keeps off your hull, and
## turns no faster than a ship can. Its gunners miss more at range (Naval.SCATTER).


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var naval: Node = root.get_node("Naval")
	await wait(30)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	var start: Dictionary = gen.world.islands[0]
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 600.0)
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	boat.cheat_speed = 0.0
	await wait(20)
	var ship: Node3D = load("res://src/view/pirate_ship.gd").new()
	ship.crew_id = "test"
	ship.crew_name = "the test crew"
	ship.home = sea + Vector2(400, 0)
	gen.add_child(ship)
	ship.global_position = boat.global_position + Vector3(130, 0, 0)
	ship.look_at(ship.global_position + Vector3(-1, 0, 0), Vector3.UP)  # bow on, straight at you
	var fired := 0
	var abeam_shots := 0
	var closest := 1e9
	var worst_turn := 0.0
	var last_fwd := -ship.global_basis.z
	var last_left: float = ship._fire_left
	for f in 1500:
		await physics_frame
		if not is_instance_valid(ship):
			break
		var to := boat.global_position - ship.global_position
		to.y = 0.0
		closest = minf(closest, to.length())
		var fwd := -ship.global_basis.z
		worst_turn = maxf(worst_turn, absf(last_fwd.signed_angle_to(fwd, Vector3.UP)) * 60.0)
		last_fwd = fwd
		if ship._fire_left > last_left + 1.0:  # it just fired
			fired += 1
			if absf(fwd.normalized().dot(to.normalized())) < naval.BEAR + 0.01:
				abeam_shots += 1
		last_left = ship._fire_left
		boat.hull = 1000.0  # (stay afloat for the whole test)
	check(fired >= 2, "the pirate ship fired %d broadsides in 25 s" % fired)
	check(abeam_shots == fired, "every one with its side to you, never out of its bow (%d of %d)" % [abeam_shots, fired])
	check(closest > 18.0, "it kept off your hull: never closer than %.0f m" % closest)
	check(worst_turn < naval.TURN * 1.05, "it turns like a ship: at most %.2f rad/s (limit %.2f)" % [worst_turn, naval.TURN])
	# their gunners miss (a scatter of about 1 m in 20); yours go where you aim
	var aims := func(by_player: bool) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for k in 12:
			var before: Array = root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == preload("res://src/view/cannonball.gd"))
			naval.fire(ship, boat, 0, by_player, 1)
			for n: Node in root.find_children("*", "Node3D", true, false):
				if n.get_script() == preload("res://src/view/cannonball.gd") and not before.has(n):
					out.append(n.velocity.x / Vector2(n.velocity.x, n.velocity.z).length())
					n.queue_free()
		return out
	ship.global_position = boat.global_position + Vector3(0, 0, 50)
	var theirs: PackedFloat32Array = aims.call(false)
	var yours: PackedFloat32Array = aims.call(true)
	var span := func(a: PackedFloat32Array) -> float:
		var lo := 9.0
		var hi := -9.0
		for v in a:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		return hi - lo if a.size() > 0 else -1.0
	check(span.call(theirs) > 0.01, "their shots scatter (sideways spread %.3f over 12 balls)" % span.call(theirs))
	check(span.call(yours) >= 0.0 and span.call(yours) < 0.001, "shots fired for you don't (%.4f)" % span.call(yours))
