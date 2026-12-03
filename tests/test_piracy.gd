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
	player._toggle_boat()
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
	# The hold is saved with the boat.
	boat.cargo = {"iron": 5}
	var saved: Dictionary = boat.save_state()
	boat.cargo = {}
	boat.load_state(saved)
	check(boat.cargo.get("iron") == 5, "the hold survives a save + load")
