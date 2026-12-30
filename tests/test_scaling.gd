extends "res://tests/test_base.gd"
## NPCs climb: up a wall to whoever they are after, up a leaning cliff, not up what juts out, and down again.


func _wall(at: Vector3, size: Vector3, lean := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	main.add_child(body)
	body.rotation.x = lean
	body.global_position = at + Vector3(0, size.y / 2.0, 0)
	return body


func run() -> void:
	await remove_npcs(["Brawler"])
	await wait(10)
	var foe: CharacterBody3D = main.find_child("Brawler", true, false)
	var at: Vector3 = player.global_position
	_wall(at + Vector3(0, 0, -6), Vector3(6, 4, 4))
	await wait(5)
	var climb: RefCounted = foe.scaling
	var way: Array = climb.plan(at + Vector3(0, 0, -3), Vector3.FORWARD, 1.6, 14.0)
	check(way.size() > 4 and absf(way[-1][0].y - at.y - 4.0) < 0.4, "a 4 m wall: %d holds, the top at %.1f m" % [way.size(), (way[-1][0].y - at.y) if way else 0.0])
	check(climb.plan(at + Vector3(0, 0, -3), Vector3.FORWARD, 1.6, 3.0).is_empty(), "higher than allowed: not begun")
	var roof := _wall(at + Vector3(0, 3.0, -3.3), Vector3(6, 0.3, 2.0))
	await wait(3)
	check(climb.plan(at + Vector3(0, 0, -3), Vector3.FORWARD, 1.6, 14.0).is_empty(), "something juts out above: not begun")
	roof.queue_free()
	_wall(at + Vector3(14, -1.0, -6), Vector3(5, 7, 4), -0.35)
	await wait(5)
	var cliff: Array = climb.plan(at + Vector3(14, 0, -1.2), Vector3.FORWARD, 3.0, 14.0)
	check(cliff.size() > 4 and cliff[2][1].y > 0.2, "a leaning cliff: %d holds, the body leans back with it (%.2f)" % [cliff.size(), cliff[2][1].y if cliff.size() > 2 else 0.0])
	# the real thing: you stand on the wall, they are after you
	player.god = true
	player.global_position = at + Vector3(0, 4.1, -6)
	foe.global_position = at + Vector3(0, 0.1, -2)
	foe._home = foe.global_position
	foe.set_meta("refused", Time.get_ticks_msec())
	foe.memory.remember("player_attacked_me", "player", -90.0)
	var went := false
	var worst := 0.0
	var last := foe.global_position
	for k in 900:
		foe.set_meta("refused", Time.get_ticks_msec())
		foe._set_action("attack_player")
		foe._think_left = 1.0
		await physics_frame
		went = went or climb.active
		worst = maxf(worst, foe.global_position.distance_to(last))
		last = foe.global_position
		if went and not climb.active and foe.is_on_floor():
			break
	check(went, "after you: they climb")
	check(foe.global_position.y > at.y + 3.7, "and stand on the top beside you (%.1f m up)" % (foe.global_position.y - at.y))
	check(worst < 0.15, "no jump on the way: at most %.2f m a step" % worst)
	# and home again
	foe._set_action("idle")
	player.global_position = at + Vector3(30, 0.2, 10)
	var down := false
	for k in 1500:
		foe._think_left = 1.0
		foe._set_action("follow")
		foe._give_up_until = foe.memory_clock() + 1.0
		await physics_frame
		down = down or climb.active
		if foe.global_position.y < at.y + 0.5:
			break
	check(down and foe.global_position.y < at.y + 0.5, "down again by climbing (%.1f m up)" % (foe.global_position.y - at.y))
