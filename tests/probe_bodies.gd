extends "res://tests/test_base.gd"
## NOT headless: a body on the ground, then someone carrying it.
## Godot --path . --script tests/probe_bodies.gd -- /abs/prefix  -> _lying.png, _carried.png


func _shot(shot: String) -> void:
	RenderingServer.force_draw()  # (macOS barely draws a window hidden behind others)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot])


func run() -> void:
	root.get_node("World").config.knockout_hours = 4.0
	await remove_npcs(["Brawler", "Mira"])
	await wait(120)
	root.get_node("Pause").close()  # (losing focus can open it)
	var victim: Node3D = main.find_child("Brawler", true, false)
	var mira: Node3D = main.find_child("Mira", true, false)
	mira.set_physics_process(false)
	mira.global_position += Vector3(0, 0, 400)
	var spot: Vector3 = victim.global_position
	player.global_position = spot + Vector3(2.5, 0.2, 2.5)
	victim.take_hit(100000, spot + Vector3.RIGHT, 0.0)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = spot + Vector3(4, 4, 6)
	cam.look_at(spot)
	cam.current = true
	await wait(10)
	victim.kill()
	await wait(150)
	_shot("lying")
	mira.global_position = spot + Vector3(-6, 0.3, 0)
	mira.set("_home", mira.global_position + Vector3(-30, 0, 0))
	mira.set("_routine", [])
	mira.set_physics_process(true)
	for i in 60 * 30:
		await physics_frame
		var box: Node = get_first_node_in_group("dialogue_box")
		if box.is_open():
			box.close()
		if mira.get("_holding"):
			break
	await wait(60)
	cam.global_position = mira.global_position + Vector3(3, 2.5, 4)
	cam.look_at(mira.global_position + Vector3.UP)
	await wait(2)
	_shot("carried")
