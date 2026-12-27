extends "res://tests/test_base.gd"
## NOT headless: one picture of each kind of weather, on land and at sea: -- /abs/prefix (PRESET, SMALL_WORLD=2, through tests/hidden.ps1)

func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var gen: Node = main.get_node("Generated")
	var sky: Node = gen.sky
	var world: Node = root.get_node("World")
	root.get_node("Settings").path = "user://test_settings.json"
	root.get_node("Settings").set_value("preset", OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high")
	root.size = Vector2i(960, 540)
	main.get_node("HUD").visible = false
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	var t: Dictionary = gen.world.islands[0].towns[0]
	var m := Vector3(t.pos[0], gen.terrain.terrain.height(t.pos[0], t.pos[1]), t.pos[1])
	await wait(200)
	for place: String in ["land", "sea"]:
		for what: Array in [["clear", 10.0], ["drizzle", 14.0], ["storm", 15.0], ["bolt", 15.0], ["bow", 17.2], ["mist", 6.8], ["snow", 11.0]]:
			sky.force_weather = {"bolt": "storm", "bow": "clear", "mist": "clear", "snow": "rain"}.get(what[0], what[0])
			world.clock.minutes = 1440.0 + what[1] * 60.0
			sky._wet = 1.0 if what[0] == "bow" else 0.0
			gen.world.islands[0].biome = "snowy" if what[0] == "snow" else "temperate"
			world.wind_locked = what[0] == "mist"
			world.wind = Vector2(0.1, 0.1) if what[0] == "mist" else world.wind
			cam.global_position = m + Vector3(20, 3.0, 24) if place == "land" else Vector3(m.x + 900.0, 4.0, m.z)
			player.global_position = m + Vector3.UP if place == "land" or what[0] == "snow" else Vector3(m.x + 890.0, 0.0, m.z)
			var sun: Vector3 = sky._sun.global_basis.z
			sky.apply(true)
			sun = sky._sun.global_basis.z
			cam.look_at(cam.global_position + (Vector3(-sun.x, 0.12, -sun.z) if what[0] == "bow" else Vector3(-1, 0.06, -1)))
			await wait(70)
			sky._wet = 1.0 if what[0] == "bow" else sky._wet
			sky.apply(true)
			if what[0] == "bolt":
				sky.strike(cam.global_position - cam.global_basis.z * 1100.0 - Vector3.UP * cam.global_position.y, true)
				await wait(2)
			RenderingServer.force_draw()
			root.get_texture().get_image().save_jpg("%s_%s_%s.jpg" % [out, place, what[0]])
