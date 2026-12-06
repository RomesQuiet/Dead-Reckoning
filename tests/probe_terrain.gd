extends "res://tests/test_base.gd"
## NOT headless: the ground's detail from the shore, a hill, and high up (ADR: terrain rings, 2026-12-06).
## Godot --path . --script tests/probe_terrain.gd -- /abs/prefix
var n := 0


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _snap(prefix: String, what: String) -> void:
	await wait(4)
	for _k in 3:
		RenderingServer.force_draw()
	n += 1
	root.get_texture().get_image().save_png("%s_%02d_%s.png" % [prefix, n, what])
	print("SHOT ", what)


func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	Engine.max_fps = 30
	var prefix: String = OS.get_cmdline_user_args()[0]
	var gen := main.get_node("Generated")
	await wait(90)
	var big := {}
	for isl: Dictionary in gen.world.islands:
		if float(isl.radius) > float(big.get("radius", 0.0)):
			big = isl
	var c := Vector2(big.pos[0], big.pos[1])
	var from := c + Vector2(float(big.radius) * 0.55, 0)  # a spot inland on the big island
	var cam := Camera3D.new()
	cam.far = 9000.0
	main.add_child(cam)
	var h: float = gen.terrain.terrain.height(from.x, from.y)
	player.global_position = Vector3(from.x, h + 3.0, from.y)
	gen.terrain.stream_around(from, 999)
	for k in 500:  # (the game does one tile a few frames: fill the rings at once)
		if not gen.terrain.stream_rings(from):
			break
	await wait(20)
	for view in [["ground", 6.0, 0.0, 120.0], ["hills", 40.0, 0.0, 1400.0], ["high", 400.0, 0.0, 3000.0]]:
		var dir := Vector2(-1, 0)
		var look := from + dir * float(view[3])
		cam.global_position = Vector3(from.x, h + float(view[1]), from.y)
		cam.look_at(Vector3(look.x, gen.terrain.terrain.height(look.x, look.y) + 5.0, look.y), Vector3.UP)
		cam.make_current()
		await _snap(prefix, String(view[0]))
