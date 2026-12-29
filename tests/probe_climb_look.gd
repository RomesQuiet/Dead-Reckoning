extends "res://tests/test_base.gd"
## Pictures of you climbing a house and a cliff, seen from the side. -- /abs/prefix


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func run() -> void:
	var prefix: String = OS.get_cmdline_user_args()[0]
	await wait(200)
	await remove_npcs([])
	if OS.get_environment("CLIFF") != "":
		var gen: Node = main.get_node("Generated")
		var c := Vector3(1364.931, 49.53681, 1755.928)  # (SMALL_WORLD=4: a slope of 64 degrees, found by probe_climbs)
		player.set_physics_process(false)
		player.global_position = c
		gen.terrain.stream_around(Vector2(c.x, c.z), 999)
		await wait(240)
		gen.terrain.stream_around(Vector2(c.x, c.z), 999)
		var ground: RefCounted = gen.terrain.terrain
		var up: Vector2 = player._rise(ground, Vector2(c.x, c.z)).normalized()
		player.global_position = c + Vector3.UP * 0.05
		player._yaw = atan2(-up.x, -up.y)
		player.set_physics_process(true)
		root.get_node("World").clock.minutes = 11 * 60.0
		await film(prefix, Vector3(-up.x, 0, -up.y))
		return
	var h: Node3D = get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half") and str(b.name).begins_with("GenHouse"))[0]
	var half: Vector3 = h.get_meta("half")
	var n := (h.global_basis * Vector3(1, 0, 0)).normalized()
	var at: Vector3 = h.global_transform * Vector3(half.x + 0.75, 0.3, half.z * -0.5)
	player.global_position = at
	player._yaw = atan2(n.x, n.z)
	player._face(-n, 1.0)
	root.get_node("World").clock.minutes = 11 * 60.0
	await wait(60)
	await film(prefix, n)


func film(prefix: String, n: Vector3) -> void:
	var cam := Camera3D.new()
	cam.fov = 45.0
	main.add_child(cam)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await wait(3)
	Input.action_release("jump")
	var side := n.cross(Vector3.UP).normalized()
	for i in 16:
		await wait(14)
		player.stamina = 100.0
		if i == 6:
			Input.action_release("move_forward")
		if i == 8:
			Input.action_press("move_right")
		if i == 10:
			Input.action_release("move_right")
			Input.action_press("move_forward")
		if i % 2 == 0:
			cam.global_position = player.global_position + side * 2.6 + n * 2.0 + Vector3.UP * 1.3
		else:
			cam.global_position = player.global_position + n * 3.6 + Vector3.UP * 1.0
		cam.look_at(player.global_position + Vector3.UP * 0.9)
		cam.make_current()
		await process_frame
		await process_frame
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png("%s_%02d.png" % [prefix, i])
		print("shot ", i, " active ", player.climb.active, " over ", player.climb._over, " y ", player.global_position.y)
