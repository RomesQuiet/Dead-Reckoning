extends "res://tests/test_base.gd"
## NOT headless: what the water costs the graphics card, in five views, and with parts of it switched off one at a time.
## PRESET=low|high SMALL_WORLD=2 Godot --path . --resolution 1920x1080 --script tests/probe_seacost.gd  (through tests/hidden.ps1)

var gen: Node
var cam: Camera3D
var said := {}


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _ms(frames := 45) -> Vector2:
	var g: Array = []
	var c: Array = []
	for k in 12:
		await process_frame
	for k in frames:
		await process_frame
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
	g.sort()
	c.sort()
	return Vector2(g[g.size() / 2], c[c.size() / 2])


func run() -> void:
	gen = main.get_node("Generated")
	var set_: Node = root.get_node("Settings")
	var preset := OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high"
	for k: String in set_.PRESETS[preset]:
		set_.values[k] = set_.PRESETS[preset][k]
	set_.values.resolution_3d = set_.values.resolution_3d
	set_.apply()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	main.get_node("HUD/CheatConsole").run("time 15; weather clear")
	(main.get_node("HUD") as CanvasLayer).visible = false
	cam = Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	main.add_child(cam)
	await wait(420)
	cam.current = true
	var dock: Node3D = get_nodes_in_group("dock")[0]
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var out := (b - a).normalized()
	var side := out.cross(Vector3.UP)
	var beach := a + side * 45.0
	for k in 60:
		if gen.terrain.terrain.height(beach.x, beach.z) < 0.4:
			break
		beach += out * 2.0
	var views := {"beach": [beach - out * 9.0 + Vector3.UP * 3.0, beach + out * 20.0], "out to sea": [b + Vector3.UP * 3.0, b + out * 60.0], "low over it": [b + out * 60.0 + Vector3.UP * 1.0, b + out * 90.0 + Vector3.UP * 0.6], "from above": [b + out * 60.0 + Vector3.UP * 30.0, b + out * 75.0], "back to land": [b + out * 90.0 + Vector3.UP * 4.0, a + Vector3.UP * 4.0]}
	var water: Node3D = main.get_node("Water")
	var post: Environment = null
	for e: Node in main.find_children("*", "WorldEnvironment", true, false):
		post = e.environment
	for v: String in views:
		player.global_position = Vector3(views[v][0].x, 1.0, views[v][0].z)
		player.set_physics_process(false)
		cam.look_at_from_position(views[v][0], views[v][1])
		await wait(60)
		var all: Vector2 = await _ms()
		water.visible = false
		var none: Vector2 = await _ms()
		water.visible = true
		var row := "SEA %-13s %5.2f ms gpu (%.2f cpu) | water %.2f" % [v, all.x, all.y, all.x - none.x]
		if post:
			for what: String in ["ssr_enabled", "ssao_enabled", "volumetric_fog_enabled", "glow_enabled"]:
				var was: bool = post.get(what)
				if was:
					post.set(what, false)
					row += " | %s %.2f" % [what.replace("_enabled", ""), all.x - (await _ms(30)).x]
					post.set(what, true)
		var grass: Node3D = gen.get_node_or_null("Grass")
		if grass:
			grass.visible = false
			row += " | grass %.2f" % (all.x - (await _ms(30)).x)
			grass.visible = true
		var sun: DirectionalLight3D = main.get_node("Sun")
		var sh := sun.shadow_enabled
		if sh:
			sun.shadow_enabled = false
			row += " | shadow %.2f" % (all.x - (await _ms(30)).x)
			sun.shadow_enabled = true
		print(row)
		RenderingServer.force_draw()
		if OS.get_cmdline_user_args().size() > 0:
			root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], v.replace(" ", "_")], 0.9)
	check(true, "x")
