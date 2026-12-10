extends "res://tests/test_base.gd"
## M1.1 save/load: save -> change everything -> load = identical. Plus physics after load, the boat
## case, broken/newer save files, and the data-file checker.

const Save := preload("res://src/sim/save.gd")
const Validate := preload("res://src/sim/validate.gd")
const PATH := "user://test_save.json"


func run() -> void:
	var saves: Node = root.get_node("SaveGame")  # autoload (name unknown to --script files)
	var mira: Node = main.get_node("Mira")
	var rook: Node = main.get_node("Rook")
	await wait(30)

	# 0. Data checker: the real files are clean, and broken data is caught with a clear message.
	check(Validate.check_all().is_empty(), "all data files pass the checker %s" % str(Validate.check_all()))
	var bad_dialogue := {"start": [{"node": "hello"}], "nodes": {"hello": {"text": "Hi", "choices": [{"text": "Go", "next": "nowhere"}]}}}
	check("\n".join(Validate.check_dialogue(bad_dialogue, "x")).contains("missing node \"nowhere\""), "checker catches a choice pointing to a missing node")
	check("\n".join(Validate.check_npc({"id": "x"}, "x")).contains("missing \"max_health\""), "checker catches a missing NPC stat")

	# 1. Set a recognizable state, save it.
	for npc in get_nodes_in_group("npc"):
		npc.set_physics_process(false)  # freeze brains so only save/load moves things
	player.global_position = Vector3(3, 0, 5)
	player.health.current = 60
	mira.memory.remember("promised_help", "player", 10)
	mira.memory.remember("hit_me", "player", -15)
	mira.health.current = 30
	rook.global_position = Vector3(106, 0, 2)
	boat.global_position = Vector3(10, boat.global_position.y, -45)
	boat.rotation.y = 0.7
	await wait(2)
	var saved_player: Vector3 = player.global_position
	var saved_boat: Vector3 = boat.global_position
	var saved_rook: Vector3 = rook.global_position
	check(saves.save_game(PATH) == "Saved", "save writes a file")
	check(not FileAccess.file_exists(PATH + ".tmp"), "save is written safely (no leftover temp file)")
	check(int(Save.read(PATH).get("save_version", 0)) == Save.VERSION, "save has save_version %d" % Save.VERSION)

	# 2. Change everything.
	player.global_position = Vector3(-5, 0, -5)
	player.health.heal_full()
	mira.memory.entries.clear()
	mira.health.heal_full()
	main.get_node("Tess").memory.remember("insulted", "player", -20)
	rook.global_position = Vector3(112, 0, 8)
	boat.global_position = Vector3(-20, boat.global_position.y, -60)
	boat.rotation.y = -1.0
	await wait(2)

	# 3. Load: identical to the save.
	check(saves.load_game(PATH) == "Loaded", "load reads the file")
	check(player.global_position.distance_to(saved_player) < 0.01 and player.health.current == 60, "player position + health restored")
	check(mira.memory.has("promised_help") and mira.memory.opinion_of("player") == -5 and mira.health.current == 30, "Mira's memories (incl. AI-talk events) + health restored")
	check(main.get_node("Tess").memory.entries.is_empty(), "memories made after the save are gone")
	check(rook.global_position.distance_to(saved_rook) < 0.01, "Rook's position restored")
	check(boat.global_position.distance_to(saved_boat) < 0.01 and absf(boat.rotation.y - 0.7) < 0.001, "boat position + heading restored")

	# 4. Physics after load: everyone lands on the ground, the boat floats at its exact height.
	for npc in get_nodes_in_group("npc"):
		npc.set_physics_process(true)
	await wait(60)
	check(player.is_on_floor() and absf(player.global_position.y) < 0.1, "loaded player stands on the ground (y=%.2f)" % player.global_position.y)
	check(absf(boat.global_position.y + 0.3) < 0.01, "loaded boat stays at water height (y=%.2f)" % boat.global_position.y)
	check(rook.is_on_floor() and absf(rook.global_position.y) < 0.1, "loaded Rook stands on the ground (y=%.2f)" % rook.global_position.y)

	# 4b. Loading while someone is knocked out: they stand up where the save says, and their old
	#     "get back up at home" timer doesn't teleport them later.
	var brawler: Node = main.get_node("Brawler")
	brawler.set_physics_process(false)
	brawler.global_position = brawler._home + Vector3(4, 0, 0)  # NOT home, or a stray get-up would look the same
	await wait(2)
	saves.save_game(PATH)
	var brawler_saved: Vector3 = Save.vec_from(Save.read(PATH).characters.Brawler.position, Vector3.ZERO)
	brawler.take_hit(999, brawler.global_position + Vector3.FORWARD, 0.0)
	check(brawler.knocked_out, "Brawler knocked out before loading")
	saves.load_game(PATH)
	check(not brawler.knocked_out, "loading stands him back up")
	brawler.set_physics_process(false)  # hold still so only a stray timer could move him
	await create_timer(5.0).timeout  # longer than his respawn_time (4 s)
	check(brawler.global_position.distance_to(brawler_saved) < 0.1, "the old get-up timer was cancelled (stayed at the loaded spot)")
	brawler.set_physics_process(true)

	# 5. Saved while sailing -> loads back aboard, even after walking away.
	await remove_npcs()
	boat.global_position = Vector3(0, boat.global_position.y, -40)
	boat.rotation.y = 0.0
	player.global_position = Vector3(0, 0, -38)
	await wait(5)
	player._toggle_boat()
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	await wait(30)
	var sailed_to: Vector3 = boat.global_position
	saves.save_game(PATH)
	player._toggle_boat()
	player.global_position = Vector3.ZERO
	boat.global_position = Vector3(30, boat.global_position.y, -70)
	await wait(5)
	saves.load_game(PATH)
	await wait(10)
	check(player._boat == boat and boat.global_position.distance_to(sailed_to) < 0.5, "saved at sea -> loads back aboard the boat where it was")
	check(absf(boat._speed) < 0.01, "a loaded boat starts still")
	player._toggle_boat()

	# 6. Broken or newer saves are refused and change nothing.
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var before: Vector3 = player.global_position
	check(saves.load_game(PATH).contains("damaged") and player.global_position == before, "a damaged save is refused, nothing changes")
	Save.write(PATH, {"player": {}})
	f = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"save_version": 99}))
	f.close()
	check(saves.load_game(PATH).contains("newer"), "a save from a newer game version is refused")
	check(saves.load_game("user://nope.json").contains("no save"), "loading with no save says so")

	# 7. Hand-edited garbage inside a valid save can't break things.
	Save.write(PATH, {"player": {"position": "here", "health": 9999}, "boats": {"Boat": {"position": [99999, 0, 99999]}}})
	saves.load_game(PATH)
	check(player.health.current == player.health.maximum, "an impossible health value is clamped")
	check(Vector2(boat.global_position.x, boat.global_position.z).length() <= 100700.01, "a boat saved off the map is pulled back inside the world")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
