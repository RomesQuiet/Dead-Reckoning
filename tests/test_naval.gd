extends "res://tests/test_base.gd"
## ADR-002: ship fights and boarding fights. Real cannonballs (physics), hulls, merchants striking their colours,
## boarding fights on a deck you stand on, retreating, pirate ships (patrol, fight, plunder, off-screen robbing),
## and the navy patrol you can fight off.

const Cannonball := preload("res://src/view/cannonball.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var naval: Node = root.get_node("Naval")
	await wait(30)
	# Physics: the aimed arc lands where it was aimed.
	var v := Cannonball.aim(Vector3(0, 1.5, 0), Vector3(40, 0.8, 0), 35.0)
	var p := Vector3(0, 1.5, 0)
	var dt := 1.0 / 60.0
	for k in 300:
		v.y -= Cannonball.GRAVITY * dt
		p += v * dt
		if p.x >= 40.0:
			break
	check(absf(p.y - 0.8) < 0.3, "a cannonball's arc lands where it was aimed (%.2f m off at 40 m)" % absf(p.y - 0.8))
	# Out at sea in your boat, a merchant ship nearby.
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	var start: Dictionary = gen.world.islands[0]
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 350.0)
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	var from_id := ""
	for id: String in gen.ledger:
		# a law that puts a price on you; the biggest such port (an islet can't crew a ship: the rest would be hired hands)
		if gen.politics.factions.get(root.get_node("Errands").law_of(gen.ledger[id].name), {}).get("kind", "") in ["navy", "government", "kingdom"] \
				and (from_id == "" or float(gen.ledger[id].population) > float(gen.ledger[from_id].population)):
			from_id = id
	var now: float = world.clock.minutes
	var ship := {"id": "naval_ship", "from": from_id, "to": "start", "good": "iron", "amount": 80.0, "depart": now - 60.0, "arrive": now + 60.0,
		"fx": sea.x + 30.0, "fz": sea.y - 500.0, "tx": sea.x + 30.0, "tz": sea.y + 500.0, "robbed": false}
	gen.shipments.append(ship)
	await wait(40)
	var m: Node3D = _merchant("naval_ship")
	check(m != null, "a merchant ship sails nearby")
	# Your broadside.
	naval._reload_left = 0.0
	var bounty0: float = player.bounty.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	check(naval.player_fire(player, m.global_position + Vector3.UP * 0.8), "attack on your boat fires a broadside where you aim")
	await wait(20)  # (they go off one after the other)
	check(get_tree_balls() == 3, "...three cannonballs fly")
	await wait(120)
	check(m.hull < m.HULL, "they hit its hull (%d%%)" % int(m.hull / m.HULL * 100.0))
	m.hull = m.HULL  # (the next broadside is only to try the reloads)
	# Each side of the boat has its own guns: the other rail is still loaded.
	naval._guns_left = [0.0, 0.0]
	var near_side := 1 if (m.global_position - boat.global_position).dot(boat.global_basis.x) >= 0.0 else 0
	check(naval.player_fire(player, m.global_position + Vector3.UP * 0.8) and not naval.player_fire(player, m.global_position + Vector3.UP * 0.8), "a side fires once, then reloads")
	check(float(naval._guns_left[near_side]) > 0.0 and float(naval._guns_left[1 - near_side]) == 0.0, "only the side that fired is reloading")
	await wait(120)
	check(player.bounty.values().reduce(func(a: float, b: float) -> float: return a + b, 0.0) > bounty0, "firing on a lawful ship is a crime: there's a price on you")
	check(get_tree_balls() == 0, "...and spent cannonballs are gone (hit or splashed)")
	# (2026-12-16) Shot types: chain cuts the rigging (she lies still, then gets under way), grape thins the crew.
	m.hull = m.HULL  # (the broadsides above beat her down: a ship that struck stays still on purpose)
	var chain: Node3D = Cannonball.new()
	chain.kind = "chain"
	chain.shooter = boat
	root.add_child(chain)
	chain._shot_effect(m)
	check(m._held_at >= 0.0 and m.has_meta("dismasted_until"), "chain shot: her rigging is cut, she lies still")
	m.set_meta("dismasted_until", 0)
	await wait(8)  # (several physics steps can fall in one drawn frame)
	check(not m.has_meta("dismasted_until") and m._held_at < 0.0, "...and she gets under way again when the time is up")
	var grape: Node3D = Cannonball.new()
	grape.kind = "grape"
	grape.shooter = boat
	root.add_child(grape)
	var boat_was: Vector3 = boat.global_position
	boat.global_position = m.global_position + Vector3(40, 0, 0)
	var life: Node = gen.get_node("ShipLife")
	if not life.crews.has(m):
		life._crew(m)
	await wait(5)
	var hands: Array = life.aboard(m)
	grape.global_position = hands[0].global_position + Vector3.UP
	grape._shot_effect(m)
	boat.global_position = boat_was
	check(hands.any(func(n: Node) -> bool: return n.health.current < n.health.maximum), "grape shot at close range hurts the very people on her deck (%s)" % [hands.map(func(n: Node) -> int: return n.health.current)])
	for n: Node in hands:
		n.health.heal_full()
	chain.queue_free()
	grape.queue_free()
	naval.shot = "chain"
	naval._guns_left = [0.0, 0.0]
	naval.player_fire(player, m.global_position + Vector3.UP * 0.8)
	check(root.find_children("*", "Node3D", true, false).any(func(n: Node) -> bool: return n.get_script() == Cannonball and n.kind == "chain" and n.damage < int(12.0 * float(boat.gun_damage))),
		"loaded with chain: the balls are chain shot and hole the hull less")
	naval.shot = "round"
	await wait(120)
	m.remove_meta("dismasted_until")  # (leave her as the checks below expect: sailing, whole, her full crew)

	m.hold_still(false)
	m.hull = m.HULL
	# Beaten, it strikes its colours and stops.
	m.hull = m.HULL * 0.5  # (however many balls hit: now beat it down past 40%)
	m.hit(10, true)
	var held_at: Vector3 = m.global_position
	await wait(30)
	check(m.surrendered() and m.global_position.distance_to(held_at) < 0.01, "at %d%% it strikes its colours and stops" % int(m.hull / m.HULL * 100.0))
	boat.global_position = m.global_position + Vector3(6, 0, 0)
	check(naval.board(player) and int(boat.cargo.get("iron", 0)) == 40 and naval.fight.is_empty(), "board a ship that struck: no fight, the cargo is yours (40 iron in the hold)")
	await wait(10)
	# A boarding fight on deck.
	boat.cargo = {}
	var ship2 := ship.duplicate()
	ship2.id = "naval_ship2"
	ship2.robbed = false
	ship2.erase("hull")  # (a sound ship: the books keep how the first one was left)
	ship2.amount = 300.0
	gen.shipments.append(ship2)
	await wait(40)
	var m2: Node3D = _merchant("naval_ship2")
	boat.global_position = m2.global_position + Vector3(6, 0, 0)
	check(naval.board(player) and not naval.fight.is_empty() and player._boat == null, "board a ship that hasn't struck: you're on its deck, its crew of %d against you" % naval.fight.get("crew", []).size())
	for settle in 180:  # (the leap across takes a moment since boarding became a jump: land on the deck first)
		if player.is_on_floor():
			break
		await wait(1)
	check(player.is_on_floor() and player.global_position.y > 0.3, "you stand on the deck, not in the sea (physics, y=%.2f)" % player.global_position.y)
	var arrive_before: float = ship2.arrive
	player.global_position = boat.global_position + Vector3(0, 0, 25)  # jump ship: you give up
	await wait(20)
	check(naval.fight.is_empty() and ship2.arrive > arrive_before - 0.01 and not ship2.robbed, "go back and you give up: the ship sails on (later than planned)")
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat()
	# A crewmate of yours, aboard: they come up on deck with you.
	var mate: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if mate == null and n.get_meta("row", -1) < 0 and n.faction == "" and not n.id.begins_with("start_") and n.can_talk():
			mate = n
	player.crew = [mate.id]
	mate.join_crew()
	var mate_coins: float = mate.coins
	player.coins = 1000000
	boat.global_position = m2.global_position + Vector3(6, 0, 0)
	naval.board(player)
	var real: Array = naval.fight.crew.filter(func(n: Node) -> bool: return n.get_meta("row", -1) >= 0)
	check(real.size() == naval.fight.crew.size() and real.all(func(n: Node) -> bool: return n.real_name != "Sailor" and n.island == gen.ledger[from_id].name),
		"the crew are real people from the ship's home port (%s)" % ", ".join(real.map(func(n: Node) -> String: return n.real_name)))
	check(not mate.aboard and naval.fight.mates.has(mate), "your crewmate comes up on deck to fight beside you")
	var rows: Array = real.map(func(n: Node) -> int: return n.get_meta("row"))
	for n: Node in naval.fight.crew:
		n.take_hit(9999, player.global_position, 0.0, "player")
	await wait(20)
	gen.population.Finish()
	check(naval.fight.is_empty() and real.all(func(n: Variant) -> bool: return is_instance_valid(n) and n.dead and n.has_meta("on_ship")), "dead, they lie on the deck of the prize: nobody has vanished")
	for n: Variant in real:
		if is_instance_valid(n) and gen._bg.has(int(n.get_meta("row", -1))):
			gen._despawn(int(n.get_meta("row")))
	check(rows.all(func(r: int) -> bool: return gen.population.Person(r).island == ""), "and the world has that many fewer: the dead don't go home")
	check(mate.coins > mate_coins and mate.memory.has_about("got_my_share", "player"), "your crewmate got a share of the prize (%d coins)" % (mate.coins - mate_coins))
	check(player._boat == null and player.global_position.distance_to(boat.global_position) < 30.0, "you still stand on the prize: nobody put you back at your wheel")
	player._toggle_boat(boat)
	check(naval.fight.is_empty() and player._boat == boat and int(boat.cargo.get("iron", 0)) > 0 and ship2.robbed, "the crew dead: back on your boat with the cargo; the ship never arrives")
	# A timid crew doesn't die for cargo: they give up.
	var ship3 := ship.duplicate()
	ship3.id = "naval_ship3"
	ship3.robbed = false
	ship3.erase("hull")
	gen.shipments.append(ship3)
	player.crew = []
	await wait(40)
	var m3: Node3D = _merchant("naval_ship3")
	boat.cargo = {}
	boat.global_position = m3.global_position + Vector3(6, 0, 0)
	naval.board(player)
	for n: Node in naval.fight.crew:
		n.traits.aggression = 0.0
		n.traits.bravery = 0.0
		n._stats.traits.aggression = 0.0
		n._stats.traits.bravery = 0.0
	for k in 36:  # a timid sailor may come and talk instead of fighting: close it, as you'd walk off
		get_first_node_in_group("dialogue_box").close()
		await wait(10)
	check(naval.fight.is_empty() and ship3.robbed, "a timid crew backs off and gives up: the cargo is yours without a blow")
	# Pirate ships.
	var crew_id := ""
	var hideout: Dictionary = {}
	for fid: String in gen.politics.factions:
		var f: Dictionary = gen.politics.factions[fid]
		if f.kind == "pirates" and f.home != "" and f.strength >= 5.0:
			crew_id = fid
			hideout = naval._island(gen, f.home)
	check(crew_id != "", "a pirate crew has a hideout")
	if crew_id == "":
		return
	player.member_of = player.member_of.filter(func(x: String) -> bool: return x != crew_id)
	var hc := Vector2(hideout.pos[0], hideout.pos[1])
	var out: Vector2 = hc + Vector2(1, 0) * (float(hideout.radius) + 300.0)
	gen.terrain.stream_around(out, 999)
	if player._boat == null:  # (still on the last prize)
		player.global_position = boat.global_position + Vector3.UP
		player._toggle_boat(boat)
	boat.global_position = Vector3(out.x, boat.global_position.y, out.y)
	naval.pirates_tick(player)
	var pirate: Node3D = null
	for n: Node in get_nodes_in_group("pirate_ship"):  # (another crew's ship may be out too: theirs is the one by this hideout)
		if n.crew_id == crew_id:
			pirate = n
	check(pirate != null, "near their hideout, the pirates' ship comes out")
	if pirate == null:
		return
	pirate.global_position = boat.global_position + Vector3(30, 0, 0)
	var hull_before: float = boat.hull
	pirate._fire_left = 0.0
	for i in 40:  # (a broadside in a seaway can miss: they load again)
		await wait(20)
		if boat.hull < hull_before:
			break
	check(boat.hull < hull_before, "...and fires on you (your hull %d -> %d)" % [hull_before, boat.hull])
	pirate.hit(75, true)
	check(pirate.disabled(), "beat it down and it's crippled")
	boat.global_position = pirate.global_position + Vector3(6, 0, 0)
	var coins0: int = player.coins
	naval.board(player)
	for n: Node in naval.fight.get("crew", []):
		n.take_hit(9999, player.global_position, 0.0, "player")
	await wait(20)
	check(player.coins > coins0 and naval.fight.is_empty(), "board it, beat its crew: their plunder (%d coins)" % (player.coins - coins0))
	# Off-screen piracy: ships passing a hideout get taken.
	var passing := ship.duplicate()
	passing.id = "passing"
	passing.robbed = false
	passing.amount = 50.0
	passing.fx = hc.x + float(hideout.radius) + 200.0
	passing.fz = hc.y
	passing.tx = passing.fx
	passing.tz = hc.y + 1.0
	gen.shipments.append(passing)
	var rng := RandomNumberGenerator.new()
	for k in 400:
		if passing.robbed:
			break
		rng.seed = k
		naval.rob_passing(gen, world.clock.minutes, rng)
	check(passing.robbed, "pirates take merchant ships passing their hideout, even when you're far away")


func _merchant(id: String) -> Node3D:
	for n: Node in get_nodes_in_group("merchant_ship"):
		if n.ship.id == id:
			return n
	return null


func get_tree_balls() -> int:
	return root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.get_script() == Cannonball).size()
