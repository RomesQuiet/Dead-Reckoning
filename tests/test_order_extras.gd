extends "res://tests/test_base.gd"
## ADR-005's second half in the real game: Marine pay, bribes both ways, the letter of marque, your own unit and its
## orders, soldiers marching in formation, a crew's named officers, sea rulers' wars changing islands, saving.

const Order := preload("res://src/sim/order.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _ship(gen: Node, e: Dictionary, key: String) -> Node3D:
	var s: Node3D = load("res://src/view/order_ship.gd").new()
	s.entry = e
	s.plan = {"kind": "moor", "pos": Vector2(player.global_position.x, player.global_position.z + 200.0), "dir": Vector2.UP}
	s.key = key
	gen.order_view.add_child(s)
	s.set_physics_process(false)
	return s


func _soldier(gen: Node, key: String, k: int, at: Vector3, pace := 1.0) -> Node:
	var npc: Node = load("res://src/view/npcs/character.tscn").instantiate()
	npc.stats = gen.order_view.soldier(key, k, Vector2(at.x, at.z), at.y, false)
	npc.stats.move_speed = float(npc.stats.move_speed) * pace
	gen.add_child(npc)
	npc.global_position = at
	return npc


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	var pause: Node = root.get_node("Pause")
	await wait(60)
	var o: RefCounted = gen.order
	var box: Node = get_first_node_in_group("dialogue_box")
	gen.live()
	# 1. Pay
	player.join_faction("navy")
	player.reputation["navy"] = 50.0
	var now: float = world.clock.minutes
	player.marine_pay(now)
	var coins: int = player.coins
	player.marine_pay(now + 6 * 1440.0)
	check(player.coins == coins, "no pay before the week is out")
	player.marine_pay(now + 7 * 1440.0 + 1.0)
	check(player.coins == coins + 2500, "a Seaman Apprentice's week: 2500 coins (got %d)" % (player.coins - coins))
	# 2. Your own unit and its orders
	player.player_name = "Marta"
	player.marine_post = "captain"
	gen.live()
	world.clock.minutes += 60.0
	gen.live()
	var unit: Dictionary = o.UnitInfo(o.PlayerUnit) if o.PlayerUnit >= 0 else {}
	check(not unit.is_empty() and unit.player and unit.officer.name == "Marta", "as a Captain you command a unit")
	pause.open()
	pause._page("you")
	await wait(2)
	var escort: Node = pause._root.find_child("OrderEscort", true, false)
	check(escort != null, "the Character page gives the orders")
	if escort:
		escort.pressed.emit()
	pause.close()
	await wait(2)
	gen.order_view.refresh(player.global_position)
	await wait(5)
	var mine := get_nodes_in_group("order_ship").filter(func(s: Node) -> bool: return s.entry.get("player", false))
	check(player.marine_order == "escort" and mine.size() == 1, "\"sail with me\": your ship is here")
	var followers := get_nodes_in_group("npc").filter(func(n: Node) -> bool: return String(n.name).begins_with("Marine_mine") and n.following)
	check(followers.size() == int(Order.cfg().view.squad_size), "and %d of your soldiers follow you ashore" % followers.size())
	var talk_box: Node = get_first_node_in_group("dialogue_box")
	var man: Node3D = followers[0] if not followers.is_empty() else null
	check(man != null and man.can_talk() and "World Government" in str(man.talk.get("persona", "")), "a Marine can be spoken to, and knows who pays them")
	if man:
		talk_box.open(man)
		await wait(2)
		var shown: Label = talk_box.get_node("Box/Quest")
		var q: Dictionary = root.get_node("Errands").log.tracked()
		check(talk_box.is_open() and shown.visible == not q.is_empty(), "the talk box opens, with the followed quest when there is one")
		talk_box.close()
	var prey: Dictionary = {}
	for i in gen.world.islands.size():
		var list: Array = o.KnownAt(i, world.clock.minutes, 3)
		if not list.is_empty():
			prey = list[0]
			break
	pause.command("hunt", int(prey.id))
	check(int(o.UnitInfo(o.PlayerUnit).hunt) == int(prey.id), "\"hunt\" sends your unit after that crew")
	pause.command("patrol", -1)
	check(int(o.UnitInfo(o.PlayerUnit).hunt) == -1, "\"patrol\" calls it back")
	pause.close()
	# 2b. Honour: alone counts double, with your unit there as it is, your unit without you a fifth
	for sh: Node in get_nodes_in_group("order_ship"):
		sh.free()
	gen.order_view.set_physics_process(false)
	for n: Node in get_nodes_in_group("npc"):
		if String(n.name).begins_with("Marine_mine"):
			n.free()
	var had: float = player.reputation.get("navy", 0.0)
	player.fight_honour(10.0)
	check(not player.unit_here() and player.reputation.navy == had + 20.0, "alone, a fight is worth double (+%d for 10)" % int(player.reputation.navy - had))
	var beside := _ship(gen, o.UnitInfo(o.PlayerUnit), "mine")
	beside.global_position = player.global_position + Vector3(0, 0, 100)
	had = player.reputation.navy
	player.fight_honour(10.0)
	check(player.unit_here() and player.reputation.navy == had + 10.0, "with your unit there, even only watching, it counts as it is (+%d)" % int(player.reputation.navy - had))
	var great: Array = []
	for e: Dictionary in o.Nearby(player.global_position.x, player.global_position.z, 200000.0, world.clock.minutes):
		if e.kind == "pirate" and e.tier == "great" and great.size() < 2:
			great.append(e)
	var worth: float = clampf(float(great[0].power) / 10.0, 1.0, 60.0)
	var sunk := _ship(gen, great[0], "sunk")
	sunk._unit_shot = true
	had = player.reputation.navy
	sunk.hit(999999, false)
	check(is_equal_approx(player.reputation.navy - had, worth * 0.2), "your unit sinking a crew without you is worth a fifth (+%.1f of %.1f)" % [player.reputation.navy - had, worth])
	beside.free()
	# 2c. Your own great capture wins the post above
	player.reputation["navy"] = 5000.0
	var taken := _ship(gen, great[1], "taken")
	taken.give_up(player)
	check(player.marine_post == "vice_admiral" and o.PlayerPost == "vice_admiral" and o.UnitInfo(o.PlayerUnit).post == "vice_admiral",
		"capturing a great pirate with the honour for it makes you %s" % player.marine_post)
	gen.live()
	check(player.marine_post == "vice_admiral", "and the post stays yours")
	gen.order_view.set_physics_process(true)
	# 3. Soldiers march in formation
	gen.order_view.set_physics_process(false)
	var town: Vector3 = player.global_position
	var squad: Array = []
	for k in 4:
		squad.append(_soldier(gen, "squad_t", k, town + Vector3(2.0 + k, 0.3, 2.0), gen.order_view.march_speed(1.0, k)))
	gen.order_view._squads["squad_t"] = squad
	gen.order_view._legs["squad_t"] = [Vector2(town.x, town.z), 0]
	var start: Vector3 = squad[0].global_position
	var walked := 0.0
	for i in 100:  # (a deadlocked squad stops at about 4 m; the leader waits for whoever is held up)
		gen.order_view.march()
		await wait(12)
		walked = maxf(walked, squad[0].global_position.distance_to(start))
	var spread := 0.0
	for k in range(1, 4):
		spread = maxf(spread, squad[k].global_position.distance_to(squad[0].global_position))
	check(walked > 6.0 and spread < 6.0, "the squad walks its round together (leader %.1f m, furthest man %.1f m behind)" % [walked, spread])
	for n: Node in squad:
		n.queue_free()
	gen.order_view._squads.erase("squad_t")
	# 4. A bribe taken may come out
	player.bribes = 50
	for i in 60:
		if not "navy" in player.member_of:
			break
		player.pay_since = 0.0
		player.marine_pay(8 * 1440.0)
	check(not "navy" in player.member_of and player.marine_post == "", "taking pirates' money gets you thrown out")
	gen.live()
	world.clock.minutes += 1440.0
	gen.live()
	check(o.PlayerUnit == -1, "and your unit is no longer yours")
	# 5. The letter of marque
	player.raise_flag(preload("res://src/sim/pirate_name.gd").flag({"pattern": "plain", "colors": ["#151515", "#8b1a1a", "#f2f2f2"], "emblem": "skull"}))
	player.bounty["navy"] = 100000.0
	player.add_deed("navy", 0.0, 100000.0, "")
	var marine: Dictionary = {}
	var pirate: Dictionary = {}
	for e: Dictionary in o.Nearby(player.global_position.x, player.global_position.z, 200000.0, world.clock.minutes):
		if e.kind == "marine" and marine.is_empty() and e.post != "lieutenant":
			marine = e
		if e.kind == "pirate" and pirate.is_empty() and e.tier == "great":
			pirate = e
	var m := _ship(gen, marine, "mprobe")
	await wait(2)
	check(m.hostile(), "the Marines come for a flag with a price")
	player.take_letter()
	check(player.corsair and player.bounty.get("navy", 0.0) == 0.0 and not m.hostile(), "with a letter of marque the price is gone and they leave you be")
	player.change_reputation("navy", -5.0)
	check(not player.corsair, "cross them and the letter is revoked")
	# 6. Bribing a Marine officer
	player.word.settled.bounty["navy"] = 100000.0
	gen.refresh_known()
	player.coins = 10000000
	m._engaged = true
	check(m.hostile() and m.can_hail(), "you can shout across even while they chase you")
	m.entry = marine.duplicate()
	m.entry.corrupt = false
	errands._bribe(m)
	box.close()
	check(player.coins == 10000000 and m.hostile(), "an honest officer takes nothing")
	m.entry.corrupt = true
	errands._bribe(m)
	box.close()
	check(player.coins == 10000000 - Order.bribe(float(marine.power)) and not m.hostile() and not m.engaged(), "a corrupt one takes the coins and looks away")
	m.queue_free()
	# 7. A crew's officers fight by name
	var info: Dictionary = o.CrewInfo(int(pirate.id))
	var p := _ship(gen, pirate, "pprobe")
	var third := _soldier(gen, "deck", 2, player.global_position + Vector3(3, 0.3, 0))
	await wait(2)
	p.arm_fighter(third, 2)
	check(info.officers.size() == 4 and third.real_name == info.officers[0].name, "after the first mate comes their %s, %s" % [info.officers[0].post, third.real_name])
	third.queue_free()
	p.queue_free()
	var posters := true
	for i in gen.world.islands.size():
		for c: Dictionary in errands.wanted_at(gen.world.islands[i].name, 50):
			posters = posters and not c.corsair
	check(posters, "no wanted poster for a corsair")
	# 8. Sea rulers fight over islands
	var changed := ""
	for war in 8:
		var rulers: Array = o.Rulers()
		if rulers.size() < 2 or changed != "":
			break
		var a: Dictionary = o.CrewInfo(int(rulers[war % 2]))
		var b: Dictionary = o.CrewInfo(int(rulers[(war + 1) % 2]))
		var before := {}
		for id: String in gen.ledger:
			before[id] = String(gen.ledger[id].control)
		o.StartRulerWar(int(a.id), int(b.id), world.clock.minutes)
		for d in 8:
			world.clock.minutes += 1440.0
			gen.live()
		for id: String in gen.ledger:
			var was: String = before[id]
			var now_is := String(gen.ledger[id].control)
			if was != now_is and was in [a.faction, b.faction] and now_is in [a.faction, b.faction]:
				changed = "%s: %s -> %s" % [gen.ledger[id].name, was, now_is]
	check(changed != "", "a sea rulers' war moves an island's flag (%s)" % changed)
	# 9. Saved
	player.corsair = true
	player.marine_order = "escort"
	player.bribes = 3
	player.bribed = {"m4": 99999.0}
	var saved: Dictionary = player.save_state()
	player.corsair = false
	player.marine_order = "patrol"
	player.bribes = 0
	player.bribed = {}
	player.load_state(saved)
	check(player.corsair and player.marine_order == "escort" and player.bribes == 3 and player.bribed.get("m4") == 99999.0, "letter, orders and bribes survive a reload")
