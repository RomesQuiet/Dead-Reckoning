extends SceneTree
## The player's real path: main menu -> "New game" -> the generated world. Several random seeds.
## (test_base.gd loads a scene directly, which skipped this path; a bug hid here.)

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + message)
	if not ok:
		_failed = true


func _run() -> void:
	root.get_node("Settings").reset_to_defaults()
	load("res://src/view/world_gen.gd").population_max = 20000  # as in test_base: 4 full worlds of 600k people ran out of time
	var saves := root.get_node("SaveGame")
	saves.slot_dir = "user://test_slots/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(saves.slot_dir))
	for f in DirAccess.get_files_at(saves.slot_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saves.slot_dir + f))
	for attempt in 2:  # each world takes ~3 min to build on the dev Mac: 4 ran past the time limit
		change_scene_to_file("res://src/view/menu/main_menu.tscn")
		for i in 10:
			await physics_frame
		current_scene.new_game()  # the "New game" button
		for i in 120:
			await physics_frame
		var player: Node3D = current_scene.get_node("Player")
		var gen: Node = current_scene.get_node("Generated")
		var start: Dictionary = gen.world.islands[0]
		var flat := Vector2(player.global_position.x, player.global_position.z)
		check(start.get("id") == "start" and flat.length() < start.radius * 0.8 and player.global_position.y > 0.5 and player.is_on_floor(),
			"seed %d: you begin standing on the start island (pos %s, island %.0f m)" % [root.get_node("World").world_seed, str(player.global_position), start.radius])
	print("RESULT: " + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)
