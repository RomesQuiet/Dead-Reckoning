extends "res://tests/test_base.gd"
## 2026-12-28 (developer: "auto saves everytime a fight is finished or a quest is completed, or the player arrives to another island or
## enters an important building or town"): src/view/autosave.gd.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _made(auto: Node, n: int, frames := 900) -> bool:
	for i in frames:
		if auto.made >= n and not auto.busy():
			return true
		await wait(1)
	return false


func run() -> void:
	var saves: Node = root.get_node("SaveGame")
	var auto: Node = saves.auto
	var gen: Node = main.get_node("Generated")
	await wait(60)
	check(auto.made == 0 and auto.wish == "", "nothing is saved for no reason")
	auto.on = true
	await wait(60)
	check(auto.wish == "", "where you begin is no arrival (%s)" % auto.wish)

	# a quest done: a save, in the background, that is as good as any other
	player.coins = 4321
	preload("res://src/view/quest_world.gd").success(root.get_node("Errands"), "Done", "Test")
	check(auto.wish == "quest", "a quest done asks for a save")
	var worst := 0
	var all: int = 0
	for i in 900:
		var t := Time.get_ticks_usec()
		await process_frame
		worst = maxi(worst, Time.get_ticks_usec() - t)
		if auto.made >= 1:
			break
	all = auto.made
	check(all == 1, "saved")
	print("worst frame while saving: %.0f ms" % (worst / 1000.0))
	var list: Array = saves.list_saves()
	check(list.size() == 1 and list[0].label.begins_with("Autosave") and list[0].path == saves.latest_slot(), "it is in your list of saves (%s)" % str(list[0].label).replace("\n", " "))
	var full: Dictionary = saves.gather(false)
	var read: Dictionary = load("res://src/sim/save.gd").read(list[0].path)
	check(full.keys().all(func(k: String) -> bool: return read.has(k)) and read.characters.size() >= full.characters.size() * 0.9 and str(read.order.text).begins_with("gz:") and FileAccess.get_file_as_bytes(list[0].path + ".pop").size() > 1000, "nothing is missing (%d people, order %d kB)" % [read.characters.size(), str(read.order.text).length() / 1000])
	player.coins = 1
	saves.load_game(list[0].path)
	check(player.coins == 4321, "and it loads")
	await wait(30)

	# not in the middle of a fight; right after it
	auto._since = 100.0
	var foe: Node3D = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.name == "StartBrute")[0]
	foe.set_physics_process(false)
	foe._set_action("attack_player")
	foe.global_position = player.global_position + Vector3(5, 0, 0)
	auto.ask("quest")
	await wait(150)
	check(auto.made == 1 and not auto.busy(), "never while somebody is after you")
	auto.wish = ""
	foe._set_action("idle")
	foe.global_position += Vector3(200, 0, 0)
	check(await _made(auto, 2), "the fight is over: saved")

	# a town, an important building, another island
	auto._since = 100.0
	auto._places.clear()
	await wait(5)
	var was: Vector3 = player.global_position
	var town: Dictionary = gen.world.islands[1].towns[0]
	player.set_physics_process(false)
	player.global_position = Vector3(town.pos[0], 40.0, town.pos[1])
	auto._watch(player, 0.5)
	check(auto.wish in ["island", "place"] and auto._places.size() >= 1, "another island and its town ask for one (%s, %s)" % [auto.wish, str(auto._places.keys())])
	auto.wish = ""
	auto._watch(player, 0.5)
	check(auto.wish == "", "standing there does not")
	var site := {}
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			site = s
	if not site.is_empty():
		player.global_position = Vector3(site.pos[0], 40.0, site.pos[1])
		auto._watch(player, 0.5)
		check(auto._places.keys().any(func(k: String) -> bool: return k.contains("/" + str(site.kind) + "/")) and auto.wish != "", "and so does a %s" % site.kind)
	player.global_position = was
	player.set_physics_process(true)
	auto.wish = ""

	# they take turns: three files, never your own
	for k in 3:
		auto._since = 100.0
		auto.ask("rest")
		var n: int = auto.made + 1
		await _made(auto, n)
	var names: Array = saves.list_saves().map(func(s: Dictionary) -> String: return str(s.path).get_file())
	check(names.size() == 3 and names.all(func(n: String) -> bool: return n.begins_with("save_auto_")), "three take turns (%s)" % ", ".join(names))
	auto.on = false
