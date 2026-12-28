extends "res://tests/test_base.gd"
## NOT headless: the title screen's backdrop (2026-12-16): your boat at the start island in the evening sun, no HUD.
## Godot --path . --script tests/probe_title.gd -- /abs/out.png [hour] [angle] [turn] [metres]
## `turn` = how far the camera looks away from the boat (the menu fills the middle: the boat stands to one side).
## Then copy the best one to assets/ui/title.jpg (main_menu.gd shows it, slowly drifting).


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://title.png"
	main.get_node("HUD/CheatConsole").run("time %s; weather clear" % (args[1] if args.size() > 1 else "18"))
	var boat: Node3D = get_first_node_in_group("boat")
	(main.get_node("HUD") as CanvasLayer).visible = false
	player.visible = false
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 55.0
	main.add_child(cam)
	cam.current = true
	var a := deg_to_rad(float(args[2]) if args.size() > 2 else 210.0)
	var at := boat.global_position + Vector3(cos(a), 0, sin(a)) * (float(args[4]) if args.size() > 4 else 26.0)
	cam.global_position = Vector3(at.x, 3.2, at.z)
	cam.look_at(boat.global_position + Vector3(0, 5.5, 0))
	cam.rotate_y(deg_to_rad(float(args[3]) if args.size() > 3 else 27.0))
	await wait(240)
	for n: Node in root.find_children("*", "", true, false):  # no name tags or health bars in the picture (ships make theirs late)
		if n.get_script() == preload("res://src/view/head_tag.gd"):
			n.visible = false
	# drawn off screen at 4K, whatever size the window is (the title picture was 1280x720 and soft on a big screen)
	var big := SubViewport.new()
	big.size = Vector2i(3840, 2160)
	big.msaa_3d = Viewport.MSAA_4X
	big.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main.add_child(big)
	var eye := Camera3D.new()
	eye.far = cam.far
	eye.fov = cam.fov
	big.add_child(eye)
	eye.global_transform = cam.global_transform
	eye.current = true
	await wait(60)
	RenderingServer.force_draw()
	var shot := big.get_texture().get_image()
	if out.ends_with(".jpg"):
		shot.save_jpg(out, 0.92)
	else:
		shot.save_png(out)
	print("saved ", out, " ", shot.get_size())
