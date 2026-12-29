extends "res://tests/test_base.gd"
## 2026-12-29 (ADR-020): every trader has a bench and a store with real stock; they carry little and take you there;
## what is sold, stolen, returned or made is conserved.

const Shop := preload("res://src/sim/shop.gd")
const Books := preload("res://src/sim/books.gd")


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


## A good in one island: in the stores and on the counters.
func _all(gen: Node, items: Dictionary, island: String, good: String) -> float:
	var sum: float = Books.stock(root.get_node("Errands")._region_named(island), good)
	for s: Dictionary in gen.shops.values():
		if s.island == island:
			sum += float(Shop.holds(s, items).get(good, 0.0))
	return sum


func run() -> void:
	await wait(30)
	var errands: Node = root.get_node("Errands")
	var gen: Node = main.get_node("Generated")
	var posts: Node = gen.get_node("TradePosts")
	var items: Dictionary = errands.items
	var world: Node = root.get_node("World")
	var box: Node = get_first_node_in_group("dialogue_box")
	var traders: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.get_meta("row", -1) < 0)

	# --- everybody has their own, nothing stands in anything
	check(traders.size() > 20 and traders.all(func(n: Node) -> bool: return gen.world.posts.has(n.id) and gen.shops.has(n.id)), "all %d traders have a bench, a store and stock" % traders.size())
	var names := {}
	for q: Dictionary in gen.world.posts.values():
		names[q.bench] = true
	check(names.size() == gen.world.posts.size(), "no two share a bench")
	var clash := 0
	for s: Dictionary in gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "store"):
		for h: Dictionary in gen.world.props:
			if h.type == "house" and Vector2(h.pos[0] - s.pos[0], h.pos[1] - s.pos[1]).length() < minf(h.size[0], h.size[2]) / 2.0 + 1.1:
				clash += 1
	check(clash == 0, "no store stands in a house (%d)" % clash)
	var uneven: Array = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "store" and absf(float(p.y) - gen.terrain.terrain.height(p.pos[0], p.pos[1])) > 0.05)
	check(uneven.is_empty(), "every store stands on its ground")

	# --- the start trader: pockets, bench, store
	var t: Node3D = traders.filter(func(n: Node) -> bool: return n.island == gen.world.islands[0].name)[0]
	var shop: Dictionary = gen.shops[t.id]
	print("  start shop: ", shop)
	check(shop.me.keys().all(func(id: String) -> bool: return Shop.size(items, id) == "small") and shop.me.size() <= 7, "they carry only small things")
	check(shop.bench.size() > shop.me.size(), "most kinds lie on the bench")
	check(shop.store.keys().all(func(id: String) -> bool: return Shop.size(items, id) == "huge" or int(shop.store[id]) >= 10), "the store holds the long things and the loads")
	var bench: Vector3 = posts.spot(t, "bench")
	gen.terrain.stream_around(Vector2(bench.x, bench.z), 999)
	gen.stream_props(Vector2(bench.x, bench.z), 100000)
	await wait(5)
	var stall: Node3D = gen.get_node_or_null(NodePath(str(gen.world.posts[t.id].bench)))
	var shed: Node3D = gen.get_node_or_null(NodePath(str(gen.world.posts[t.id].store)))
	check(stall != null and shed != null and stall.has_node("Counter") and shed.has_node("Counter"), "both are built, with something to press E at")

	# --- away from the bench: they tell you where, and take you
	player.coins = 1000000
	var out: Vector3 = bench + (posts.front(t, "bench") - bench) * 5.0
	out.y = gen.terrain.terrain.height(out.x, out.z) + 0.3
	t.global_position = out
	player.global_position = out + Vector3(1.5, 0.5, 0)
	world.clock.minutes = 1440.0 + 10.5 * 60.0
	await wait(60)
	t.global_position = out
	player.global_position = out + Vector3(1.5, 0.3, 0)
	errands.open_shop(t, "", "bench")
	var row: Array = box._choices.filter(func(c: Dictionary) -> bool: return c.has("item"))
	check(not posts.at(t, "bench") and not row.is_empty() and row[0].acts[0].text == "Take me there", "away from it, the bench is only told about (\"%s\")" % box.last_line)
	row[0].call.call()
	check(t.has_meta("leads") and not paused, "...and they walk you there")
	for k in 220:
		await wait(10)
		player.global_position = t.global_position + Vector3(1.2, 0.3, 0.6)
		player.velocity = Vector3.ZERO
		if not t.has_meta("leads"):
			break
	check(posts.at(t, "bench"), "they stand at their bench now (%.1f m)" % posts._flat(t.global_position, bench))
	posts.lay_out(t.id)
	posts.lay_out(t.id)
	var hung := stall.get_node("Wares").get_child_count() if stall.has_node("Wares") else 0
	check(hung > 3, "what they have lies on it (%d things)" % hung)

	# --- a thing bought is off the bench; nothing is made on the way
	var isl: String = shop.island
	var iron := _all(gen, items, isl, "iron")
	var timber := _all(gen, items, isl, "timber")
	var gun: String = shop.bench.keys().filter(func(id: String) -> bool: return items.items[id].get("good") == "iron" and items.items[id].kind == "weapon")[0]
	var had := int(shop.bench[gun])
	var money: float = player.coins + t.coins
	errands._buy(t, gun, "bench")
	check(int(shop.bench.get(gun, 0)) == had - 1 and player.bag.get(gun) == 1, "a %s changes hands" % items.items[gun].name)
	check(absf(player.coins + t.coins - money) < 0.01, "so do the coins")
	check(absf(_all(gen, items, isl, "iron") + float(items.items[gun].units) - iron) < 0.01, "its iron is in your bag now, not gone, not new")
	posts.lay_out(t.id)
	errands._return(t, player.receipts[-1])
	check(int(shop.bench.get(gun, 0)) == had and absf(_all(gen, items, isl, "iron") - iron) < 0.01 and absf(player.coins + t.coins - money) < 0.01, "returned: all as it was")
	errands._buy(t, "shot")
	var shots := int(player.bag.shot)
	errands._sell(t, "shot")
	check(int(player.bag.shot) == shots - 1 and absf(_all(gen, items, isl, "iron") + float(shots - 1) * 2.0 / 6.0 - iron) < 0.01, "one shot sold back is a sixth of a bundle")
	player.bag = {}
	box.close()

	# --- sold out, and made anew out of the island's stores, as long as there are any
	for id: String in shop.bench.keys():
		if id == "fish" or id == "bandage":
			shop.bench.erase(id)
	var cloth := _all(gen, items, isl, "cloth")
	var food := _all(gen, items, isl, "food")
	Shop.restock(shop, items, errands._region_named(isl), t.id, int(shop.day) + 1)
	check(shop.bench.has("fish") and absf(_all(gen, items, isl, "food") - food) < 0.01 and absf(_all(gen, items, isl, "cloth") - cloth) < 0.01 and absf(_all(gen, items, isl, "timber") - timber) < 0.01, "a day later the bench is filled out of the island's stores: not a gram more")
	var poor := {"population": 10, "wealth": 100.0, "food": 0.0, "market": {"iron": 0.0, "timber": 0.0, "cloth": 0.0}}
	var bare := Shop.empty("x")
	Shop.restock(bare, items, poor, "x", 5)
	check(Shop.holds(bare, items).is_empty(), "nothing in the stores, nothing on the bench")
	var before := {}
	var after := {}
	for s: Dictionary in gen.shops.values():
		for g: String in Shop.holds(s, items):
			before[g] = float(before.get(g, 0.0)) + float(Shop.holds(s, items)[g])
	var two: Array = gen.shops.values().slice(0, 2)
	Shop.swap(two[0], two[1], items, 5)
	for s: Dictionary in gen.shops.values():
		for g: String in Shop.holds(s, items):
			after[g] = float(after.get(g, 0.0)) + float(Shop.holds(s, items)[g])
	check(before.keys().all(func(g: String) -> bool: return absf(before[g] - after[g]) < 0.01), "ships trade things between traders, none is lost")

	# --- thieves take what is there
	var small := int(shop.bench.values().reduce(func(a: int, b: int) -> int: return a + b, 0))
	var took: String = posts.steal(t.id, 7)
	check(took != "" and int(shop.bench.values().reduce(func(a: int, b: int) -> int: return a + b, 0)) == small - 1, "a thief's hand takes a real thing (%s)" % took)

	# --- asked in plain words
	var Acts: GDScript = load("res://src/view/talk_acts.gd")
	var said: Dictionary = Acts.wares(t, "Do you sell cutlasses?")
	check(not said.is_empty(), "asked for a cutlass: \"%s\"" % said.get("line", ""))
	said = Acts.wares(t, "show me your store")
	check(said.get("ok", false) and (t.has_meta("leads") or t.has_meta("outing")), "asked for the store, they go: \"%s\"" % said.get("line", ""))
	t.remove_meta("leads")

	# --- saved
	var d: Variant = JSON.parse_string(JSON.stringify(gen.trade_state()))
	var was := JSON.stringify(gen.shops[t.id].bench)
	gen.shops[t.id].bench = {}
	gen.load_trade(d)
	check(gen.shops[t.id].bench.size() > 0 and Shop.holds(gen.shops[t.id], items).get("iron", 0.0) > 0.0 and was.length() > 5, "counters survive a save")
