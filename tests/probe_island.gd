extends "res://tests/test_base.gd"
## NOT headless: M2.1 big islands. Screenshots + FPS: in the biggest island's town, and from the sea.
## Godot --path . --script tests/probe_island.gd -- /path/town.png /path/sea.png


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var big: Dictionary = gen.world.islands[0]
	for isl: Dictionary in gen.world.islands:
		if isl.radius > big.radius:
			big = isl
	var town: Dictionary = big.towns[0]
	var args := OS.get_cmdline_user_args()
	print("Biggest island: %s, %.1f km across, peak %.0f m" % [big.name, big.radius * 2.0 / 1000.0, big.peak])
	# In town, looking inland (toward the island's middle).
	var to_mid := (Vector2(big.pos[0], big.pos[1]) - Vector2(town.pos[0], town.pos[1])).normalized()
	player.global_position = Vector3(town.pos[0], float(town.height) + 1.0, town.pos[1])
	player._yaw = atan2(-to_mid.x, -to_mid.y)  # camera looks along -Z of its yaw: toward the middle
	player._apply_camera_rotation()
	await wait(300)
	print("FPS in town: %d  (chunks %d)" % [Engine.get_frames_per_second(), gen.terrain.chunk_count()])
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://town.png")
	# From the sea, 700 m out, looking at the island.
	var out := Vector2(big.pos[0], big.pos[1]) - to_mid * (float(big.radius) + 700.0)
	player.global_position = Vector3(out.x, 0.5, out.y)
	await wait(300)
	print("FPS at sea: %d  (chunks %d)" % [Engine.get_frames_per_second(), gen.terrain.chunk_count()])
	root.get_texture().get_image().save_png(args[1] if args.size() > 1 else "user://sea.png")
