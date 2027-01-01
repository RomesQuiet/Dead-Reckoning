extends "res://tests/test_base.gd"
## Quests and mysteries Q2-Q7 (src/view/quest_world.gd, src/view/deeds.gd): board jobs, treasure maps, bounty
## hunters, Marine posts, new deeds.


func run() -> void:
	await wait(30)
	var QW: GDScript = load("res://src/view/quest_world.gd")
	var errands: Node = root.get_node("Errands")
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var raids: Node = gen.get_node_or_null("OrderShips/Raids")
	check(raids != null, "pirates-ashore node is there")

	# --- Q5 rules
	check(QW.Hunt.gap(5000.0) < QW.Hunt.gap(500.0) and QW.Hunt.gap(100000.0) >= 360.0, "a bigger head brings hunters sooner (%.0f vs %.0f min)" % [QW.Hunt.gap(5000.0), QW.Hunt.gap(500.0)])
	check(QW.Hunt.power(20000.0) > QW.Hunt.power(300.0), "...and stronger ones")

	# --- Q2 a board job: taken, done by beating the crew, paid at the board
	var isl: String = gen.world.islands[1].name
	var job := {"kind": "wanted", "crew": 7, "pay": 900, "hours": 168.0, "giver": "board:%s:crew7" % isl, "board": isl,
		"target_name": "Captain Test", "text": "WANTED: Captain Test.", "giver_name": "Notices of " + isl}
	QW.take_job(errands, job)
	check(player.asks.has(job.giver) and player.asks[job.giver].state == "open" and player.asks[job.giver].deadline > world.clock.minutes, "a board job is taken with a week to do it")
	check(errands.log_text().contains("Captain Test"), "...and shows in the log")
	check(not errands.log_text().contains("WANTED by"), "your own bounty is no quest")
	errands.on_crew_beaten(7)
	check(player.asks[job.giver].state == "done", "beating that crew does it")
	var c0: int = player.coins
	var choices: Array = QW.board_choices(errands, isl)
	check(choices.any(func(c: Dictionary) -> bool: return String(c.text).contains("Claim")), "the board offers the reward")
	QW.claim(errands, job.giver)
	check(player.coins >= c0 + 900 and not player.asks.has(job.giver), "and pays it (%d)" % (player.coins - c0))

	# --- Q4 treasure maps
	var m: Dictionary = QW.make_map(gen, "t1")
	check(not m.is_empty() and m == QW.make_map(gen, "t1"), "the same map key gives the same spot")
	var land := {}
	var wreck := {}
	for k in 60:
		var mm: Dictionary = QW.make_map(gen, "k%d" % k)
		if mm.is_empty():
			continue
		if mm.wreck and wreck.is_empty():
			wreck = mm
		elif not mm.wreck and land.is_empty():
			land = mm
	check(not land.is_empty() and float(land.y) >= 2.0, "a land map points at dry ground (%s)" % land.get("clue", ""))
	check(not wreck.is_empty() and float(wreck.y) <= -4.0 and float(wreck.y) >= -14.0, "a wreck lies at diving depth (%.1f m)" % float(wreck.get("y", 0.0)))
	player.maps = [land]
	var xp0: int = player.xp
	player.global_position = Vector3(land.x + 5.0, float(land.y) + 1.0, land.z)
	QW.tick(errands, player)
	var chest: Node3D = QW.Hoards.node(land.key)
	check(is_instance_valid(chest) and chest.get_meta("kind") == "treasure", "near the X the chest is there")
	raids.take(chest)
	QW.tick(errands, player)
	check(player.maps.is_empty() and land.key in player.dug and player.xp > xp0, "taking it ends the map, with XP")

	# --- Q5 hunters come where your bounty is known
	main.get_node("HUD/CheatConsole").run("bounty navy 6000")
	gen.refresh_known()
	player.hunted_at = -INF
	var spot := Vector3(land.x, float(land.y) + 1.0, land.z)
	player.global_position = spot
	var hunted := false
	QW._hunt_tick(errands, player)
	check(not player.hunt.is_empty() and raids.parties.values().all(func(p: Dictionary) -> bool: return p.task != "hunt"), "a crew is chosen, but it is not there yet")
	var coming: Dictionary = gen.order.CrewInfo(int(player.hunt.get("crew", -1)))
	check(int(coming.get("to", -1)) == gen.island_index(land.island) and float(coming.arrive) > root.get_node("World").clock.minutes or int(coming.get("island", -1)) == gen.island_index(land.island), "her ship is on its way here")
	root.get_node("World").clock.minutes = maxf(float(coming.get("arrive", 0.0)), root.get_node("World").clock.minutes) + 1.0
	QW._hunt_tick(errands, player)
	root.get_node("World").clock.minutes = maxf(float(player.hunt.get("ashore", 0.0)), root.get_node("World").clock.minutes)
	for i in 40:  # (the spot they come from may be sea: it tries again each tick)
		QW._hunt_tick(errands, player)
		if raids.parties.values().any(func(p: Dictionary) -> bool: return p.task == "hunt"):
			hunted = true
			break
		player.global_position = spot + Vector3(i * 3.0, 0, 0)
		root.get_node("World").clock.minutes += 1.0  # (from another side each time: never where you are looking)
	check(hunted, "bounty hunters come for a known head")
	var party: Dictionary = raids.parties.values().filter(func(p: Dictionary) -> bool: return p.task == "hunt")[0] if hunted else {}
	if hunted:
		check(party.bodies.all(func(n: Node) -> bool: return int(n.get_meta("pirate_of", -1)) >= 0 and str(n.get_meta("wants").why) == "bounty"), "they are a real crew (%s), and say what they want" % str(gen.order.CrewInfo(int(party.bodies[0].get_meta("pirate_of"))).get("name", "?")))
		raids.fight(player)
		check(party.bodies.all(func(n: Node) -> bool: return n.hunts), "and they go for you")

	# --- Q6 a Marine post
	var site := {}
	var si := -1
	for i in gen.world.islands.size():
		for s: Dictionary in gen.world.islands[i].get("sites", []):
			if s.kind in ["base", "fortress", "hq"]:
				site = s
				si = i
				break
		if si >= 0:
			break
	check(si >= 0, "the world has a Marine post")
	if si >= 0:
		player.global_position = Vector3(site.pos[0], float(site.y) + 1.0, site.pos[1])
		QW._forts_tick(errands, player)
		var parts: Array = get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind", "") in ["fort_chest", "stores"])
		check(parts.size() == 2, "the post has a pay chest and stores (%d)" % parts.size())
		var c1: int = player.coins
		for n: Node3D in parts:
			QW.use_fort(errands, n)
		var key: String = parts[0].get_meta("fort")
		check(player.coins > c1 and player.forts[key].get("fort_chest") and player.forts[key].get("stores"), "both taken: the post is raided")
		check(int(gen.posts[key].coins) == 0 and float(gen.posts[key].food) == 0.0, "and there is nothing in them any more")
		QW.Forts.forget()
		await wait(2)
		QW._forts_tick(errands, player)
		check(get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind", "") == "stores" and not n.is_queued_for_deletion()).is_empty() and int(gen.posts[key].coins) == 0, "a raided post stays raided")

	# --- save keeps it
	player.maps = [wreck]
	var d: Dictionary = player.save_state()
	player.maps = []
	player.load_state(JSON.parse_string(JSON.stringify(d)))
	check(player.maps.size() == 1 and player.maps[0].key == wreck.key and not player.forts.is_empty(), "maps and raided posts survive a save")

	# --- Q7 new deeds
	var Deeds: GDScript = load("res://src/view/deeds.gd")
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return not n.knocked_out)
	var a: Node = folk[0]
	var b: Node = folk[1]
	a.faction = ""
	check(not Deeds.ask(a, "betray", null, 0.0).ok, "nobody to betray when you serve nobody")
	a.faction = "navy"
	Deeds.start(a, "betray", null)
	check(a.faction == "", "a deserter leaves their side")
	Deeds.arrive(a, "praise", b)
	check(b.memory.has_about("heard_good_word", "player"), "a good word reaches the one it was meant for")
	Deeds.arrive(a, "fetch", b)
	check(b.following, "someone fetched comes to you")


	# --- errands in steps (the guide's letter): each step a normal quest piece
	var isl1: Dictionary = gen.world.islands[1]
	var chain := {"giver": a.id, "giver_name": a.real_name, "step": 0, "title": "Sea Wolves", "offer": "...", "reward": 2000, "motive": "wolves",
		"steps": [{"kind": "visit", "text": "Find out where they lie", "island": isl1.name, "days": 6, "after": "They water here."},
			{"kind": "crew", "text": "Beat the crew of Test Wolves", "crew_id": 77, "crew": "Test Wolves", "days": 14},
			{"kind": "return", "text": "Tell them the sea is safe"}]}
	QW.start_chain(errands, chain)
	var key: String = "chain_" + a.id
	check(player.asks.has(key) and player.asks[key].kind == "visit" and errands.log_text().contains("Sea Wolves"), "a chain starts with its first step (sail there), in the journal")
	check(QW.markers(player).any(func(m: Dictionary) -> bool: return String(m.name).contains(isl1.name)), "...and the island is marked")
	player.global_position = Vector3(isl1.pos[0], 5.0, isl1.pos[1])
	QW.tick(errands, player)
	check(player.asks.get(key, {}).get("kind") == "crew", "reaching the island moves it on: now beat the crew")
	errands.on_crew_beaten(77)
	QW.tick(errands, player)
	check(player.asks.get(key, {}).get("kind") == "return", "beating that crew moves it on: go back and tell them")
	var saved: Dictionary = player.save_state()
	player.chains = {}
	player.asks = {}
	player.load_state(saved)
	check(player.chains.has(a.id) and int(player.chains[a.id].step) == 2 and player.asks.has(key), "a chain halfway through survives a save + load (its step too)")
	var c1: int = player.coins
	var tell: Array = errands.choices_for(a).filter(func(c: Dictionary) -> bool: return String(c.text).contains("Sea Wolves"))
	check(tell.size() == 1, "the giver has a line to end it")
	if not tell.is_empty():
		tell[0].call.call()
	check(player.coins >= c1 + 2000 and a.id in player.chains_done and not player.asks.has(key) and a.memory.has_about("helped_me", "player"),
		"telling them ends it: the reward, and they remember")
	chain.giver = b.id
	chain.step = 0
	QW.start_chain(errands, chain)
	player.asks["chain_" + b.id].deadline = world.clock.minutes - 1.0
	errands._asks_tick()
	check(not player.chains.has(b.id) and not player.asks.has("chain_" + b.id), "a step out of time ends the chain")
