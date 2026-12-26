extends "res://tests/test_base.gd"
## ADR-009 in the real game: yards build out of the island's stores, what you sink or shoot down is gone from the world's
## books, a pirate's purse is real, a ruin stays (and is saved), and an emptied world stays empty.

var scene := "res://src/view/main.tscn"


func _init() -> void:
	scene_path = scene


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world := root.get_node("World")
	var naval := root.get_node("Naval")
	await wait(20)
	var n: int = gen.world.islands.size()
	var yards: Array = get_nodes_in_group("shipyard")
	check(yards.size() >= 1, "there are shipyards (%d on %d islands)" % [yards.size(), n])
	var yard: Node = yards[0]
	var y: Dictionary = gen.yard(yard.name, yard.island)
	check(y.ship != "" and y.owner != "", "a yard has a real order on its slip: %s for %s, %d%%" % [y.label, y.owner, int(y.share * 100)])
	var h: Dictionary = gen.order.Haven(yard.island)
	check(h.fishers >= 1 and h.traders >= 1, "the island owns its boats (%d fishing, %d traders)" % [int(h.fishers), int(h.traders)])

	# the ship on the slip grows; frames first, then planks
	yard.show_work({"ship": "sloop", "label": "Sloop", "share": 0.2, "for": "crew:1", "owner": "x", "short": "", "queue": 0, "stock": 0.5})
	check(yard._frames != null and yard._skin == null, "at 20% you see her frames")
	yard.show_work({"ship": "sloop", "label": "Sloop", "share": 0.7, "for": "crew:1", "owner": "x", "short": "timber", "queue": 0, "stock": 0.0})
	check(yard._skin != null and yard._label.text.contains("timber") and not (yard.get_node("Log0") as Node3D).visible, "at 70% she is half planked; no timber: the stacks are gone and the sign says so")

	# a day of work takes real timber
	var rid: String = gen.world.islands[yard.island].get("id", "gen_%d" % yard.island)
	gen.order.OrderForPlayer(yard.island, "cutter")
	gen.live()
	world.clock.minutes += 1440.0
	gen.live()
	var mine: Dictionary = gen.yard(yard.name, yard.island)
	check(mine["for"] == "player" and mine.share > 0.0, "your ship goes on the slip and work begins (%d%% after a day)" % int(mine.share * 100))
	gen.ledger[rid].market.timber = 0.0
	gen.ledger[rid].market.iron = 0.0
	var share: float = mine.share
	world.clock.minutes += 1440.0
	gen.order.AdvanceWorld(world.clock.minutes, 5, 0.0, false, gen.ledger, gen.shipments, "")
	mine = gen.yard(yard.name, yard.island)
	check(mine.short != "" and is_equal_approx(mine.share, share), "no timber or iron: her work stands still (waits for %s)" % mine.short)

	# boats you sink are off the books
	var fishers: float = gen.order.Haven(yard.island).fishers
	gen.order.BoatLost(yard.island, true)
	check(gen.order.Haven(yard.island).fishers == fishers - 1, "a fishing boat sunk is one fewer")

	# a pirate's purse
	var crew := {}
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 200000.0, world.clock.minutes):
		if e.kind == "pirate" and int(e.coins) > 0:
			crew = e
			break
	check(not crew.is_empty() and str(crew.doing_text) != "", "a crew has coins and something it is doing (%s: %d coins, %s)" % [crew.get("name", ""), int(crew.get("coins", 0)), crew.get("doing_text", "")])
	var purse: Dictionary = gen.order.TakePurse(int(crew.id))
	check(int(purse.coins) == int(crew.coins) and int(gen.order.CrewInfo(int(crew.id)).coins) == 0, "what you take from them is what they had, and they have it no more")
	gen.order.Shipwreck(int(crew.id), world.clock.minutes)
	check(not gen.order.Nearby(0.0, 0.0, 200000.0, world.clock.minutes).any(func(e: Dictionary) -> bool: return e.kind == "pirate" and int(e.id) == int(crew.id)), "shipwrecked: they have no ship to be seen on")

	# a house comes down
	var house: Node3D = null
	for b: Node in gen.get_children():
		if b.has_meta("half") and not str(b.name).begins_with("Marine") and str(b.name) != player.home:
			house = b
			break
	check(house != null, "there is a house near the start")
	if house:
		var nm := str(house.name)
		var i: int = gen.island_index(gen.island_near(house.global_position))
		var id: String = gen.world.islands[i].get("id", "gen_%d" % i)
		var people := int(gen.ledger[id].population)
		gen.struck(house, 20.0, false)
		check(not gen.ruins.has(nm), "one ball doesn't bring a house down")
		for k in 40:
			if gen.ruins.has(nm):
				break
			gen.struck(house, 20.0, false)
		await wait(3)
		var left: Node = gen.get_node_or_null(nm)
		check(gen.ruins.has(nm) and left != null and left.has_meta("ruin"), "enough of them and it is a ruin (%s)" % nm)
		check(int(gen.ledger[id].population) < people and int(gen.order.Haven(i).ruins) == 1, "some of those who lived there are dead (%d -> %d)" % [people, int(gen.ledger[id].population)])
		var saved: Dictionary = gen.order_state()
		gen.load_order({"text": saved.text})
		await wait(2)
		check(not gen.get_node(nm).has_meta("ruin"), "a save from before it stands again")
		gen.load_order(saved)
		await wait(2)
		check(gen.get_node(nm).has_meta("ruin") and gen.ruins.has(nm), "the ruin is in the save")

	# everybody
	check(gen.order.Souls > 1000, "the world has people (%d)" % gen.order.Souls)
	for r: Dictionary in gen.ledger.values():
		r.population = 0
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 400000.0, world.clock.minutes):
		if e.kind == "pirate":
			gen.order.CrewBeaten(int(e.id), world.clock.minutes, "", false)
	for k in 5:
		world.clock.minutes += 1440.0
		gen.order.AdvanceWorld(world.clock.minutes, k, 0.0, false, gen.ledger, gen.shipments, "")
	var alive := 0
	for r: Dictionary in gen.ledger.values():
		alive += int(r.population)
	var ships: int = gen.order.Nearby(0.0, 0.0, 400000.0, world.clock.minutes).filter(func(e: Dictionary) -> bool: return e.kind == "pirate").size()
	check(alive < 400 and ships < 40, "with the towns dead nobody comes to take their place (%d people washed ashore, %d crews)" % [alive, ships])
