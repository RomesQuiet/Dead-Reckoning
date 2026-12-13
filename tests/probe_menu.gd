extends SceneTree
## NOT headless: screenshots of the title screen, its Settings (Graphics: the longest category, it scrolls) and the
## New world page. Godot --path . --script tests/probe_menu.gd -- /abs/menu.png  (also saves menu_settings.png, menu_new.png)
func _initialize() -> void:
	var m: Node = load("res://src/view/menu/main_menu.tscn").instantiate()
	root.add_child(m)
	for i in 30:
		await process_frame
	var out: String = OS.get_cmdline_user_args()[0]
	root.get_texture().get_image().save_png(out)
	m._show_settings("graphics")
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out.get_basename() + "_settings.png")
	m._build()
	await process_frame
	m._show_new_world()
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png(out.get_basename() + "_new.png")
	quit()
