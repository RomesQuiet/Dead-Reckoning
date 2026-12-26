extends "res://tests/test_base.gd"
## Why fights start (developer, 2026-12-26): somebody wants something or has something against you, says so and waits; you can pay,
## say sorry, give in, walk off, or refuse. At sea the same. Neighbours with bad blood have it out, and the law stops them.

const Quarrel := preload("res://src/sim/quarrel.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var Q: GDScript = load("res://src/view/quarrels.gd")
	# --- pure: at sea
	var boat_ := {"kind": "pirate", "guns": 20, "your_guns": 4, "toll": 500}
	var sea := func(more: Dictionary) -> String: return Quarrel.sea(boat_.merged(more, true)).get("why", "")
	check(sea.call({"nature": "greedy", "load": 0}) == "" and sea.call({"nature": "greedy", "load": 12}) == "cargo", "the greedy want a cargo: an empty boat is let pass")
	check(sea.call({"nature": "cruel"}) == "prey" and sea.call({"nature": "cruel", "your_guns": 60}) == "", "the cruel pick on the weak and leave the strong alone")
	check(sea.call({"nature": "conqueror"}) == "" and sea.call({"nature": "conqueror", "their_waters": true}) == "waters" and sea.call({"nature": "conqueror", "flag": true}) == "flag", "a conqueror asks a toll in his own waters, and minds your flag")
	check(sea.call({"nature": "honourable", "load": 50}) == "" and sea.call({"nature": "adventurer", "load": 50}) == "" and sea.call({"nature": "honourable", "shot": true}) == "shot", "the honourable and the free spirits only answer")
	check(Quarrel.sea({"kind": "marine", "price": 0.0}).is_empty() and Quarrel.sea({"kind": "marine", "price": 300.0}).terms[0] == ["fine", 300] and Quarrel.sea({"kind": "marine", "price": 300.0, "corsair": true}).is_empty(), "the Marines want the price on your head, not you")
	# --- pure: ashore
	check(Quarrel.land([{"event": "hit_me", "about": "player", "weight": -10.0}, {"event": "insult", "about": "player", "weight": -3.0}], false, false) == "beat" and Quarrel.land([], true, false) == "arrest" and Quarrel.land([], false, true) == "side", "what they have against you is what they remember of you")
	check(Quarrel.forgives({"kindness": 0.9, "patience": 0.8, "pride": 0.2}, -20.0) and not Quarrel.forgives({"kindness": 0.1, "patience": 0.2, "pride": 0.9}, -40.0), "the kind forgive, the proud don't")

	# --- somebody you beat up yesterday
	var gen: Node = main.get_node("Generated")
	await wait(120)
	var someone: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.role not in ["soldier", "mentor", "trader"] and str(n._stats.get("actions", "")).ends_with("townsfolk.json"))
	check(someone.size() > 2, "people about (%d)" % someone.size())
	var a: Node3D = someone[0]
	a.traits.aggression = 0.9
	a._stats.traits.aggression = 0.9
	a.traits.bravery = 0.9
	a._stats.traits.bravery = 0.9
	a.traits.patience = 0.5
	a.memory.remember("beat_me_up", "player", -45.0)
	var hp: int = player.health.current
	player.global_position = a.global_position + Vector3(2.5, 0.2, 0)
	await wait(75)
	check(a.action == "warn" and a._bubble_left > 0.0 and player.health.current == hp, "first they say what it is about (%s: \"%s\")" % [a.action, a._bubble.text])
	check(Q.on(a) and Q.choices(a).size() >= 2 and a.can_talk(), "and wait for an answer (%s)" % ", ".join(Q.choices(a).map(func(c: Dictionary) -> String: return c.text)))
	await wait(330)
	check(a.action in ["attack_player", "block"], "no answer is an answer too (%s)" % a.action)
	check(Q.give_in(player), "in the fight T gives in")
	player.coins = 1000
	Q.yielded(a)
	paused = false
	await wait(45)
	check(a.action not in ["attack_player", "warn"] and player.coins == 600, "they take their share and leave it (%s, %d coins)" % [a.action, player.coins])
	a.take_hit(1, player.global_position, 0.0)
	await wait(60)
	check(a.action in ["attack_player", "block", "fight_foe"], "hit them and the talking is over (%s)" % a.action)
	a.memory.entries.clear()
	a.memory.remember("complimented", "player", 5.0)
	Q.settle(a)

	# --- walking off
	var b: Node3D = someone[1]
	b.set_meta("wants", {"why": "purse", "coins": 300, "nature": "greedy"})
	b.hunts = true
	player.global_position = b.global_position + Vector3(2.5, 0.2, 0)
	await wait(75)
	check(b.action == "warn" and Q.choices(b)[0].text.contains("300"), "a robber names a price (%s)" % b.action)
	player.coins = 500
	Q.pay(b, 300)
	paused = false
	await wait(40)
	check(player.coins == 200 and not b.hunts and b.action != "attack_player", "paid, and they let you be")
	b.remove_meta("wants")

	# --- neighbours
	var c: Node3D = someone[2]
	a.global_position = c.global_position + Vector3(2.0, 0.1, 0)
	Q.start_feud(a, c)
	await wait(260)
	check(Q.feuds.size() == 1 and a.foe == c or Q.feuds.is_empty(), "bad blood comes out")
	for i in 60:
		Q.tick(player, 1.0)
	check(Q.feuds.is_empty() and a.foe == null and c.foe == null, "and it ends")

	# --- a real ship
	var OrderShip: GDScript = load("res://src/view/order_ship.gd")
	var Order: GDScript = load("res://src/sim/order.gd")
	var pirate: Dictionary = {}
	for e: Dictionary in gen.order.Drawable(0.0, 0.0, 400000.0, root.get_node("World").clock.minutes, 200, -1):
		if e.kind == "pirate" and e.nature == "greedy" and int(Order.ship(e.ship).guns) >= 4:
			pirate = e
			break
	check(not pirate.is_empty(), "there is a greedy crew at sea")
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.global_position = Vector3(gen.world.islands[0].pos[0] + float(gen.world.islands[0].radius) + 1500.0, boat.global_position.y, gen.world.islands[0].pos[1])
	boat.cargo = {}
	var s: Node3D = OrderShip.new()
	s.entry = pirate
	s.key = "p%d" % int(pirate.id)
	s.plan = gen.get_node("OrderShips").course(pirate, root.get_node("World").clock.minutes)
	s.set_physics_process(false)
	gen.add_child(s)
	s.global_position = boat.global_position + Vector3(90, 0, 0)
	check(not s.hostile(), "nothing in your hold: she lets you pass")
	boat.cargo = {"timber": 20}
	check(s.hostile() and s.quarrel.why == "cargo", "twenty timber in it: she wants half")
	s._engaged = true
	check(s.waiting() and s.can_hail() and not s.fighting(), "she waits for an answer before she fires")
	var before: Dictionary = gen.order.TakePurse(int(pirate.id))
	var errands: Node = root.get_node("Errands")
	errands._sea_terms(s)[0].call.call()
	paused = false
	check(int(boat.cargo.timber) == 10 and not s.hostile() and not s.engaged(), "half the cargo, and she leaves you be")
	check(float(gen.order.TakePurse(int(pirate.id)).hold.get("timber", 0)) == 10.0 and before is Dictionary, "it is in her hold now")
