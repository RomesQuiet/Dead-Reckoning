extends "res://tests/test_base.gd"
## NOT headless: pass 1 of the title screen's video (2027-01-02): the evening sea by your boat, from a camera that never moves.
## tests/hidden.ps1 -Line "--path . --fixed-fps 30 --script tests/probe_menu_video.gd -- C:/tmp/frames [hour] [angle] [turn] [metres]"
## Pass 2 (probe_menu_loop.gd) turns the frames into assets/ui/title.ogv.

const FRAMES := 780  ## 26 s at 30 a second: 24 s of loop and 2 s to fade its end into its start


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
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
	var big := SubViewport.new()
	big.size = Vector2i(1920, 1080)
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
	for e: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		e.environment.glow_enabled = false  # (single far pixels bloomed into white blobs)
	var tag := preload("res://src/view/head_tag.gd")
	for k in FRAMES:
		for n: Node in root.find_children("*", "", true, false) if k % 90 == 0 else []:  # no name tags in the picture
			if n.get_script() == tag:
				n.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		big.get_texture().get_image().save_jpg("%s/%04d.jpg" % [args[0], k], 0.95)
	print("saved ", FRAMES, " frames")

