extends "res://tests/test_base.gd"
## The law with the game really running (test_law only turns the books): towns wake, squads march, pirates land and are robbed, a crew is
## fought on deck, things are bought, stolen, fined and thrown away; every coin is counted after each.

var gen: Node
var errands: Node
var _last := 0.0


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func _count(what: String, slack := 1.0) -> void:
	var now: float = gen.all_coins()
	check(absf(now - _last) <= slack, "%s: every coin still there (%+.2f)" % [what, now - _last])
	_last = now


func _play(seconds: float) -> void:
	for k in int(seconds * 6.0):
		await wait(10)
		paused = false


func run() -> void:
	await wait(60)
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	player.god = true
	player.guide.over = true
	_last = gen.all_coins()
	await _play(12.0)
	_count("twelve seconds in the start town")

	# a town with Marines and a big crowd
	var site := {}
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			if site.is_empty() and s.kind in ["base", "fortress"]:
				site = s
	player.global_position = Vector3(site.pos[0] + float(site.radius) + 6.0, float(site.y) + 2.0, site.pos[1])
	gen.terrain.stand_on(Vector2(player.global_position.x, player.global_position.z))
	await _play(12.0)
	var squads: int = gen._lent().size()
	check(squads > 0, "soldiers are about (%d, with %.0f coins in their pockets)" % [squads, gen._lent().reduce(func(a: float, n: Node) -> float: return a + n.coins, 0.0)])
	_count("by a Marine post")

	# pirates land; one is beaten and robbed; you walk away and they are gone
	var raids: Node = gen.get_node("OrderShips/Raids")
	var crews: Array = gen.order.Drawable(player.global_position.x, player.global_position.z, 100000.0, root.get_node("World").clock.minutes, 60, -1).filter(func(e: Dictionary) -> bool: return e.kind == "pirate" and float(e.get("coins", 0)) > 5000.0)
	var e: Dictionary = crews[0]
	var spot := Vector2(player.global_position.x + 14.0, player.global_position.z)
	var party: Dictionary = raids.spawn("law_1", e, "raid", spot)
	_count("a landing party of %s" % e.name)
	var man: Node3D = party.bodies[0]
	man.global_position = player.global_position + Vector3(1.2, 0.2, 0)
	var had: int = player.coins
	var members: int = gen.order.CrewMembers(int(e.id))
	man.kill("player")
	check(player.coins == had and gen.order.CrewMembers(int(e.id)) == members - 1, "you kill a pirate: his crew has one fewer (%d), and his coins are still on him" % (members - 1))
	_count("a pirate dead")
	var Downed: GDScript = load("res://src/view/downed.gd")
	Downed.search(player, man)
	check(player.coins > had, "you go through his pockets (%d coins)" % (player.coins - had))
	_count("a pirate searched")
	root.get_node("Errands").bodies.bury(man, man.global_position)
	await wait(3)
	check(not is_instance_valid(man), "buried, he is gone from the world")
	_count("a pirate buried")
	var dig: Dictionary = raids.spawn("law_2", e, "dig", spot + Vector2(10, 0))
	_count("a chest being buried")
	for n: Variant in dig.bodies:
		n.queue_free()
	await wait(3)
	if is_instance_valid(dig.chest):
		raids.take(dig.chest)
	_count("their treasure taken")
	for n: Variant in party.bodies:
		if is_instance_valid(n):
			n.queue_free()
	raids.parties.erase("law_1")
	raids.parties.erase("law_2")
	await wait(5)
	_count("the party gone")

	# payments
	var trader: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.get_meta("row", -1) < 0)[0]
	main.get_node("HUD/CheatConsole").run("give 60000")
	_last = gen.all_coins()
	errands._buy(trader, "meal")
	errands._buy(trader, "cutlass")
	get_first_node_in_group("dialogue_box").close()
	_count("shopping")
	var sailor: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.navigation > 0.0 and n.get_meta("row", -1) < 0)[0]
	get_first_node_in_group("dialogue_box").hire(sailor)
	_count("a navigator hired")
	var soldier: Node3D = gen._lent().filter(func(n: Node) -> bool: return n.faction == "navy")[0] if not gen._lent().filter(func(n: Node) -> bool: return n.faction == "navy").is_empty() else null
	if soldier:
		player.bounty["navy"] = 900.0
		load("res://src/view/quarrels.gd").surrender(soldier)
		get_first_node_in_group("dialogue_box").close()
		_count("a fine paid")
	var map_: Dictionary = load("res://src/view/quest_world.gd").make_map(gen, "law")
	player.maps.append(map_)
	player.global_position = Vector3(map_.x + 5.0, float(map_.y) + 1.0, map_.z)
	load("res://src/view/quest_world.gd")._maps_tick(errands, player)
	_count("a treasure off the sea floor")

	# saved while soldiers and pirates stand about, and loaded
	await _play(2.0)
	raids.spawn("law_3", e, "raid", Vector2(player.global_position.x + 20.0, player.global_position.z))
	_last = gen.all_coins()
	root.get_node("SaveGame").save_game()
	root.get_node("SaveGame").load_game()
	await wait(5)
	_count("saved and loaded", 30.0)
