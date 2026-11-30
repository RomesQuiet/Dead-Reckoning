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
	print("Biggest island: %s, %.1f km across, peak %.0f m, biome %s, %d settlements" % [big.name, big.radius * 2.0 / 1000.0, big.peak, big.get("biome", "?"), big.towns.size()])
	for isl: Dictionary in gen.world.islands:
		print("  %s: %s, %s, %d settlements, %d people" % [isl.name, isl.get("biome", "?"), isl.template, isl.towns.size(), gen.world.people.filter(func(p: Dictionary) -> bool: return p.island == isl.name).size()])
	# In town, looking inland (toward the island's middle).
	var to_mid := (Vector2(big.pos[0], big.pos[1]) - Vector2(town.pos[0], town.pos[1])).normalized()
	player.global_position = Vector3(town.pos[0], float(town.height) + 1.0, town.pos[1])
	player._yaw = atan2(-to_mid.x, -to_mid.y)  # camera looks along -Z of its yaw: toward the middle
	player._apply_camera_rotation()
	await _settle()
	print("FPS in town: %d  (chunks %d)" % [Engine.get_frames_per_second(), gen.terrain.chunk_count()])
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://town.png")
	# From the sea, 700 m out, looking at the island.
	var out := Vector2(big.pos[0], big.pos[1]) - to_mid * (float(big.radius) + 700.0)
	player.global_position = Vector3(out.x, 0.5, out.y)
	await _settle()
	print("FPS at sea: %d  (chunks %d)" % [Engine.get_frames_per_second(), gen.terrain.chunk_count()])
	root.get_texture().get_image().save_png(args[1] if args.size() > 1 else "user://sea.png")
	# A hamlet inland (M2.6), looking back toward the town.
	if big.towns.size() > 1:
		var ham: Dictionary = big.towns[1]
		var back := (Vector2(town.pos[0], town.pos[1]) - Vector2(ham.pos[0], ham.pos[1])).normalized()
		var at := Vector2(ham.pos[0], ham.pos[1]) - back * float(ham.radius) * 1.8
		gen.terrain.stream_around(at, 999)
		player.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 1.5, at.y)
		player._yaw = atan2(back.x, back.y)
		player._apply_camera_rotation()
		await _settle()
		print("FPS by a hamlet: %d" % Engine.get_frames_per_second())
		root.get_texture().get_image().save_png(args[2] if args.size() > 2 else "user://hamlet.png")


## Waits for the ground to stream in; closes the pause menu if the window losing focus opened it.
func _settle() -> void:
	for k in 6:
		await wait(50)
		for m: Node in root.find_children("*", "CanvasLayer", true, false):
			if m.has_method("is_open") and m.has_method("close") and m.is_open():
				m.close()
		root.get_tree().paused = false
