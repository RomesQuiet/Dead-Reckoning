extends "res://tests/test_base.gd"
## NPCs route around walls (src/sim/pathing.gd + character._toward): a brawler chasing you from behind a wall
## walks round its end and reaches you; it never ends up stuck against the wall.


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
