extends "res://tests/test_base.gd"
## Matter ashore (ADR-023, law 1): arms, drops, chests, stores, hoards. The sum of what things are made of before = after.

var gen: Node
var errands: Node
var _last := {}


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "7")


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func _add(to: Dictionary, good: String, units: float) -> void:
	to[good] = float(to.get(good, 0.0)) + units


## Iron, timber, cloth and food: on the islands, in arms, on traders' counters, in your bag and chests, on the ground, on the sea floor.
func _sum() -> Dictionary:
	var out := {}
	for r: Dictionary in gen.ledger.values():
		for g: String in ["iron", "timber", "cloth", "food"]:
			_add(out, g, gen.Books.stock(r, g))
	for s: Dictionary in gen.shops.values():
		var h: Dictionary = gen.TradePosts.Shop.holds(s, errands.items)
		for g: String in h:
			_add(out, g, h[g])
	var arms: Dictionary = gen.Arms.holds(gen)
	for g: String in arms:
		_add(out, g, arms[g])
	var floor_: Dictionary = gen.order.SeaFloor()
	for g: String in floor_:
		_add(out, g, floor_[g])
	for b: Dictionary in gen.posts.values():
		_add(out, "food", float(b.food))
		_add(out, "timber", float(b.timber))
	for s: Dictionary in player.stories.values():
		for g: String in s.scene.get("stock", {}):
			_add(out, g, float(s.scene.stock[g]))
	var piles: Array = [player.bag]
	for h: String in player.stash:
		piles.append(player.stash[h])
	for d: Dictionary in player.dropped:
		piles.append({d.id: d.n})
	for pile: Dictionary in piles:
		for id: String in pile:
			var it: Dictionary = errands.items.items[id]
			if it.has("good") or it.kind == "food":
				var m: Array = gen.TradePosts.Shop.matter(errands.items, id)
				_add(out, m[0], float(m[1]) * int(pile[id]) / float(it.get("pack", 1)))
	return out


func _same(what: String, slack := 0.02) -> void:
	var now := _sum()
	var off: Array = []
	for g: String in ["iron", "timber", "cloth", "food"]:
		if absf(float(now.get(g, 0.0)) - float(_last.get(g, 0.0))) > slack:
			off.append("%s %+.2f" % [g, float(now.get(g, 0.0)) - float(_last.get(g, 0.0))])
	check(off.is_empty(), "%s: nothing made, nothing gone %s" % [what, off])
	_last = now


func run() -> void:
	await wait(60)
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	player.god = true
	player.guide.over = true
	gen.set_process(false)  # (the world's own day stands still: only what we do here counts)
	gen.get_node("OrderShips").set_physics_process(false)
	gen.get_node("OrderShips/Raids").set_physics_process(false)
	await _arms()
	await _thrown()
	await _chests()
	await _small()
	_forts()
	await _hoards()
	_word()
	await _burnt()
	await _people()


