extends "res://tests/test_base.gd"
## ADR-005 in the real game: the world order (pirate crews, the Marines), their bases/fortresses/HQ and shipyards on
## flattened ground, ships drawn where their day puts them (off the land), hostile ones, boarding a crew (the
## captain fights first), your power growing, notice boards, joining, shipyard orders and upgrades, saving.

const Order := preload("res://src/sim/order.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	await wait(30)
	var o: RefCounted = gen.order
	check(o != null and o.CrewCount > 50 and o.UnitCount > 20, "the world has its pirate crews and Marine units (%d crews, %d units)" % [o.CrewCount, o.UnitCount])
	# 1. Sites from the seed, on flat ground, clear of the towns
	var sites: Array = []
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			sites.append([isl, s])
	var hq := sites.filter(func(x: Array) -> bool: return x[1].kind == "hq")
	var forts := sites.filter(func(x: Array) -> bool: return x[1].kind == "fortress")
	var bases := sites.filter(func(x: Array) -> bool: return x[1].kind == "base")
	var yards := sites.filter(func(x: Array) -> bool: return x[1].kind == "shipyard")
	var want: Dictionary = o.Sites()
	check(hq.size() == 1 and forts.size() >= want.fortresses.size() - 1 and bases.size() >= want.bases.size() - 2 and yards.size() >= 1,
		"one Marine HQ, %d fortresses (of %d), %d bases (of %d), %d shipyards" % [forts.size(), want.fortresses.size(), bases.size(), want.bases.size(), yards.size()])
	var types := {}
	var flat := true
	var clear := true
	for x: Array in sites:
		var s: Dictionary = x[1]
		types[s.type] = true
		var h: float = gen.terrain.terrain.height(s.pos[0], s.pos[1])
		if s.kind != "shipyard" and absf(h - float(s.y)) > 0.6:
			flat = false
			print("  not flat: ", s.type, " ", h, " vs ", s.y)
		for t: Dictionary in x[0].towns:
			if Vector2(s.pos[0], s.pos[1]).distance_to(Vector2(t.pos[0], t.pos[1])) < float(t.radius) + float(s.radius) * 0.5:
				clear = false
	check(flat and clear, "every base, fortress and the HQ stands on flattened ground, none inside a town")
	check(types.size() >= 4, "several kinds of Marine place in one world: %s" % ", ".join(types.keys()))
	check(main.find_child("MarineFlag_*", true, false) != null and main.find_child("Shipyard_*", true, false) != null, "they are built: flags fly, a shipyard has its slipway")
	# 2. Ships are drawn near you, never on land
	var island: Dictionary = bases[0][0] if not bases.is_empty() else gen.world.islands[1]
	var spot := Vector3(island.pos[0] + float(island.radius) + 500.0, 0.0, island.pos[1])
	gen.order_view.refresh(spot)
	await wait(3)
	var ships := get_nodes_in_group("order_ship")
	var dry := true
	for s: Node3D in ships:
		if gen.terrain.terrain.height(s.global_position.x, s.global_position.z) > -0.4:  # real ground above the sea (moored ships lie by the shore: the route grid calls that coast)
			dry = false
			print("  on land: ", s.key, " ", s.global_position, " ", s.plan.kind)
	check(ships.size() > 0 and ships.size() <= int(Order.cfg().view.order_ships_max) and dry, "%d ships of the order in sight, none on land" % ships.size())
	# A crowd of ships round one island is thinned: two hang about it, spaced; one passing through still shows.
	var drawer: Node = ships[0].get_parent()
	var crowd: Array = []
	for i in 9:
		crowd.append([100.0 + i, {"island": 0}, {"kind": "loop"}, Vector2(i * 200.0, 0)])
	crowd.append([200.0, {"island": 0}, {"kind": "route"}, Vector2(0, 900)])
	crowd.append([201.0, {"island": 1}, {"kind": "moor"}, Vector2(10, 900)])
	var kept: Array = drawer.thin(crowd, Order.cfg().view)
	check(kept.size() == 3 and kept[2][2].kind == "route", "of nine patrols and a pile-up only %d are drawn" % kept.size())
	var marine: Node3D = null
	var pirate: Node3D = null
	for s: Node3D in ships:
		if s.entry.kind == "marine" and marine == null:
			marine = s
		if s.entry.kind == "pirate" and pirate == null:
			pirate = s
	check(marine == null or marine._title().begins_with(tr("Marine ship")), "a Marine ship shows only that it is the Marines (\"%s\")" % (marine._title().replace("\n", " / ") if marine else "none near"))
	# 3. Hostility: a crew whose nature attacks comes for you, not if you're one of them
	var e: Dictionary = {}
	for c: Dictionary in o.Nearby(spot.x, spot.z, 3000.0, world.clock.minutes):
		if c.kind == "pirate" and c.attacks:
			e = c
			break
	if not e.is_empty():
		var probe: Node3D = load("res://src/view/order_ship.gd").new()
		probe.entry = e
		probe.plan = gen.order_view.course(e, world.clock.minutes)
		while probe.plan.is_empty():  # (a voyage's way is worked out on a worker thread)
			await process_frame
			probe.plan = gen.order_view.course(e, world.clock.minutes)
		probe.key = "probe"
		gen.order_view.add_child(probe)
		await wait(2)
		var laden: Dictionary = {"kind": "pirate", "nature": e.nature, "guns": 20, "your_guns": 4, "load": 5, "flag": true}  # (since ADR-011 each nature wants something: a cargo, a struck flag)
		check(probe.hostile() or not preload("res://src/sim/quarrel.gd").sea(laden).is_empty(), "a %s crew attacks strangers who have what it wants" % e.nature)
		player.pirate_crew = int(e.id)
		check(not probe.hostile(), "but not one of its own")
		player.pirate_crew = -1
		# 4. Boarding: cripple it, board, the captain fights first and strongest
		var boat: Node3D = get_nodes_in_group("boat")[0]
		player.global_position = boat.global_position + Vector3.UP
		player._toggle_boat()
		await wait(3)
		probe.global_position = boat.global_position + Vector3(12, 0, 0)
		probe.hold_still(true)
		probe.hit(int(probe.max_hull * 0.8), true)
		await wait(2)
		var naval: Node = root.get_node("Naval")
		var coins0: int = player.coins
		var trained0: float = player.trained
		check(naval.board(player) and not naval.fight.is_empty(), "a crippled pirate ship alongside: you board it")
		var crew: Array = naval.fight.crew
		var cap: Node = crew[0]
		check(crew.size() <= int(Order.cfg().power.fighters_max) and cap.real_name == e.captain.name and (crew.size() == 1 or cap.power > crew[1].power),
			"%d of its crew fight you; the captain %s first and strongest (power %.0f)" % [crew.size(), cap.display_name, cap.power])
		var hit0: int = cap.health.current
		cap.take_hit(10, player.global_position, 0.0, "player")
		var lost: int = hit0 - cap.health.current
		var factor := Order.fight_factor(player.power(), cap.power)
		check(lost == maxi(1, int(round(10 * factor))), "your blows count by power against power (10 -> %d, you %.0f vs them %.0f)" % [lost, player.power(), cap.power])
		for n: Node in crew:
			n.take_hit(99999, player.global_position, 0.0, "player")
		await wait(10)
		check(naval.fight.is_empty() and player.coins > coins0 and player.trained > trained0, "beat them all: plunder (%d coins) and you grow (power %.1f -> %.1f)" % [player.coins - coins0, 1.0 + trained0, player.own_power()])
		check(o.CrewInfo(int(e.id)).is_empty(), "the crew is broken in the world order too")
		if player._boat:
			player._toggle_boat()
	else:
		check(false, "no attacking pirate crew near the test spot")
	# 5. A day goes by: the order lives on, its news reaches the islands
	gen.live()  # (the first call only sets where the world's day starts)
	var day0: int = o.Day
	world.clock.minutes += 1440.0 * 3
	gen.live()
	var news := 0
	for r: Dictionary in gen.ledger.values():
		for n: Dictionary in r.news:
			if n.get("kind", "") in ["battle", "order", "war"]:
				news += 1
	check(o.Day >= day0 + 3 and news > 0, "three days later the order has moved on; %d pieces of its news on the islands" % news)
	# 6. Notice boards: the pirates this island knows
	var board: Node = get_nodes_in_group("poster")[0] if not get_nodes_in_group("poster").is_empty() else null
	var wanted: Array = errands.wanted_at(board.get_meta("island", ""), 12) if board else []
	check(board != null and board.is_in_group("interactable") and board.get_meta("kind") == "notice", "notice boards can be read (E)")
	errands.notices(board.get_meta("island", "") if board else "")
	await wait(2)
	var box: Node = get_first_node_in_group("dialogue_box")
	check(box.visible and box._title == tr("Notices of %s") % board.get_meta("island", "") and box._tabs.get_child_count() == 3, "the board lists its posters and news (%d wanted pirates known here)" % wanted.size())
	box.close()
	await wait(2)
	# 7. Shipyards: order a bigger ship, wait, take it; buy an upgrade
	var yard: Node = get_first_node_in_group("shipyard")
	check(yard != null and yard.get_node("Sign").get_meta("kind") == "shipyard", "a shipyard's sign opens the shipwright's menu")
	var boat2: Node3D = get_nodes_in_group("boat")[0]
	player.coins = 2000000
	errands._order_ship(yard.name, "cutter")
	box.close()
	check(player.ship_order.get("ship") == "cutter" and player.coins == 2000000 - int(Order.ship("cutter").price) and gen.yard(yard.name, yard.island)["for"] == "player",
		"you order a cutter: paid, its keel is laid on that slipway")
	for day in 40:  # (built out of the island's own stores: they are kept full here)
		if float(gen.yard(yard.name, yard.island).share) >= 1.0:
			break
		for good: String in ["timber", "iron", "cloth"]:
			gen.ledger[gen.world.islands[yard.island].get("id", "gen_%d" % yard.island)].market[good] = 1e7
		world.clock.minutes += 1440.0
		gen.order.AdvanceWorld(world.clock.minutes, day, 0.0, false, gen.ledger, gen.shipments, "")
	errands._take_ship(yard.name)
	var lay: Vector3 = boat2.global_position
	check(boat2.prize and boat2.ship_class == "boat", "your old boat stays yours, and stays what she is")
	boat2 = load("res://src/view/fleet.gd").own(self)
	check(boat2.global_position != lay and player.ship_class == "cutter" and boat2.ship_class == "cutter" and boat2.stats.hull == float(Order.ship("cutter").hull) and boat2.hit_radius() > 4.5,
		"days later you sail away in it (hull %d, bigger hull box)" % int(boat2.stats.hull))
	var speed0: float = boat2.stats.max_speed
	var stuff: Dictionary = errands._region_named(gen.island_near(player.global_position)).market  # (new canvas is made of the island's own cloth)
	stuff.cloth = 500.0
	errands.ship_screen()
	root.get_node("ShipScreen/Screen").buy("sails")
	check(stuff.cloth == 450.0, "fifty cloth of this island went into them")
	root.get_node("ShipScreen/Screen").cancelled.emit()
	box.close()
	check(player.upgrades.get("sails", 0) == 1 and boat2.stats.max_speed > speed0, "better sails: faster (%.1f -> %.1f)" % [speed0, boat2.stats.max_speed])
	# 8. Power: own + crew
	check(is_equal_approx(player.power(), player.own_power() + player.crew_power()) and player.own_power() >= 1.0, "your power = own %.1f + crew %.1f" % [player.own_power(), player.crew_power()])
	# 8b. The game menu shows it: your power and ship (Character), the famous at sea (Fame)
	var pause: Node = root.get_node("Pause")
	pause.open()
	await wait(2)
	pause._page("you")
	var char_text := _texts(pause._root)
	pause._page("reputation")
	var fame_text := _texts(pause._root)
	pause.close()
	await wait(2)
	check(char_text.contains(tr("Power %d") % int(round(player.power()))) and char_text.contains(tr(String(Order.ship("cutter").label))), "the Character page shows your power and your ship")
	check(fame_text.contains(tr("Famous at sea")) and fame_text.contains("Admiral"), "the Fame page lists the famous: the Marines' admirals and the pirates known here")
	# 9. Saving the order
	var st: Dictionary = gen.order_state()
	var crews: int = o.CrewCount
	gen.load_order(st)
	check(o.CrewCount == crews and String(st.text).begins_with("gz:") and not gen.order.Haven(yard.island).is_empty(), "the order and the shipyards save and load (%d KB)" % (String(st.text).length() / 1024))
	var pst: Dictionary = player.save_state()
	player.ship_class = "sloop"
	player.upgrades = {}
	player.load_state(pst)
	check(player.ship_class == "cutter" and player.upgrades.get("sails", 0) == 1, "your ship class and upgrades are saved")
	var old_save := pst.duplicate()
	old_save.erase("save_ships")
	old_save.ship_class = "sloop"
	player.load_state(old_save)
	var old_class: String = player.ship_class
	pst.ship_class = "sloop"
	player.load_state(pst)
	check(old_class == "boat" and player.ship_class == "sloop" and Order.ship("boat").length < 10 and Order.ship("sloop").length >= 18, "a save from before real ship sizes keeps its 7 m starter boat; a real sloop (%d m) stays one" % Order.ship("sloop").length)


func _texts(n: Node) -> String:
	var out := ""
	if n is Label:
		out += (n as Label).text + "\n"
	elif n is Button:
		out += (n as Button).text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out
