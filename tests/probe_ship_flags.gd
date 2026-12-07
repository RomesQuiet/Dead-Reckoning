extends "res://tests/test_base.gd"
## NOT headless: flags on other people's ships. Godot --path . --script tests/probe_ship_flags.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(120)
	root.get_node("Pause").close()
	var gen: Node = main.get_node("Generated")
	var view: Node = gen.order_view
	view.set_physics_process(false)
	var at: Vector3 = boat.global_position + Vector3(150, 0, 150)
	var seen := {}
	for e: Dictionary in gen.order.Nearby(at.x, at.z, 300000.0, root.get_node("World").clock.minutes):
		if seen.size() >= 3 or seen.has(e.ship):
			continue
		var s: Node3D = load("res://src/view/order_ship.gd").new()
		s.entry = e
		s.key = "probe%d" % seen.size()
		s.plan = {"kind": "moor", "pos": Vector2(at.x, at.z), "dir": Vector2.UP}
		view.add_child(s)
		s.set_physics_process(false)
		seen[e.ship] = true
		gen._fly_flags(s)
		var cam := Camera3D.new()
		main.add_child(cam)
		var size: float = s.hit_radius()
		cam.global_position = s.global_position + Vector3(size * 3.2, size * 1.4, 0)
		cam.look_at(s.global_position + Vector3.UP * size * 0.8)
		cam.current = true
		root.get_node("SaveGame").announce("News in Test Isle", "The sea rulers Old Bram and Red Anne are at war over Gull Rock.")
		await wait(20)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%d.png" % [OS.get_cmdline_user_args()[0], seen.size()])
		cam.queue_free()
		s.free()