## Weapons of a landing party: lent, taken, buried, handed back.
func _arms() -> void:
	var raids: Node = gen.get_node("OrderShips/Raids")
	var now: float = root.get_node("World").clock.minutes
	var e: Dictionary = gen.order.Drawable(player.global_position.x, player.global_position.z, 200000.0, now, 200, -1).filter(func(c: Dictionary) -> bool: return c.kind == "pirate" and int(c.members) > 5)[0]
	var key := "c%d" % int(e.id)
	gen.Arms.stock(gen, key, "pirate", int(e.members))  # (the books open)
	_last = _sum()
	var spot := Vector2(player.global_position.x + 14.0, player.global_position.z)
	var party: Dictionary = raids.spawn("m1", e, "raid", spot)
	check(party.bodies.all(func(n: Node) -> bool: return n.weapon != "" and n.get_meta("arms_of") == key), "a landing party is armed out of its crew's chest")
	_same("a party armed")
	var man: Node3D = party.bodies[0]
	var had: String = man.weapon
	man.kill("player")
	load("res://src/view/downed.gd").search(player, man)
	check(int(player.bag.get(had, 0)) >= 1, "you take his %s" % had)
	_same("a weapon taken")
	party.bodies[1].kill("player")
	errands.bodies.bury(party.bodies[1], party.bodies[1].global_position)
	await wait(3)
	_same("one buried with what he had")
	var was := float(gen.arms[key].iron) + float(gen.arms[key].timber)
	for n: Variant in party.bodies:
		if is_instance_valid(n):
			n.queue_free()
	raids.parties.erase("m1")
	await wait(3)
	check(float(gen.arms[key].iron) + float(gen.arms[key].timber) > was, "the rest take theirs home")
	_same("the party gone")
	# an empty chest: they buy, or come with less
	gen.arms[key].merge({"iron": 0.0, "timber": 0.0}, true)
	_last = _sum()
	var poor: Dictionary = raids.spawn("m2", e, "raid", spot)
	_same("a party from an empty chest (%s)" % [poor.bodies.map(func(n: Node) -> String: return n.weapon)])
	var saved: Dictionary = gen.Arms.save_state(gen)
	var out := 0.0
	for n: Node in poor.bodies:
		if n.weapon != "":
			out += float(gen.TradePosts.Shop.matter(errands.items, n.weapon)[1])
	check(absf(float(saved[key].iron) + float(saved[key].timber) - float(gen.arms[key].iron) - float(gen.arms[key].timber) - out) < 0.01, "a save puts the arms in their hands back into the chest")
	for n: Variant in poor.bodies:
		n.queue_free()
	raids.parties.erase("m2")
	await wait(3)
	gen.Arms.ended(gen, int(e.id), gen.ledger.values()[0])
	_same("a crew that is no more leaves its arms ashore")


## A knife thrown lies there, on the ground or in the sea; a grenade's iron stays in the world; stones come off the ground.
func _thrown() -> void:
	var items: Dictionary = errands.items.items
	player.bag = {"throwing_knife": 2, "grenade": 2, "shot": 6}
	player.dropped = []
	_last = _sum()
	var at: Vector3 = player.global_position
	for id: String in ["throwing_knife", "grenade"]:
		var thing: Node3D = load("res://src/view/player/thrown.gd").new()
		gen.add_child(thing)
		player.bag[id] -= 1
		thing.fly(player, id, items[id], at + Vector3.UP * 1.6, at + Vector3(6, 0, 3))
		await wait(20)
		await wait(200)
		check(not is_instance_valid(thing), "%s: the flight is over" % id)
		_same("a %s thrown" % id)
	check(player.dropped.size() == 1 and player.dropped[0].id == "throwing_knife", "the knife lies where it fell: %s" % str(player.dropped))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(player.save_state()))
	check(saved.dropped.size() == 1, "and is in the save")
	var wet: Node3D = load("res://src/view/player/thrown.gd").new()
	gen.add_child(wet)
	player.bag.throwing_knife -= 1
	wet.fly(player, "throwing_knife", items.throwing_knife, Vector3(90000, 6, 90000), Vector3(90004, -3, 90000))
	await wait(120)
	_same("one thrown into the deep sea")
	var T: RefCounted = player.stealth.tricks
	T.pebbles = 0
	player.stealth._ground = "wood"
	T._throw = 0.0
	T.stone(at + Vector3(5, 0, 0))
	check(T.pebbles == 0 and T._throw < 0.6, "no stone to throw on a wooden floor")
	player.stealth._ground = "dirt"
	T._throw = 0.0
	T.stone(at + Vector3(5, 0, 0))
	check(T.pebbles == T.PEBBLES - 1, "off bare ground you take some and throw one")


