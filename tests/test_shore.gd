extends "res://tests/test_base.gd"
## Traders, Marines and pirates about their business ashore (ADR-014): porters carry real cargo for real pay, squads walk a beat and look
## into what was reported, sentries keep their rounds, pirates do what their crew is at in the books and pay out of its purse.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(150)
	var shore: Node = gen.order_view.shore
	var raids: Node = gen.order_view.raids
	shore.set_process(false)
	raids.set_physics_process(false)
	gen.order_view.set_physics_process(false)
	gen.get_node("Land").set_process(false)
	var isl: Dictionary = gen.world.islands[0]
	var id: String = isl.get("id", "gen_0")

	# --- porters
	check(shore._dock(isl).is_finite() and shore._market(isl).is_finite(), "a dock and a market (%.0f m apart)" % shore._dock(isl).distance_to(shore._market(isl)))
	gen.landed = [{"to": id, "good": "timber", "amount": 20.0, "minutes": root.get_node("World").clock.minutes, "loads": 2, "from_name": "Elsewhere"}]
	var job: Dictionary = shore.work(isl, id)
	check(not job.is_empty() and job.home, "a cargo to carry up")
	root.get_node("World").clock.minutes = floorf(root.get_node("World").clock.minutes / 1440.0) * 1440.0 + 620.0
	gen.landed[0].minutes = root.get_node("World").clock.minutes
	await wait(40)
	shore.hire(player)
	check(shore.hauls.size() == 1, "one of the islanders takes it on")
	if shore.hauls.size() == 1:
		var n: Node3D = shore.hauls.keys()[0]
		var h: Dictionary = shore.hauls[n]
		check(n.on_errand and Vector2(n._home.x - h.from.x, n._home.z - h.from.z).length() < 0.1, "and goes to the dock")
		n.global_position = h.from + Vector3(0, 0.5, 0)
		n.action = "idle"
		shore.carry()
		check(h.load != null and n.has_meta("carries") and int(gen.landed[0].loads) == 1, "takes a load up")
		var wealth: float = gen.region_of(n).wealth
		var coins: float = n.coins
		n.global_position = h.to + Vector3(0, 0.5, 0)
		shore.carry()
		check(h.load == null and is_equal_approx(n.coins, coins + shore.FARE) and absf(gen.region_of(n).wealth - (wealth - float(shore.FARE) / gen.region_of(n).population)) < 0.001, "puts it down at the market and is paid by the island")
		shore.quit(n)
		check(not n.has_meta("outing") and shore.hauls.is_empty(), "and goes back to their day")

	# --- the Marines' beat
	var town: Dictionary = isl.towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	var beat: Array = shore.beat(c)
	check(beat.size() >= 4 and beat.all(func(p: Vector2) -> bool: return p.distance_to(c) < 80.0), "a beat of %d places in the town" % beat.size())
	check(shore.beat(c + Vector2(90000, 0)).is_empty(), "none where there is no town")
	var land: Node = gen.get_node("Land")
	var folk: Array = get_nodes_in_group("npc").filter(func(o: Node3D) -> bool: return o.is_physics_processing() and o.role not in ["soldier", "mentor", "trader"])
	land.happened = {}
	land.note("kill", Vector3(c.x + 20, 0, c.y), "Tom Marlow", false, [folk[0]])
	check(shore.report(c).is_empty(), "just now: they haven't heard")
	root.get_node("World").clock.minutes += 10.0
	var told: Array = shore.report(c)
	check(told.size() == 1, "soon they have, and go to see")
	folk[1].global_position = folk[0].global_position + Vector3(2, 0, 0)
	shore.looked(told[0], folk[1])
	check(shore.report(c).is_empty() and folk[1].id in told[0].knows, "looked into once; who saw it tells them")

	# --- pirates: the books say what they are at
	var R: GDScript = load("res://src/view/raids.gd")
	check(R.task_of({"id": 3, "nature": "greedy", "doing": "spending"}, 5) == "revel" and R.task_of({"id": 3, "nature": "cruel", "doing": "lying low"}, 5) == "camp" and R.task_of({"id": 3, "nature": "cruel", "doing": "treasure"}, 5) == "dig", "a crew in funds drinks, one in hiding camps, one after treasure digs")
	var crew := {}
	for e: Dictionary in gen.order.Drawable(0.0, 0.0, 400000.0, root.get_node("World").clock.minutes, 200, -1):
		if e.kind == "pirate" and int(e.coins) > 3000:
			crew = e
			break
	check(not crew.is_empty(), "a crew with money")
	crew.island = 0
	player.global_position = Vector3(c.x, gen.terrain.terrain.height(c.x, c.y) + 0.5, c.y)
	for what: String in ["camp", "revel", "supply", "dig"]:
		var spot: Vector2 = raids.spot_for(crew, what)
		check(gen.terrain.terrain.height(spot.x, spot.y) > 0.9, "%s: dry ground, %.0f m from the square" % [what, spot.distance_to(c)])
	var purse := float(gen.order.CrewInfo(int(crew.id)).coins)
	var dug: Dictionary = raids.spawn("dig_t", crew, "dig", raids.spot_for(crew, "dig"))
	var hid := int(gen.Hoards.find(gen, "dig_t").coins)
	purse -= dug.bodies.reduce(func(a: float, n: Node) -> float: return a + n.coins, 0.0)  # (what the four have on them is lent out of it too)
	check(hid > 0 and absf(purse - hid - float(gen.order.CrewInfo(int(crew.id)).coins)) < 2.0, "what they bury (%d) is out of their own purse" % hid)
	for b: Node3D in dug.bodies:
		b.give_up(null)
	var mine: int = player.coins
	raids.take(dug.chest)
	check(player.coins == mine + hid, "and that is what you dig up")
	var region: Dictionary = gen.ledger[id]
	var rich := float(region.wealth)
	for g: String in ["cloth", "timber", "iron"]:
		region.market[g] = maxf(float(region.market.get(g, 0.0)), 40.0)
	var had := float(gen.order.CrewInfo(int(crew.id)).coins)
	var shop: Dictionary = raids.spawn("shop_t", crew, "supply", raids.spot_for(crew, "supply"))
	raids._buy(shop)
	check(shop.has("bought") and float(region.wealth) > rich and float(gen.order.CrewInfo(int(crew.id)).coins) < had, "they buy %s and pay the island for it" % shop.get("bought", "nothing"))
	var camp: Dictionary = raids.spawn("camp_t", crew, "camp", raids.spot_for(crew, "camp"))
	await wait(30)
	for b: Node3D in camp.bodies:
		b.action = "idle"
	raids._busy_ashore(camp)
	check(camp.bodies.any(func(b: Node3D) -> bool: return b.pastime.kind == "fire") and is_instance_valid(camp.fire), "a fire, and they sit round it")
	check(raids.camps(isl.name).size() == 1 or land.of.get(0, []).is_empty() or land.Land.by(land.of[0], camp.spot, 40.0).is_empty(), "somebody could notice the lights")
	# soldiers don't storm a town because somebody buys rope across the square
	var marine: Node3D = load("res://src/view/npcs/character.tscn").instantiate()
	marine.name = "Marine_t"
	marine.stats = gen.order_view.soldier("t", 0, shop.spot + Vector2(20, 0), shop.bodies[0].global_position.y, false)
	marine.position = shop.bodies[0].global_position + Vector3(20, 0.3, 0)
	gen.add_child(marine)
	marine.faction = "navy"
	raids.parties = {"shop_t": shop}
	raids.fight(player)
	check(marine.foe == null, "from across the square he sees nothing amiss")
	marine.global_position = shop.bodies[0].global_position + Vector3(6, 0.2, 0)
	raids.fight(player)
	check(marine.foe != null, "face to face he knows them")

	# --- a merchant runs
	var T: GDScript = load("res://src/view/traffic_merchant.gd")
	var ship: Node3D = T.new()
	ship.set_physics_process(false)
	ship.ship = {"id": "x", "from": id, "to": id, "good": "cloth", "amount": 5.0, "depart": 0.0, "arrive": 1.0, "fx": 9000.0, "fz": 9000.0, "tx": 9100.0, "tz": 9000.0, "robbed": false}
	gen.add_child(ship)
	ship.set_physics_process(false)
	var bad := StaticBody3D.new()
	bad.set_script(load("res://tests/fixtures/ship_dummy.gd"))
	if "entry" in bad:
		bad.entry = {"kind": "pirate", "robs": true}
		bad.add_to_group("order_ship")
		gen.add_child(bad)
		bad.global_position = ship.global_position + Vector3(120, 0, 0)
		ship._look_out()
		check(ship._pirate == bad and ship._alarm > 0.0, "a pirate in sight: she runs")
	else:
		check(false, "the stand-in ship has no entry")
		bad.free()
