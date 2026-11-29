extends "res://tests/test_base.gd"
## NOT headless (needs a real window): real FPS + a screenshot for review.
## Godot --path . --script tests/probe_visual.gd -- /path/to/shot.png
## Not run by run_all.sh (that only runs test_*.gd).


func run() -> void:
	await wait(240)  # let shaders compile and FPS settle
	print("FPS: %d" % Engine.get_frames_per_second())
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://probe.png"
	root.get_texture().get_image().save_png(out)
	print("Saved screenshot: " + out)
