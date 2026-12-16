extends "res://tests/test_base.gd"
## NOT headless: the title screen's backdrop (2026-12-16): your boat at the start island in the evening sun, no HUD.
## Godot --path . --script tests/probe_title.gd -- /abs/out.png [hour] [angle degrees]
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
	var at := boat.global_position + Vector3(cos(a), 0, sin(a)) * 26.0
	cam.global_position = Vector3(at.x, 3.2, at.z)
	cam.look_at(boat.global_position + Vector3(0, 5.5, 0))
	await wait(240)
	for n: Node in root.find_children("*", "", true, false):  # no name tags or health bars in the picture (ships make theirs late)
		if n.get_script() == preload("res://src/view/head_tag.gd"):
			n.visible = false
	await wait(3)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