## Each house has a chest of its own, yours too; other people keep their coins at home, not in their pocket.
func _chests() -> void:
	var C: GDScript = errands.Chests
	player.home = "HouseA"
	player.bag = {"cutlass": 1, "meal": 2}
	player.stash = {}
	_last = _sum()
	errands._move(player.bag, C.of(player, "HouseA"), "cutlass")
	_same("a cutlass in your chest")
	check(not C.yours(player, "HouseB") and C.yours(player, "HouseA"), "another house's chest hasn't got it")
	player.rent_until = 1.0
	errands._rent_tick()
	check(player.home == "" and C.yours(player, "HouseA"), "the rent is over: it waits there")
	player.stash_until["HouseA"] = 0.0
	C.tick(player, 1.0e9)
	check(player.stash.is_empty(), "a week later it is theirs")
	_same("what you never fetched is the island's")
	errands._box().close()
	var old: Dictionary = C.clean({"fish": 2}, "HouseC")
	check(old == {"HouseC": {"fish": 2}}, "an older save: your things are at home")
	var who: Node3D = null
	for n: Node3D in get_nodes_in_group("npc"):
		if n.get_meta("row", -1) < 0 and n.coins > 100.0 and n._stats.get("home") is Array and not gen.house_near(Vector2(n._stats.home[0], n._stats.home[1]), C.BY_DOOR).is_empty() and not n.has_meta("purse_of"):
			who = n
			break
	if who == null:
		check(false, "somebody has a house")
		return
	var all: float = gen.all_coins()
	var had: float = who.coins
	C.pocket(who)
	var at_home := C.coins(gen) as float
	check(absf(who.coins - had * 0.4) < 1.5 and absf(at_home - had * 0.6) < 1.5, "most of it is at home (%d of %d)" % [int(at_home), int(had)])
	check(absf(gen.all_coins() - all) < 0.01, "no coin made")
	var saved: Dictionary = C.clean_pages(JSON.parse_string(JSON.stringify(gen.chests)))
	check(saved.size() == gen.chests.size(), "the chests are in the save")
	root.get_node("World").clock.minutes += 1440.0
	C.morning(gen)
	check(absf(who.coins - had) < 0.01 and gen.chests.is_empty() and absf(gen.all_coins() - all) < 0.01, "the next day it is in their hands again")


## What is not there is not given, and a part that is no use stays.
func _small() -> void:
	var r: Dictionary = gen.ledger.values()[0]
	r.market.iron = 3.0
	check(not errands.Books.draw_all(r, "iron", 5.0) and float(r.market.iron) == 3.0, "three units are no five: they stay")
	r.market.iron = 400.0
	var region: Dictionary = errands._region_named(gen.island_on(player.global_position))
	var stall := Node3D.new()
	stall.name = "StallTest"
	gen.add_child(stall)
	stall.global_position = player.global_position
	player.bag = {}
	_last = _sum()
	var what: String = player.stealth.take_from(stall)
	check(what != "", "something lay on the counter (%s)" % what)
	_same("taken off a counter")
	var keep: Array = [region.food, region.market.duplicate()]
	region.food = 0.0
	region.market = {"iron": 0.0, "timber": 0.0, "cloth": 0.0}
	check(player.stealth.take_from(stall) == "", "an island with nothing has nothing on its counters")
	region.food = keep[0]
	region.market = keep[1]
	stall.queue_free()
	# a uniform off a soldier
	_last = {}
	var ships: Node = gen.get_node("OrderShips")
	var m: Node3D = load("res://src/view/npcs/character.tscn").instantiate()
	m.name = "Marine_m"
	m.stats = ships.soldier("m", 0, Vector2(player.global_position.x, player.global_position.z + 3.0), player.global_position.y, false)
	m.position = player.global_position + Vector3(0, 0.3, 3)
	gen.add_child(m)
	gen.Arms.stock(gen, "p_test_0", "soldier", 6)
	_last = _sum()
	gen.Arms.issue(gen, m, "p_test_0", "soldier", 6)
	_same("a guard armed")
	m.kill("player")
	player.stealth.tricks.take_uniform(m)
	check(int(player.bag.get("navy_uniform", 0)) == 1 and player.stealth.tricks.disguise == "navy", "his coat is in your bag and on your back")
	player.stealth.tricks.take_uniform(m)
	check(int(player.bag.get("navy_uniform", 0)) == 1, "he had only one")
	_same("a uniform taken")
	player.stealth.tricks.drop_disguise()
	await wait(2)


