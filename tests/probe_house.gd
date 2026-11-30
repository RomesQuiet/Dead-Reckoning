extends "res://tests/test_base.gd"
## NOT headless: walk in through a generated house's door (physics check), screenshot outside + inside.
## Godot --path . --script tests/probe_house.gd -- /path/door.png /path/inside.png


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var house: Node3D = main.get_node("Generated").find_children("GenHouse*", "StaticBody3D", true, false)[0]
	var door := house.global_basis.z  # the door is in the wall facing local +Z (island_builder.gd)
	player.global_position = house.global_position + door * 9.0 + Vector3(0, 1.0, 0)
	player._yaw = house.global_rotation.y  # forward = -Z of the yaw: straight at the door
	player._apply_camera_rotation()
	await wait(120)
	root.get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://door.png")
	Input.action_press("move_forward")
	await wait(150)
	Input.action_release("move_forward")
	await wait(30)
	var local := house.to_local(player.global_position)
	print("player in house frame: %s  (inside if |x|,|z| < 3.5)" % local)
	check(absf(local.x) < 3.5 and absf(local.z) < 3.5 and local.y > -0.5, "you walk in through the door and stand on the floor")
	root.get_texture().get_image().save_png(args[1] if args.size() > 1 else "user://inside.png")
