extends "res://tests/test_base.gd"
## NOT headless: one aerial shot of the start island from the sea (checks the far sea ring). -- /abs/out.png
func _init() -> void:
	scene_path = "res://src/view/main.tscn"
func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	Engine.max_fps = 30
	var gen := main.get_node("Generated")
	var isl: Dictionary = gen.world.islands[0]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var far := gen.get_node_or_null("FarSea")
	print("FARSEA ", far, " ", far.global_position if far else "-", " vis ", far.visible if far else "-")
	var cam := Camera3D.new()
	cam.far = 8000.0
	main.add_child(cam)
	main.get_node("HUD").visible = false
	await wait(100)
	var out := c + Vector2(0, 1) * (float(isl.radius) + 650.0)
	cam.current = true
	cam.global_position = Vector3(out.x, 90.0, out.y)
	cam.look_at(Vector3(c.x, float(isl.peak) * 0.35, c.y))
	await wait(60)
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
