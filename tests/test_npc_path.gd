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

	# Low props (a row of crates, group "prop") are walked round too, or vaulted at a run (2026-12-28), never climbed onto (ADR-005 brief: "NPCs take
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
		if not b._vault.active and absf(b.global_position.z + 6.0) < 0.8 and absf(b.global_position.x) < 6.0:
			highest = maxf(highest, b.global_position.y - y0)
	var d2 := Vector2(b.global_position.x - player.global_position.x, b.global_position.z - player.global_position.z).length()
	check(d2 < 3.5 and highest < 0.3, "the brawler got past the crates to the player (%.1f m away, never standing on top: %s)" % [d2, "yes" if highest < 0.3 else "climbed %.1f m" % highest])
	b.sparring = false

	# Speed-ups (2026-12-06) must not change answers: shared "is this solid?" answers equal the direct ones, a wall
	# placed afterwards is seen at once (adding a node forgets them), and the remembered terrain height is within cm.
	for c: Node in crates:
		c.queue_free()
	await wait(2)
	var same := true
	for x in range(-8, 9, 2):
		for z in range(-10, 4, 2):
			var q := Vector2(x * 1.2, z * 1.2)
			same = same and b._is_blocked_shared(q) == b._is_blocked(q)
	check(same, "shared answers match the direct check everywhere round the test spot")
	var spot := Vector2(3.6, -3.6)
	check(not b._is_blocked_shared(spot), "the spot is free before the new wall")
	var w2 := StaticBody3D.new()
	var s2 := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3, 4, 3)
	s2.shape = bx
	w2.add_child(s2)
	main.add_child(w2)
	w2.global_position = Vector3(spot.x, 2, spot.y)
	await wait(2)
	check(b._is_blocked_shared(spot), "a wall placed afterwards is solid at once for routes (no stale answer)")
	var gen := main.get_node_or_null("Generated")
	if gen and gen.terrain and gen.terrain.terrain:
		var t = gen.terrain.terrain
		var isl: Dictionary = t.islands[t.islands.size() - 1]
		var worst := 0.0
		for i in 200:
			var px := float(isl.pos[0]) + sin(i * 1.7) * float(isl.radius) * 0.6
			var pz := float(isl.pos[1]) + cos(i * 2.3) * float(isl.radius) * 0.6
			var step: float = maxf(absf(t.height(px + 0.3, pz) - t.height(px - 0.3, pz)), absf(t.height(px, pz + 0.3) - t.height(px, pz - 0.3)))
			if step > 1.0:
				continue  # (a river's cut bank: the ground itself jumps there, no grid can blend a sheer step)
			worst = maxf(worst, absf(t.height_fast(px, pz) - t.height(px, pz)))
		check(worst < 0.25, "remembered terrain height stays close to the real one (worst %.3f m over 200 points)" % worst)
