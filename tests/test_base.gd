extends SceneTree
## Base for headless tests: subclasses override run() and use wait() / check().
## Run one:  Godot --headless --path . --script tests/test_x.gd
## Run all:  tests/run_all.sh

## Tests run in the TEST WORLD: the old hand-made starter islands + cast (Mira, Rook, Tess, Brawlers) at known
## spots, plus the generated islands. The real game (src/view/main.tscn) is fully generated; test_start.gd uses it.
var scene_path := "res://tests/fixtures/handmade_world.tscn"
var main: Node
var player: CharacterBody3D
var boat: CharacterBody3D
var _failed := false


func _initialize() -> void:
	AudioServer.set_bus_mute(0, true)  # (2026-12-17, developer: no music or sound from test runs while they use the PC)
	_start.call_deferred()


func _start() -> void:
	root.get_node("Settings").reset_to_defaults()  # English, AI auto, depth light: a player's settings can't change results
	root.get_node("Settings").values.talk_choices = "all"  # old tests pick choices by number; test_talk_choices covers the others
	var saves := root.get_node("SaveGame")
	load("res://src/view/terrain_cache.gd").dir = "user://test_terrain"
	saves.slot_dir = "user://test_slots/"  # never touch (or die into) the player's real saves
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(saves.slot_dir))
	for f in DirAccess.get_files_at(saves.slot_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saves.slot_dir + f))
	load("res://src/view/world_gen.gd").population_max = int(OS.get_environment("POPULATION_MAX")) if OS.get_environment("POPULATION_MAX") != "" else 20000  # the real game: 1,000,000

	main = load(scene_path).instantiate()
	root.add_child(main)
	player = main.get_node("Player")
	boat = main.get_node("Boat")
	await run()
	print("RESULT: " + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func run() -> void:
	pass


func wait(physics_frames: int) -> void:
	for i in physics_frames:
		await physics_frame


## Until the place where you stand is built and its people are up. Houses go up by time, not by frames (world_gen.gd PROPS_MS): on a busy
## PC a fixed number of frames finds a sleeping town. (In the game a loading screen covers it.)
func settled(most := 1800) -> void:
	var gen: Node = main.get_node("Generated")
	for i in most:
		await physics_frame
		if i > 30 and gen._waking.is_empty() and gen.ground_ready(player.global_position.x, player.global_position.z) \
				and gen._people.any(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_physics_processing()):
			break


func check(ok: bool, message: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + message)
	if not ok:
		_failed = true


## Somebody a test needs again, whole and on their feet, whatever was done to them (in the game nobody comes back: law 11).
func revive(npc: Node, at := Vector3.INF) -> void:
	npc._rise(at if at.is_finite() else npc.global_position)
	npc.health.heal_full()
	for m in ["beaten_day", "ran", "let_be", "struck_you", "struck_first", "counted", "crew_counted", "weighted"]:
		npc.remove_meta(m)


## Remove characters so they can't wander in and change the result. Keep the named ones.
func remove_npcs(keep: Array[String] = []) -> void:
	for npc in get_nodes_in_group("npc"):
		if not npc.name in keep:
			npc.queue_free()
	await wait(1)