## A Marine post's chest and stores hold what was paid for, and nothing once they are taken.
func _forts() -> void:
	var F: GDScript = gen.Forts
	var coins: float = gen.all_coins()
	_last = _sum()
	var isl: String = gen.world.islands[0].name
	var b: Dictionary = F.content(gen, "fort_t", "base", isl, {})
	check(int(b.coins) > 0 and float(b.food) > 0.0, "pay day: %s" % str(b))
	_same("the stores are bought on the island")
	check(absf(gen.all_coins() - coins) < 0.01, "and the pay is the Marines' own")
	b.coins = 0
	player.coins += 1500 if int(b.day) > -1000 else 0
	player.coins -= 1500 if int(b.day) > -1000 else 0
	check(int(F.content(gen, "fort_t", "base", isl, {}).coins) == 0, "taken, it is empty till the next pay day")
	b.day = int(b.day) - 8
	check(int(F.content(gen, "fort_t", "base", isl, {}).coins) > 0, "a week later they are paid again")
	check(F.clean(JSON.parse_string(JSON.stringify(gen.posts))).fort_t.coins == gen.posts.fort_t.coins, "saved")


## A party's chest stays in the ground, through a save, until somebody digs it up.
func _hoards() -> void:
	var raids: Node = gen.get_node("OrderShips/Raids")
	var now: float = root.get_node("World").clock.minutes
	var e: Dictionary = gen.order.Drawable(player.global_position.x, player.global_position.z, 200000.0, now, 200, -1).filter(func(c: Dictionary) -> bool: return c.kind == "pirate" and float(c.coins) > 1000.0)[0]
	var all: float = gen.all_coins()
	var dig: Dictionary = raids.spawn("h1", e, "dig", Vector2(player.global_position.x + 12.0, player.global_position.z))
	check(is_instance_valid(dig.chest) and gen.hoards.size() >= 1 and absf(gen.all_coins() - all) < 1.5, "a crew buries its own coins (%s)" % str(gen.hoards))
	for n: Variant in dig.bodies:
		n.queue_free()
	raids.parties.erase("h1")
	await wait(3)
	var saved: Array = gen.Hoards.clean(JSON.parse_string(JSON.stringify(gen.hoards)))
	check(JSON.stringify(saved) == JSON.stringify(gen.Hoards.clean(gen.hoards)) and absf(gen.all_coins() - all) < 1.5, "they leave, the chest stays, and is in the save")
	var QW: GDScript = errands.QuestWorld
	player.maps = []
	QW.give_map(errands, "crew%d_1" % int(e.id), "test", int(e.id))
	check(player.maps.size() == 1 and player.maps[0].key == "h1", "their chart leads to that very chest")
	var had: int = player.coins
	raids.take(gen.Hoards.node("h1"))
	check(player.coins > had and absf(gen.all_coins() - all) < 1.5 and gen.Hoards.find(gen, "h1").is_empty(), "you dig it up: %d coins" % (player.coins - had))
	QW._maps_tick(errands, player)
	check(player.maps.is_empty(), "the map is done")
	# a crew comes back for its own
	gen.Hoards.bury(gen, "h2", player.global_position + Vector3(5000, 0, 0), 300, int(e.id))
	gen.Hoards.find(gen, "h2").day = -100
	gen.order.GivePurse(int(e.id), -300.0, "", 0.0)
	all = gen.all_coins()
	gen.Hoards.morning(gen)
	check(gen.Hoards.find(gen, "h2").is_empty() and absf(gen.all_coins() - all) < 1.5, "after a while they dig it up themselves")


## A price from elsewhere is as old as the word of it.
func _word() -> void:
	var PN: GDScript = gen.PriceNews
	var book := {}
	var there: Dictionary = gen.ledger.values()[1].duplicate(true)
	PN.note(book, 1, {"x": there}, ["iron"])
	var first: float = book["1"].x.iron
	there.market.iron = 0.01
	PN.note(book, 2, {"x": there}, ["iron"])
	var heard: Dictionary = PN.of(book, "x", 2, 1440.0)
	check(float(book["2"].x.iron) > first and float(heard.prices.iron) == first and int(heard.days) == 1, "a day's sail away they know yesterday's price (%.1f, now %.1f)" % [first, book["2"].x.iron])
	var t := Time.get_ticks_usec()
	PN.note(book, 3, gen.ledger, errands.goods.keys())
	print("a day of prices: %.2f ms for %d islands" % [(Time.get_ticks_usec() - t) / 1000.0, gen.ledger.size()])
	var w: Dictionary = gen.heard_prices(gen.world.islands[0].name, gen.world.islands[1].name)
	check(not w.is_empty() and w.prices.has("iron"), "and there is some word on the first day")


