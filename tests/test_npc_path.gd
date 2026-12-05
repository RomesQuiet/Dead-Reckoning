extends "res://tests/test_base.gd"
## NPCs route around walls (src/sim/pathing.gd + character._toward): a brawler chasing you from behind a wall
## walks round its end and reaches you; it never ends up stuck against the wall. Low props and blocks taller than a step
## are walked round, never treated as ground.


func run() -> void:
	await remove_npcs(["Brawler"])
	var b: CharacterBody3D = main.get_node("Brawler")
	var wall := StaticBody3D.new()  # layer 1 (world), 24 m long, 2 m thick, 4 m high, across the way
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24, 4, 2)
	shape.shape = box
	wall.add_child(shape)
	main.add_child(wall)
	wall.global_position = Vector3(0, 2, -6)
	player.global_position = Vector3(0, 0, 2)
	b.global_position = Vector3(0, 0, -12)  # the other side of the wall
	await wait(10)
	check(b._is_blocked(Vector2(0, -6)) and not b._is_blocked(Vector2(0, 2)), "the character senses the wall as solid and open ground as free")
	b.sparring = true  # forces attack_player: it walks at you
	var min_wall_gap := 99.0
	for i in 600:  # 10 s
		await wait(1)
		min_wall_gap = minf(min_wall_gap, absf(b.global_position.z + 6.0) if absf(b.global_position.x) < 12.0 else 99.0)
	var d := Vector2(b.global_position.x - player.global_position.x, b.global_position.z - player.global_position.z).length()
	check(d < 3.5, "the brawler got round the wall and reached the player (%.1f m away)" % d)
	check(min_wall_gap > 0.9, "and never stood inside the wall (closest %.1f m to its middle line)" % min_wall_gap)

	# Low props (a row of crates, group "prop") are walked round too, never climbed over (ADR-005 brief: "NPCs take
	# props into account when pathing").
	wall.queue_free()
	b.sparring = false
	await wait(3)
	var crates: Array = []
	for k in 10:  # 0.8 m high crates across the way, 12 m wide
		var c := StaticBody3D.new()
		c.add_to_group("prop")
		var cs := CollisionShape3D.new()
		var cb := BoxShape3D.new()
		cb.size = Vector3(1.2, 0.8, 1.2)
		cs.shape = cb
		c.add_child(cs)
		main.add_child(c)
		c.global_position = Vector3(-6.0 + k * 1.2 + 0.6, 0.4, -6)
		crates.append(c)
	b.global_position = Vector3(0, 0, -12)
	player.global_position = Vector3(0, 0, 2)
	b.velocity = Vector3.ZERO
	await wait(10)
	check(b._is_blocked(Vector2(0, -6)) and not b._is_blocked(Vector2(0, -9)), "a crate's top is not ground to walk on (blocked there, free beside it)")
	check(b._is_blocked(Vector2(6, -6)), "nor the top of a 1 m block (the test world's StepLow): taller than a step")
	b.sparring = true
	var y0 := b.global_position.y
	var highest := -99.0
	for i in 600:
		await wait(1)
		if absf(b.global_position.z + 6.0) < 0.8 and absf(b.global_position.x) < 6.0:
			highest = maxf(highest, b.global_position.y - y0)
	var d2 := Vector2(b.global_position.x - player.global_position.x, b.global_position.z - player.global_position.z).length()
	check(d2 < 3.5 and highest < 0.3, "the brawler walked round the crates to the player (%.1f m away, never on top: %s)" % [d2, "yes" if highest < 0.3 else "climbed %.1f m" % highest])
	b.sparring = false
