extends "res://tests/test_base.gd"
## 2026-12-29 (developer: "adjust NPCs for the new simulation"): people know how things stand on their island; it shows in what they say,
## how they look and pass the day, and they buy real things at the benches.

const Times := preload("res://src/sim/times.gd")
const Chatter := preload("res://src/sim/chatter.gd")


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func run() -> void:
	await wait(30)
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var world: Node = root.get_node("World")
	var Talk: GDScript = load("res://src/view/talk.gd")
	var box: Node = get_first_node_in_group("dialogue_box")
	var goods: Dictionary = errands.goods
	var bad := {"population": 100, "food": 50.0, "wealth": 100.0, "news": [{"kind": "relief", "minutes": 0.0, "text": ""}]}
	check(Times.of(bad, {"iron": 1500.0}, goods, 60.0) == ["starving", "ruined", "short_iron", "relief"], "a ruined island in its people's words: %s" % str(Times.of(bad, {"iron": 1500.0}, goods, 60.0)))
	check(Times.of({"population": 100, "food": 2000.0, "wealth": 4000.0}, {}, goods, 0.0) == ["plenty", "rich"], "and a rich one")
	check(Times.weight(["starving", "ruined"]) < -0.9 and Times.weight(["rich", "plenty"]) > 0.5, "hard days weigh, good ones lift")
	check(Times.note(["starving", "short_iron"], 1.0, goods).contains("hungry") and Times.note([], 9.0, goods) == "", "the AI is told only what is out of the ordinary")
	var pool: Array = Talk.pool("chat")
	var said := {}
	for k in 200:
		said[Chatter.pick(pool, {"times": ["starving"], "traits": {}}, k / 200.0, [])] = true
	check(said.keys().any(func(l: String) -> bool: return l.contains("eaten") or l.contains("food ship")), "the hungry talk of food")
	check(not said.keys().any(func(l: String) -> bool: return l.contains("Tax man")), "...and not of the tax man")
	for k: String in Talk.lines():
		if k.begins_with("town_") or k.begins_with("buy_"):
			check(Talk.lines()[k].size() >= 2, "lines for %s" % k)

	# --- the start island falls on hard times: its people know, and show it
	var isl: String = gen.world.islands[0].name
	var r: Dictionary = gen.ledger.start
	var who: Node3D = gen._people.filter(func(n: Node) -> bool: return n.island == isl and n.role != "trader")[0]
	r.food = 10.0
	r.wealth = 100.0
	gen._times.clear()
	check("starving" in Talk.context(who).times, "%s knows there is no food" % who.real_name)
	box.open(who)
	Talk._town(box, who)
	var line: String = box.last_line
	box.close()
	check(["food", "hungry", "Empty", "empty", "leave", "grain"].any(func(w: String) -> bool: return line.contains(w)), "asked about the town: \"%s\"" % line)
	check(box._world_note(who).contains("go hungry"), "the AI knows it too")
	var sad: Array = who.manner.face(0.0, false, false, false, 0.0, -1.0) if who.manner else []
	var usual: Array = who.manner.face(0.0, false, false, false, 0.0, 0.0) if who.manner else []
	check(sad.is_empty() or sad[1] > usual[1] + 0.3 and sad[0] <= usual[0], "hard times show on their face")

	# --- better days: somebody shops at a real bench
	r.food = 400.0
	r.wealth = 1500.0
	gen._times.clear()
	var posts: Node = gen.get_node("TradePosts")
	var t: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.island == isl)[0]
	var bench: Vector3 = posts.spot(t, "bench")
	gen.stream_props(Vector2(bench.x, bench.z), 100000)
	gen.terrain.stream_around(Vector2(bench.x, bench.z), 999)
	player.global_position = bench + Vector3(7, 1.0, 7)
	world.clock.minutes = 1440.0 + 10.0 * 60.0
	await wait(60)
	t.global_position = posts.front(t, "bench")
	var stall: Node = gen.get_node(NodePath(str(gen.world.posts[t.id].bench)))
	var shop: Dictionary = posts.of(t)
	who.coins = 900.0
	who.traits.bravery = 0.1
	var food := int(shop.bench.get("fish", 0)) + int(shop.bench.get("meal", 0)) + int(shop.bench.get("feast", 0))
	var sum: float = who.coins + t.coins
	posts.shopper(who, stall)
	check(int(shop.bench.get("fish", 0)) + int(shop.bench.get("meal", 0)) + int(shop.bench.get("feast", 0)) == food - 1 and who.coins < 900.0 and absf(who.coins + t.coins - sum) < 0.01, "an islander buys something to eat off the bench: one less there, the coins are the trader's")
	who.coins = 200000.0
	who.traits.bravery = 0.9
	who.traits.aggression = 0.9
	who.role = "fisher"
	who.weapon = "knife"
	var iron: float = posts.Shop.holds(shop, errands.items).get("iron", 0.0)
	posts.shopper(who, stall)
	check(who.weapon != "knife" and float(errands.items.items[who.weapon].damage) > 7.0 and absf(posts.Shop.holds(shop, errands.items).get("iron", 0.0) + float(errands.items.items[who.weapon].units) * float(errands.items.items[who.weapon].good == "iron") - iron - 8.0) < 0.01, "a brave one buys a %s, and the old knife is on the bench now" % errands.items.items[who.weapon].name)
	who.coins = 20.0
	var before := JSON.stringify(shop.bench)
	posts.shopper(who, stall)
	check(JSON.stringify(shop.bench) == before, "with an empty purse they only look")
