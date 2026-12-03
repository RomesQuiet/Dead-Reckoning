extends "res://tests/test_base.gd"
## NOT headless: close-ups of generated people in the REAL game's light (skin, hair, fabric).
## Godot --path . --script tests/probe_people.gd -- /abs/prefix [island index]   -> prefix_0.png .. prefix_2.png (3 nearest to the player, camera on the lit side)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(120)
	var gen: Node = main.get_node("Generated")
	if OS.get_cmdline_user_args().size() > 1:  # 2nd argument: an island index to visit first (its culture dresses its people)
		var town: Dictionary = gen.world.islands[int(OS.get_cmdline_user_args()[1])].towns[0]
		player.global_position = Vector3(town.pos[0], float(town.height) + 1.0, town.pos[1])
		gen.terrain.stream_around(Vector2(town.pos[0], town.pos[1]), 999)
		await wait(240)
	var folks: Array = root.get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.visible)
	folks.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 35
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://people"
	for i in mini(3, folks.size()):
		var who: Node3D = folks[i]
		var head := who.global_position + Vector3(0, 1.55, 0)
		var sun: Node3D = main.get_node("Sun")
		var toward: Vector3 = Vector3(sun.global_transform.basis.z.x, 0, sun.global_transform.basis.z.z).normalized()  
		toward = -toward  # the side the sun's light reaches faces from (the shadows fall the other way)
		cam.global_position = head + toward * 2.6 + Vector3(0, 0.15, 0)
		cam.look_at(head - Vector3(0, 0.25, 0))
		cam.current = true
		await wait(40)
		root.get_texture().get_image().save_png("%s_%d.png" % [prefix, i])
		print("Saved %s_%d.png (%s, %s)" % [prefix, i, who.name, who.stats.get("model", "")])
