extends SceneTree
## NOT headless: screenshot of the title screen. Godot --path . --script tests/probe_menu.gd -- /abs/menu.png
func _initialize() -> void:
	var m: Node = load("res://src/view/menu/main_menu.tscn").instantiate()
	root.add_child(m)
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
