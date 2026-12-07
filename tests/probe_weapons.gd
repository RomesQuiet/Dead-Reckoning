extends "res://tests/test_base.gd"
## NOT headless: each weapon in your hand + the hotbar, and a pistol shot.
## Godot --path . --script tests/probe_weapons.gd -- /abs/prefix  -> _cutlass.png, _sabre.png, _pistol.png, _knife.png, _shot.png


func _shot(shot: String) -> void:
	RenderingServer.force_draw()  # (macOS barely draws a window hidden behind others)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot])


func run() -> void:
	await remove_npcs(["Brawler"])
	await wait(120)
	root.get_node("Pause").close()  # (losing focus can open it)
	player.bag = {"knife": 1, "club": 1, "cutlass": 1, "sabre": 1, "pistol": 1, "shot": 12}
	var game_cam := root.get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	main.add_child(cam)
	for id: String in ["knife", "cutlass", "sabre", "pistol"]:
		player.select_weapon(id)
		await wait(50)
		var model: Node3D = player.get_node("Model")
		cam.global_position = player.global_position + model.global_basis * Vector3(1.4, 1.5, -1.8)
		cam.look_at(player.global_position + Vector3.UP * 1.0)
		cam.current = true
		await wait(3)
		_shot(id)
	game_cam.current = true
	var foe: Node3D = main.find_child("Brawler", true, false)
	var aim := -game_cam.global_basis.z
	foe.set_physics_process(false)
	foe.global_position = player.global_position + Vector3(aim.x, 0, aim.z).normalized() * 10.0
	await wait(20)
	player._try_shoot(player.held())
	await wait(5)
	_shot("shot")
