extends "res://tests/test_base.gd"
## NOT headless: how the open sea looks (2026-12-13, developer: "the water doesn't look natural").
## Godot --path . --script tests/probe_sea_look.gd -- /abs/prefix   (saves prefix_fresh.png, _light.png, _low.png, _coast.png)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://sea"
	var Waves: GDScript = load("res://src/sim/waves.gd")
	var isl: Dictionary = gen.world.islands[0]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var out := c + Vector2(float(isl.radius) + 700.0, 0.0)
	var cam := Camera3D.new()
	cam.far = 6000.0
	main.add_child(cam)
	cam.current = true
	player.global_position = Vector3(out.x, -1.7, out.y)
	await wait(120)
	for shot: Array in [["fresh", 1.0, 4.0, 40.0], ["light", 0.35, 4.0, 40.0], ["low", 1.0, 1.6, 25.0]]:
		Waves.locked_state = shot[1]
		cam.global_position = Vector3(out.x - 30.0, float(shot[2]), out.y)
		cam.look_at(Vector3(out.x + float(shot[3]), -0.4, out.y + 12.0))
		await wait(90)
		_close_menus()
		await wait(4)
		root.get_texture().get_image().save_png(prefix + "_" + str(shot[0]) + ".png")
	# The coast from the sea.
	Waves.locked_state = 0.8
	var off := c + Vector2(float(isl.radius) + 260.0, 40.0)
	player.global_position = Vector3(off.x, -1.7, off.y)
	cam.global_position = Vector3(off.x, 5.0, off.y)
	cam.look_at(Vector3(c.x, 0.0, c.y))
	await wait(150)
	_close_menus()
	await wait(4)
	root.get_texture().get_image().save_png(prefix + "_coast.png")
	Waves.locked_state = -1.0


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false
