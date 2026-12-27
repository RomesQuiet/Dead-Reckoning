extends "res://tests/test_base.gd"
## NOT headless: a town from further and further off (2026-12-27: houses went black from afar).
## Godot --path . --script tests/probe_far_house.gd -- /abs/prefix [hour]. Saves prefix_<metres>.png


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var args := OS.get_cmdline_user_args()
	main.get_node("HUD/CheatConsole").run("time %s; weather clear; god" % (args[1] if args.size() > 1 else "10"))
	if OS.get_environment("PRESET") != "":
		var settings: Node = root.get_node("Settings")
		settings.path = "user://probe_settings.json"
		settings.set_value("preset", OS.get_environment("PRESET"))
		settings.apply_scene(main)
	var isl: Dictionary = gen.world.islands[int(OS.get_environment("ART_ISLAND")) if OS.get_environment("ART_ISLAND") != "" else 1]
	var town: Dictionary = isl.towns[0]
	var tp := Vector2(town.pos[0], town.pos[1])
	var c := Vector2(isl.pos[0], isl.pos[1])
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 45.0
	main.add_child(cam)
	cam.current = true
	(main.get_node("HUD") as CanvasLayer).visible = false
	player.visible = false
	player.set_physics_process(false)
	var way := (c - tp).normalized() if c.distance_to(tp) > 5.0 else Vector2(1, 0)
	for d: float in [35.0, 52.0, 70.0, 110.0, 170.0, 260.0]:
		var at := tp + way * d
		var y: float = maxf(t.height(at.x, at.y), 0.0) + (9.0 + d * 0.06 if OS.get_environment("LOW") == "" else 2.4)
		player.global_position = Vector3(at.x, y - 1.0, at.y)
		cam.global_position = Vector3(at.x, y, at.y)
		cam.look_at(Vector3(tp.x, float(town.height) + 3.0, tp.y))
		if d == 35.0:
			gen.stream_props(tp, 100000)
		await create_timer(6.0 if d == 35.0 else 2.5).timeout
		for k in 2:  # and one step to the side: what flickers?
			cam.global_position += cam.global_basis.x * 1.3 * k
			await wait(8)
			RenderingServer.force_draw()
			root.get_viewport().get_texture().get_image().save_png("%s_%d%s.png" % [args[0], int(d), "ab"[k]])
	print("PROBE done")
