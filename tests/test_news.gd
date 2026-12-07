extends "res://tests/test_base.gd"
## Pop-ups (fame, great news), war news sailing to other islands, notice boards that change only when news arrives,
## and every ship flying its flag from the mast.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var saves: Node = root.get_node("SaveGame")
	await wait(60)
	gen.live()
	var here: String = gen.island_on(player.global_position)
	var i: int = gen.island_index(here)
	var region: Dictionary = gen.ledger[gen.world.islands[i].get("id", "gen_%d" % i)]
	# 1. Fame pops up
	saves.popups.clear()
	player.join_faction("navy")
	player.change_reputation("navy", 45.0)
	check(saves.popups.size() == 1 and String(saves.popups[0][1]).contains("Seaman Apprentice"), "a new rank pops up")
	await wait(10)
	var hud: Node = get_first_node_in_group("hud")
	check(hud.popup.visible and hud.popup.text.contains("Seaman Apprentice") and saves.popups.is_empty(), "the HUD shows it big")
	# 2. A war far away is heard only when the news has sailed here
	var far: int = (i + 1) % gen.world.islands.size()
	var now: float = world.clock.minutes
	gen._order_news([{"island": far, "kind": "war", "text": "Test war far away.", "minutes": now}])
	var told := func() -> bool: return region.news.any(func(n: Dictionary) -> bool: return n.text == "Test war far away.")
	var arrive := 0.0
	for m: Dictionary in gen.mail:
		if int(m.island) == i:
			arrive = float(m.arrive)
	gen.deliver_mail(arrive - 1.0)
	check(arrive > now + 60.0 and not told.call(), "news of a war elsewhere is still at sea (%.1f days away)" % ((arrive - now) / 1440.0))
	# 3. The board keeps its posters until news arrives
	var posters: Array = gen.board_posters(here)
	var stamp: float = gen.boards[here].stamp
	posters.append({"title": "Marker", "name": "x", "tier": "x", "bounty": 1.0})
	check(gen.board_posters(here).back().title == "Marker", "with no new news the board is the same sheet")
	saves.popups.clear()
	gen.deliver_mail(arrive + 1.0)
	check(told.call() and gen.board_posters(here).all(func(c: Dictionary) -> bool: return c.title != "Marker") and gen.boards[here].stamp > stamp, "news arrives: the board is redrawn")
	player.hear_news()
	var popped: Array = saves.popups.duplicate()
	player.hear_news()
	check(popped.any(func(p: Array) -> bool: return p[1] == "Test war far away.") and saves.popups.size() == popped.size(), "and you are told, once")
	# 4. Saved
	var state: Dictionary = JSON.parse_string(JSON.stringify(gen.order_state()))
	var heard: Array = player.save_state().heard
	var sheets: int = gen.boards.size()
	var letters: int = gen.mail.size()
	gen.boards = {}
	gen.mail = []
	gen.load_order(state)
	check(gen.boards.size() == sheets and gen.mail.size() == letters and "Test war far away." in heard, "boards, mail at sea and what you heard are saved")
	# 5. A ship flies one flag, from its mast, instead of the model's own
	var e: Dictionary = {}
	for c: Dictionary in gen.order.Nearby(player.global_position.x, player.global_position.z, 200000.0, world.clock.minutes):
		if c.kind == "pirate":
			e = c
			break
	var s: Node3D = load("res://src/view/order_ship.gd").new()
	s.entry = e
	s.plan = {"kind": "moor", "pos": Vector2(player.global_position.x, player.global_position.z + 200.0), "dir": Vector2.UP}
	gen.order_view.add_child(s)
	s.set_physics_process(false)
	gen._fly_flags(s)
	var cloth: MeshInstance3D = s.get_node("Flag")
	var own := s.find_children("flag*", "MeshInstance3D", true, false)
	cloth.hide()
	var mast: Vector3 = gen.mast_top(s)
	var half: float = (cloth.mesh as QuadMesh).size.y / 2.0
	check(not own.is_empty() and own.all(func(n: Node3D) -> bool: return not n.visible) and absf(cloth.position.y + half - mast.y) < 0.05,
		"the model's flags are down and ours hangs from the mast (%.1f m up)" % mast.y)
