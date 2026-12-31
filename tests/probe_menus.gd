extends "res://tests/test_base.gd"
## NOT headless: a picture of every page of both menus, the map's search bar and its held button, and the HUD.
## SMALL_WORLD=7 Godot --path . --script tests/probe_menus.gd -- /abs/prefix [page,page...]


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


var _want: PackedStringArray = []


func _shot(name: String, frames := 40) -> void:
	await wait(frames)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.9)
	print("SHOT ", name)


func _wants(name: String) -> bool:
	return _want.is_empty() or name in _want


func run() -> void:
	var args := OS.get_cmdline_user_args()
	_want = args[1].split(",") if args.size() > 1 else PackedStringArray()
	var pause: Node = root.get_node("Pause")
	var errands: Node = root.get_node("Errands")
	player.bag = {"cutlass": 1, "pistol": 1, "sabre": 1, "axe": 1, "pike": 1, "throwing_knife": 6, "shot": 14, "bandage": 3, "meal": 2, "fish": 4}
	player.weapon = "cutlass"
	player.coins = 1234
	player.xp = 1450
	player.points = 3
	player.stats.strength = 4
	player.stats.agility = 2
	player.fight.xp = {"fists": 12, "blades": 190, "guns": 35}
	player.stamina = 60.0
	player.health.current = 74
	var near: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role != "trader" and n.island != "" and not n.dead)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	for n: Node in near.slice(0, 4):
		n.memory.remember("became_friends", "player", randf_range(0.0, 60.0))
		player.crew.append(n.id)
		n.following = true
	player.reputation = {"navy": 22.0, "government": -35.0}
	player.bounty = {"government": 800.0}
	await wait(200)
	if _wants("hud"):
		await _shot("hud")
	pause.open("map")
	if _wants("map"):
		await _shot("map", 260)
	var map: Control = get_first_node_in_group("map_screen")
	if _wants("map_near"):
		map.view.focus(map.here(), 0.6)
		await _shot("map_near", 200)
	if _wants("map_search"):
		map.search.focus()
		await _shot("map_offers", 60)
		map.search.box.text = "sh"
		map.search.ask()
		await _shot("map_search", 90)
		map.search.shut()
	if _wants("map_hold") and not map.known_places().is_empty():
		map.point_at(map.known_places()[3])
		await wait(60)
		map.hold_on(map.known_places()[3])
		await create_timer(0.9, true).timeout
		await _shot("map_hold", 1)
		map.hold_off()
	for page: String in ["quests", "bag", "loadout", "skills", "you", "crew", "prices", "fame", "settings", "flag"]:
		if _wants(page):
			pause._page(page)
			await _shot(page, 70)
	pause.close()
	if _wants("talk"):
		var box: Node = main.get_node("HUD/DialogueBox")
		box.menu("Welcome aboard, stranger. The tide turns at noon.", [{"text": "I am looking for work.", "call": func() -> void: pass}, {"text": "Just passing through.", "call": func() -> void: pass}], near[0])
		await _shot("talk")
		box.close()
	check(true, "pictures taken")
