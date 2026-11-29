extends "res://tests/test_base.gd"
## NOT headless (needs a real window): real FPS + a screenshot for review.
## Godot --path . --script tests/probe_visual.gd -- /path/start.png [/path/harbor.png] [/path/town.png]
## Not run by run_all.sh (that only runs test_*.gd).


func run() -> void:
	await wait(240)  # let shaders compile and FPS settle
	print("FPS: %d" % Engine.get_frames_per_second())
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://probe.png"
	root.get_texture().get_image().save_png(out)
	print("Saved screenshot: " + out)
	if args.size() > 1:  # second shot: Harbor Isle with Rook and Tess
		player.global_position = Vector3(108, 0, 16)
		await wait(90)
		root.get_texture().get_image().save_png(args[1])
		print("Saved screenshot: " + args[1])
	if args.size() > 2:  # third shot: the start-island town from the south
		player.global_position = Vector3(4, 0, 27)
		await wait(90)
		root.get_texture().get_image().save_png(args[2])
		print("Saved screenshot: " + args[2])
