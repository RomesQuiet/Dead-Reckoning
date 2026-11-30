extends SceneTree
## NOT headless: main menu -> New game in a real window; prints where you are and saves a screenshot.
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	root.get_node("SaveGame").slot_dir = "user://test_slots/"
	change_scene_to_file("res://src/view/menu/main_menu.tscn")
	for i in 30:
		await process_frame
	current_scene.new_game()
	for i in 20:
		await process_frame
		var p: Node3D = current_scene.get_node_or_null("Player")
		if p and i % 4 == 0:
			print("frame %d player %s floor %s" % [i, str(p.global_position), p.is_on_floor()])
	for i in 200:
		await process_frame
	var p: Node3D = current_scene.get_node("Player")
	print("after 220 frames: player %s floor %s chunks %d" % [str(p.global_position), p.is_on_floor(), current_scene.get_node("Generated").terrain.chunk_count()])
	var args := OS.get_cmdline_user_args()
	root.get_texture().get_image().save_png(args[0])
	quit()