## Stacks of stores in a story are the island's own; what burns is gone, what you leave goes back. A drink costs a drink, a fire wood.
func _burnt() -> void:
	var isl: String = gen.island_on(player.global_position)
	var st: Node = errands.stories
	var at: Vector3 = player.global_position
	_last = _sum()
	player.stories["t"] = {"key": "t", "v": {"home": isl}, "scene": {"x": at.x, "z": at.z, "do": "burn", "say": "..."}}
	st._stacks(player, player.stories.t)
	_same("three stacks piled up")
	var stacks: Array = st._piles.t.duplicate()
	st.look(stacks[0])
	var now := _sum()
	check(absf(_last.timber - now.timber - 2.0) < 0.01 and absf(_last.food - now.food - 2.0) < 0.01, "one burns: two timber and two food are gone (%.2f, %.2f)" % [_last.timber - now.timber, _last.food - now.food])
	_last = now
	st._drop("t")
	player.stories.erase("t")
	_same("the other two go back to the island")
	check(is_instance_valid(stacks[1]) and not stacks[1].is_in_group("interactable"), "and stand there while you are about")
	player.global_position = at + Vector3(0, 30, 400)
	st._clear_away(player)
	await wait(2)
	check(not is_instance_valid(stacks[1]), "cleared away once you have gone")
	player.global_position = at
	var who: Node3D = load("res://src/view/npcs/character.tscn").instantiate()
	who.name = "Drinker"
	who.stats = gen.get_node("OrderShips").soldier("d", 0, Vector2(at.x, at.z + 3.0), at.y, false)
	who.position = at + Vector3(0, 0.3, 3)
	gen.add_child(who)
	var region: Dictionary = errands._region_named(isl)
	who.coins = 10.0
	var had: Array = [float(region.food), errands.Books.purse(region)]
	check(who.pastime._pays(who) and who.pastime._pays(who) and not who.pastime._pays(who), "ten coins are two drinks")
	check(absf(had[0] - float(region.food) - 0.2) < 0.001 and absf(errands.Books.purse(region) - had[1] - 8.0) < 0.01, "out of the island's stores, into its purse")
	var wood := float(region.market.timber)
	var pit: Node3D = gen.get_node("OrderShips").shore.fire(who, at)
	check(float(region.market.timber) == wood - 1.0, "a camp fire burns wood")
	region.market.timber = 0.0
	check(gen.get_node("OrderShips").shore.fire(who, at) == null, "no wood, no fire")
	region.market.timber = wood
	if pit:
		pit.queue_free()
	who.queue_free()


## A parcel where all with a name live far from the board; a deal needs somebody there.
func _people() -> void:
	var life: Node = gen.get_node("NoticeLife")
	var isl: String = gen.island_on(player.global_position)
	var folk: Array = life._theirs(life._calm(life.folk_on(isl))).slice(0, 4)
	var board: Vector3 = errands.QuestWorld.board_of(player, isl)
	if folk.size() >= 3 and board.is_finite():
		for n: Node3D in folk:
			n._stats.home = [board.x + 1500.0, board.z + 20.0 * folk.find(n)]
			n.coins = 2000.0
		var n_: Dictionary = life._parcel(isl, errands._region_named(isl), folk)
		check(not n_.is_empty(), "a parcel is posted though they all live over 900 m from the board")
	else:
		check(false, "people and a board on %s" % isl)
	var done := [0]
	var call := func() -> void: done[0] += 1
	for n: Node3D in get_nodes_in_group("npc"):
		n.set_physics_process(false)
	errands.Clerk.deal(errands, "dock", player.global_position, call)
	check(done[0] == 0, "nobody there: no deal")
	var who: Node3D = folk[0]
	who.set_physics_process(true)
	who.doing = "work"
	who.action = "idle"
	who.global_position = player.global_position + Vector3(2, 0.2, 0)
	errands.Clerk.deal(errands, "dock", player.global_position, call)
	check(done[0] == 1, "with somebody of the place beside you it is done")
