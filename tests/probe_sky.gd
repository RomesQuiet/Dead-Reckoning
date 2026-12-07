extends "res://tests/test_base.gd"
## NOT headless: the town at several hours and weathers. Godot --path . --script tests/probe_sky.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(150)
	root.get_node("Pause").close()
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = player.global_position + Vector3(24, 17, 24)
	cam.look_at(player.global_position + Vector3(0, 3, 0))
	cam.current = true
	for shot: Array in [[6.2, "clear", "dawn"], [12.0, "clear", "noon"], [18.4, "cloudy", "evening"], [23.0, "clear", "night"], [13.0, "rain", "rain"]]:
		world.clock.minutes = 1440.0 + float(shot[0]) * 60.0
		gen.sky.force_weather = shot[1]
		gen.sky.apply(true)
		gen.sky.move_clouds(cam.global_position)
		gen.sky.light_lamps(player.global_position)
		await wait(40)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot[2]])
