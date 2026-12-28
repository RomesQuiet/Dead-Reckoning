extends SceneTree
## NOT headless: times a New game and then a Continue the way the title screen runs them, and saves a picture of the
## loading screen. With DR_LOAD_LOG=1 every step of the bar is printed with its time. Never run it on your own saves:
## give it its own APPDATA folder.
## Godot --path . --script tests/probe_loading.gd -- /abs/loading.png


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var loading: Node = root.get_node("Loading")
	for round: String in ["new", "continue"]:
		if current_scene:
			current_scene.queue_free()
			current_scene = null
		await process_frame
		var menu: Node = load("res://src/view/menu/main_menu.tscn").instantiate()
		root.add_child(menu)
		current_scene = menu
		for i in 20:
			await process_frame
		var from := Time.get_ticks_msec()
		print("ROUND ", round, " ", from)
		if round == "new":
			menu.new_game()
		else:
			menu.continue_game()
		await process_frame
		await process_frame
		while get_first_node_in_group("world_gen") == null or loading.visible:
			await process_frame
		print("ROUND ", round, " took ", Time.get_ticks_msec() - from, " ms")
		for i in 60:
			await process_frame
		if round == "new":
			print(root.get_node("SaveGame").save_game())
	loading.step("Raising the mountains and digging the rivers", 0.58)
	for i in 4:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out)
	quit()
