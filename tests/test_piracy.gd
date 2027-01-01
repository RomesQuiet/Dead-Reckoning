extends "res://tests/test_base.gd"
## ADR-001: robbing cargo ships. A shipment at sea is a real voyage; you board it from your boat, the cargo goes into
## your hold, the ship never arrives (its island hears when it's overdue), the law of its home island prices the
## crime (word starts at sea), and a trader fences the cargo onto their island's market.

const Market := preload("res://src/sim/market.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	await wait(30)
	# A seller ruled by the law (so robbing it is a crime someone prices), and a buyer.
	var from_id := ""
	var to_id := ""
	for id: String in gen.ledger:
		if from_id == "" and gen.politics.factions.get(errands.law_of(gen.ledger[id].name), {}).get("kind", "") in ["navy", "government", "kingdom"]:  # a law that puts a price on you
			from_id = id
	for id: String in gen.ledger:
		if id != from_id and id != "start":
			to_id = id
	check(from_id != "" and to_id != "", "a lawful island ships to another (%s -> %s)" % [from_id, to_id])
	# Out to sea in your boat, with a merchant ship's route passing right by you.
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	var start: Dictionary = gen.world.islands[0]
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 350.0)
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	var now: float = world.clock.minutes
	var ship := {"id": "test_ship", "from": from_id, "to": to_id, "good": "timber", "amount": 120.0, "depart": now - 60.0, "arrive": now + 60.0,
		"fx": sea.x, "fz": sea.y - 500.0, "tx": sea.x, "tz": sea.y + 500.0, "robbed": false}
	gen.shipments.append(ship)
	await wait(40)
	var node: Node3D = null
	for n: Node in get_nodes_in_group("merchant_ship"):
		if n.ship.id == "test_ship":
			node = n
	check(node != null, "a merchant ship at sea near you is there to see")
	if node == null:
		return
	check(absf(node.global_position.y - node.WATER_Y) < 0.01 and gen.terrain.terrain.height(node.global_position.x, node.global_position.z) < -1.0, "...sailing on the water, halfway along its route (physics)")
	# Board it: a strong crew wins.
	var stolen_from: String = errands.law_of(gen.ledger[from_id].name)
	var bounty_before: float = player.bounty.get("navy" if stolen_from == "navy" else stolen_from, 0.0)
	player.crew = ["a", "b", "c", "d", "e", "f"]  # a big crew behind you
	boat.global_position = node.global_position + Vector3(6, 0, 0)
	check(errands.ship_alongside(player) == node, "alongside it, E boards the merchant ship")
	check(errands.board_ship(player), "...you board it: its crew fights you on deck (ADR-002)")
	var naval: Node = root.get_node("Naval")
	for n: Node in naval.fight.get("crew", []):
		n.take_hit(9999, player.global_position, 0.0, "player")
	await wait(20)
	check(int(boat.cargo.get("timber", 0)) == 40 and ship.robbed, "you beat them and take the cargo: your hold is full with 40 timber (the rest goes overboard)")
	check(player.bounty.get("navy" if stolen_from == "navy" else stolen_from, 0.0) > bounty_before, "it's a crime: the law of its home island puts a price on you")
	check(player.word.deeds.any(func(d: Dictionary) -> bool: return d.island == "" and d.bounty > 0.0), "...and the word starts out at sea, where it happened")
	await wait(20)
	check(not is_instance_valid(node) or node.is_queued_for_deletion(), "the robbed ship is gone from the sea")
	# Overdue: the buyer never gets it, and hears so.
	gen.live()  # (the first call just starts the world's clock)
	world.clock.minutes = ship.arrive + 10.0
	gen.live()
	gen.population.Finish()
	check(gen.ledger[to_id].news.any(func(n: Dictionary) -> bool: return n.text.contains("never came")), "when it's overdue, its island hears the ship never came")
	check(not gen.shipments.any(func(s: Dictionary) -> bool: return s.id == "test_ship"), "...and it's off the sea for good")
	# Fence the cargo: back at the start dock, a trader buys it, no questions asked.
	check(player._boat == null, "(after the fight you stand on the prize: nobody put you back at your wheel)")
	boat.global_position = player.global_position + Vector3(3, 0, 0)
	var trader: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if n.role == "trader" and n.get_meta("row", -1) < 0:
			trader = n
	trader.global_position = player.global_position + Vector3(0, 0, 3)
	var region: Dictionary = gen.region_of(trader)
	var stock_before: float = region.market.get("timber", 0.0)
	var coins_before: int = player.coins
	var fence: Array = errands.choices_for(trader).filter(func(c: Dictionary) -> bool: return c.text.begins_with("Buy what's in my boat"))
	check(not fence.is_empty(), "a trader offers to buy what's in your hold")
	if not fence.is_empty():
		fence[0].call.call()
		check(boat.cargo.is_empty() and player.coins > coins_before and region.market.timber > stock_before + 39.0, "sold: coins for you (%d), the timber is on their island's market now" % (player.coins - coins_before))
	get_first_node_in_group("dialogue_box").close()
	# (2026-12-16) Honest cargo: buy goods by the load, the price here rises; sell them back; a fence never takes them.
	player.coins = 100000
	var cloth_before: float = region.market.get("cloth", 0.0)
	errands._cargo_trade(trader, boat, "cloth", true)
	errands._cargo_trade(trader, boat, "cloth", true)
	check(int(boat.cargo.get("cloth", 0)) == 10 and int(boat.bought.get("cloth", 0)) == 10 and player.coins < 100000 and float(region.market.get("cloth", 0.0)) <= maxf(cloth_before - 9.9, 0.0),
		"bought 10 cloth: in the hold as yours, paid for, taken from the island's stock")
	check(errands.choices_for(trader).filter(func(c: Dictionary) -> bool: return c.text.begins_with("Buy what's in my boat")).is_empty(), "nothing stolen aboard: no fence offer")
	var shed: Vector3 = gen.get_node("TradePosts").spot(trader, "store")
	trader.global_position = shed + Vector3(0, 0.3, 2.6)
	player.global_position = shed + Vector3(1.5, 0.5, 3.0)
	boat.global_position = player.global_position + Vector3(3, 0, 0)
	errands._cargo_menu(trader, boat, "")
	check(player.prices_seen.has(gen.island_of(trader)) and player.prices_seen[gen.island_of(trader)].goods.has("cloth"), "you remember this island's prices")
	var Trade: GDScript = load("res://src/sim/trade.gd")
	check(Trade.cargo_price(100.0, true) > Trade.cargo_price(100.0, false) and Trade.best_seen({"A": {"day": 1, "goods": {"cloth": 90}}, "B": {"day": 2, "goods": {"cloth": 140}}}, "cloth", "C").island == "B",
		"buying costs more than selling; the best place you know to sell is the dearest one you saw")
	var coins_mid: int = player.coins
	boat.cargo["timber"] = 3  # three stolen
	errands._cargo_trade(trader, boat, "cloth", false)
	check(int(boat.cargo.get("cloth", 0)) == 5 and player.coins > coins_mid, "sold 5 cloth back")
	errands._fence(trader, boat)
	check(int(boat.cargo.get("cloth", 0)) == 5 and not boat.cargo.has("timber"), "the fence takes only the stolen timber, your cloth stays")
	# (2026-12-16) Contracts: carry goods to an island short of them; its trader pays the price + the fee.
	errands._contract_offer(trader)  # (an offer, or "nothing worth the trip": either way no error)
	player.asks.erase("cargo_" + trader.id)
	player.asks["cargo_test"] = {"kind": "delivery", "giver_id": "nobody", "giver_name": "Old Pew", "good": "cloth", "units": 5, "to": trader.island, "pay": 300, "deadline": root.get_node("World").clock.minutes + 2880.0, "state": "open"}
	check(errands.log_text().contains("Carry 5 cloth") and errands.log_text().contains("(300 coins)"), "the journal shows the contract and its pay")
	var hand_in: Array = errands._deliveries(trader)
	check(hand_in.size() == 1, "the trader of the island it's for takes the delivery (5 cloth aboard)")
	var coins_c: int = player.coins
	if not hand_in.is_empty():
		hand_in[0].call.call()
	check(not player.asks.has("cargo_test") and not boat.cargo.has("cloth") and player.coins > coins_c + 300, "delivered: the goods go, the price and the fee come")
	player.asks["cargo_late"] = {"kind": "delivery", "giver_id": "nobody", "giver_name": "Old Pew", "good": "iron", "units": 5, "to": "Nowhere", "pay": 300, "deadline": root.get_node("World").clock.minutes - 1.0, "state": "open"}
	errands._asks_tick()
	check(not player.asks.has("cargo_late"), "a contract past its time fails")
	get_first_node_in_group("dialogue_box").close()
	# The hold is saved with the boat.
	boat.cargo = {"iron": 5}
	boat.bought = {"iron": 2}
	var saved: Dictionary = boat.save_state()
	boat.cargo = {}
	boat.bought = {}
	boat.load_state(saved)
	check(boat.cargo.get("iron") == 5 and boat.bought.get("iron") == 2, "the hold (and what you paid for) survives a save + load")
