extends "res://tests/test_base.gd"
## Phase 1.6 "Something to do" in the REAL generated game: D1 jobs, D2 shop + bag, D3 favours from the sim,
## D4 crew, D5 bounty + posters, D6 homes (src/view/errands.gd, src/sim/trade.gd, src/sim/asks.gd).

const Trade := preload("res://src/sim/trade.gd")
const Asks := preload("res://src/sim/asks.gd")
const Living := preload("res://src/sim/living.gd")
const Data := preload("res://src/sim/data.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var world: Node = root.get_node("World")
	await wait(60)

	# --- pure rules
	var items: Dictionary = Data.load_json("res://data/items.json")
	var fed := {"population": 100, "food": 2000.0, "wealth": 40.0}
	var hungry := {"population": 100, "food": 50.0, "wealth": 40.0}
	check(Trade.price(items, "meal", hungry) > Trade.price(items, "meal", fed), "food costs more on a hungry island (%d vs %d coins)" % [Trade.price(items, "meal", hungry), Trade.price(items, "meal", fed)])
	check(Trade.price(items, "club", hungry) == Trade.price(items, "club", fed), "...but a club costs the same")
	var a := Living.Person.new()
	a.id = "a"
	a.traits = {"bravery": 0.3}
	a.memory = RefCounted.new()
	var b := Living.Person.new()
	b.id = "b"
	b.real_name = "Bo"
	b.role = "thug"
	b.traits = {"aggression": 0.9}
	check(Asks.problem(a, [a, b], fed, 1).get("kind") == "bully", "a timid person with a thug next door asks you to deal with them")
	b.debts = {"a": 12.0}
	check(Asks.problem(a, [a, b], fed, 1).get("kind") == "debt", "...but money they're owed comes first")
	check(Asks.problem(a, [a], hungry, 1).get("kind") == "food", "on a hungry island they ask for food")
	# Q1: grudges, terms, failing
	var g := Living.Person.new()
	g.id = "g"
	g.traits = {"aggression": 0.8, "kindness": 0.2}
	g.memory = load("res://src/sim/memory.gd").new()
	g.memory.remember("hit_me", "b", -30.0)
	var gq: Dictionary = Asks.problem(g, [g, b], fed, 1)
	check(gq.get("kind") == "grudge" and gq.wish == "kill" and gq.target == "b", "a cruel person who hates Bo wants Bo dead (%s)" % gq)
	check(not "no_kill" in Asks.allowed(gq) and "unseen" in Asks.allowed(gq), "...a killing can't forbid killing, but can ask for no witnesses")
	var terms := Asks.clean_terms(gq, {"hours": 999, "no_kill": true, "unseen": true})
	check(terms.hours == 72 and not terms.no_kill and terms.unseen, "AI terms are snapped and filtered (%s)" % terms)
	gq.merge(terms)
	gq.state = "open"
	gq.deadline = 100.0
	check(Asks.broken(gq, 50.0, false, false) == "" and Asks.broken(gq, 101.0, false, false) == "too_late", "an ask fails only once its time is up")
	check(Asks.broken(gq, 50.0, false, true) == "seen", "...or when you're seen and they said unseen")
	var plain: int = Asks.reward({"kind": "grudge", "wish": "kill"}, 2000.0).coins
	check(Asks.reward(gq, 2000.0).coins > plain, "harder terms pay more (%d > %d)" % [Asks.reward(gq, 2000.0).coins, plain])
	var bq := {"kind": "bully", "no_kill": true, "state": "open", "deadline": 100.0}
	check(Asks.broken(bq, 50.0, true, false) == "killed", "killing someone you were told to spare fails it")

	# --- people on the first island (the start island only has the mentor and the brute)
	var isl: Dictionary = gen.world.islands[1]
	var town: Dictionary = isl.towns[0]
	var at := Vector2(town.pos[0], town.pos[1])
	gen.terrain.stream_around(at, 999)
	player.global_position = Vector3(at.x, float(town.height) + 1.0, at.y)
	await wait(120)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == isl.name and n.get_meta("row", -1) < 0)  # the named: the many's bodies come and go
	for n: Node in folk:
		n.set_physics_process(false)  # stand still: the test moves them
	var worker: Node = null
	for n: Node in folk:
		if errands.jobs.roles.has(n.role) and n.role != "soldier":
			worker = n
	check(worker != null, "the first island has someone with work to give (%d people)" % folk.size())

	# D1: a job
	worker.global_position = player.global_position + Vector3(2, 0, 0)
	var coins_before: int = player.coins
	errands._offer_job(worker)
	check(not player.job.is_empty() and player.job.things.size() == int(player.job.count), "%s gives you a job: %s" % [worker.role, player.job.get("task", "")])
	var ground_ok := true
	for t: Node3D in player.job.things:
		ground_ok = ground_ok and absf(t.global_position.y - gen.terrain.terrain.height(t.global_position.x, t.global_position.z)) < 0.6
	check(ground_ok, "the things to carry lie on the ground (physics)")
	var pay: int = player.job.pay
	for k in int(player.job.count):
		var thing: Node3D = player.job.things[0]
		player.global_position = thing.global_position + Vector3(0.5, 0.5, 0)
		check(errands.interact(player) and player.job.carrying, "E picks up the %s" % player.job.thing) if k == 0 else errands.interact(player)
		player.global_position = worker.global_position + Vector3(1.5, 0.5, 0)
		await wait(10)
	check(player.job.is_empty() and player.coins == coins_before + pay, "every one delivered: paid %d coins" % pay)
	check(worker.memory.has_about("worked_for_me", "player"), "the boss remembers you worked for them")

	# D2: shop + bag
	var trader: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if n.role == "trader" and n.island != "":
			trader = n
	check(trader != null, "somebody trades")
	player.coins = 25000
	errands.open_shop(trader)
	errands._buy(trader, "meal")
	errands._buy(trader, "club")
	check(player.bag.get("meal") == 1 and player.bag.get("club") == 1 and player.coins < 25000, "you buy a meal and a club (%d coins left)" % player.coins)
	check(errands.weapon_bonus() == 5, "the club makes your punches hit harder")
	player.health.current = 50
	errands._use("meal")
	check(player.health.current == 80 and not player.bag.has("meal"), "eating the meal heals you")
	get_first_node_in_group("dialogue_box").close()

	# D3: a favour from the sim (a debt), done by talking
	var giver: Node = folk[0]
	var debtor: Node = folk[1]
	debtor.traits.honesty = 0.9  # an honest one: liars are tested below
	debtor.debts[giver.id] = 600.0
	debtor.coins = 1500.0
	var problem: Dictionary = Asks.problem(giver, errands._folk(giver), gen.region_of(giver), world.clock.day())
	check(problem.get("kind") == "debt" and problem.target == debtor.id, "%s asks you to collect a debt" % giver.real_name)
	problem.giver_name = giver.real_name
	problem.target_name = debtor.real_name
	errands._accept(giver, problem)
	errands._collect(debtor, player.asks[giver.id])
	check(player.asks[giver.id].state == "collected" and not debtor.debts.has(giver.id), "the debtor pays up")
	var c0: int = player.coins
	var cut: int = Asks.reward(player.asks[giver.id], giver.coins).coins
	check(player.asks[giver.id].has("deadline") and cut >= 150, "the favour has a deadline and pays at least a quarter (%d)" % cut)
	errands._finish(giver)
	check(player.coins == c0 + cut and giver.memory.has_about("helped_me", "player") and not player.asks.has(giver.id), "the giver gets their money and you a cut")
	errands._accept(giver, {"kind": "food", "giver": giver.id, "giver_name": giver.real_name})
	player.asks[giver.id].deadline = world.clock.minutes - 1.0
	errands._asks_tick()
	check(not player.asks.has(giver.id) and giver.memory.has_about("let_me_down", "player"), "a favour out of time fails, and the giver remembers")
	check(giver.life_log[-1].text.contains("newcomer"), "...and they tell people about it (\"%s\")" % giver.life_log[-1].text)

	# D4: crew
	var mate: Node = folk[2]
	mate.faction = ""
	mate.memory.remember("helped_me", "player", 40.0)
	errands._invite(mate)
	check(mate.id in player.crew and mate.following, "a friend joins your crew and follows you")
	check(mate.life_log[-1].text.contains("helped me"), "...and remembers why (\"%s\")" % mate.life_log[-1].text)
	gen.terrain.stream_around(Vector2(boat.global_position.x, boat.global_position.z), 999)  # the start dock's ground (people hide where none is loaded)
	await wait(30)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	mate.global_position = boat.global_position + Vector3(6, 1, 0)
	player._toggle_boat()
	check(player._boat != null and mate.aboard, "they step aboard with you")
	player._toggle_boat()
	await _unpaused(70)  # past the world's 0.5 s who's-active check
	check(not mate.aboard and mate.visible and mate.global_position.distance_to(player.global_position) < 5.0, "and ashore with you (%.1f m away, aboard %s, visible %s, ground %s, phys %s)" % [mate.global_position.distance_to(player.global_position), mate.aboard, mate.visible, gen.terrain.ground_ready(mate.global_position.x, mate.global_position.z), mate.is_physics_processing()])
	mate.memory.remember("hit_me", "player", -100.0)
	await _unpaused(80)
	check(not mate.id in player.crew, "treat them badly and they leave your crew")

	# D5: bounty + posters
	player.change_reputation("navy", -15.0)
	var price: float = 15.0 * player.BOUNTY_PER_REPUTATION
	check(player.bounty.get("navy", 0.0) == price, "a crime the navy saw puts %d coins on your head" % price)
	var board: Node = null
	for p: Node in get_nodes_in_group("poster"):
		if errands.law_of(p.get_meta("island")) == "navy":
			board = p
	await _unpaused(70)
	errands._paint_poster(board)
	check(board != null and not board.get_node("Poster").text.contains(errands.WANTED_FACE), "...but the government island hasn't heard yet: no poster there (word travels)")
	world.clock.minutes += 60.0 * 1440.0  # two months: ships have carried the news across the whole sea (200 km at 4 km/day)
	gen.refresh_known()
	errands._paint_poster(board)  # (only boards you're near repaint by themselves)
	check(board.get_node("Poster").text.contains(errands.WANTED_FACE), "days later, word has reached it: the poster is up (%s knows %s)" % [board.get_meta("island"), gen.known_at(board.get_meta("island")).bounty])
	var sailor := Node.new()
	sailor.set_script(null)
	var navy_man: Node = null
	for n: Node in get_nodes_in_group("npc"):  # a sailor whose island has heard of your bounty (word travels at ship speed)
		if n.faction == "navy" and gen.known_at(gen.island_of(n)).bounty.get("navy", 0.0) >= 1.0:
			navy_man = n
	check(navy_man != null, "a navy sailor somewhere has heard of your bounty")
	if navy_man:
		player.coins = 200000
		var fee: int = errands._bounty_price(navy_man)
		errands._pay_bounty(navy_man)
		check(not player.bounty.has("navy") and player.coins == 200000 - fee, "paying a navy sailor clears your bounty (%d coins)" % fee)
	sailor.free()

	# D6: a home
	var sign: Node3D = null
	for n: Node in get_nodes_in_group("interactable"):
		if n.get_meta("kind") == "sign":
			sign = n
	check(sign != null, "an empty house is for sale")
	player.coins = 50000
	errands._buy_house(sign, 7500)
	check(player.home == sign.get_meta("house") and player.coins == 42500, "you buy it")
	var house: Node3D = sign.get_parent()
	var bed: Node3D = house.get_node("Bed")
	check(absf(bed.global_position.y - house.global_position.y - 0.1) < 0.01, "the bed stands on the house floor (physics)")
	player.global_position = bed.global_position + house.global_basis.x * 1.2 + Vector3.UP * 0.3
	world.clock.minutes = 1440.0 + 22.0 * 60.0  # day 2, 22:00
	player.health.current = 10
	check(errands.prompt(player) == tr("Sleep until morning"), "the prompt names what E does at your bed")
	check(errands.interact(player) and world.clock.hour() == 7.0 and world.clock.day() == 3 and player.health.current == player.health.maximum, "your bed sleeps you to morning and heals you")
	player.bag = {"fish": 2}
	errands._move(player.bag, player.stash, "fish")
	check(player.stash.get("fish") == 1 and player.bag.get("fish") == 1, "your chest keeps your things")
	var other_bed: Node3D = null
	for n: Node in get_nodes_in_group("interactable"):
		if n.get_meta("kind") == "bed" and n.get_meta("house") != player.home:
			other_bed = n
	player.global_position = other_bed.global_position + Vector3.UP * 0.3
	var h: float = world.clock.hour()
	check(errands.prompt(player) == tr("Not your bed"), "the prompt warns it isn't your bed")
	errands.interact(player)
	check(world.clock.hour() == h, "someone else's bed isn't yours to sleep in")
	player.global_position = Vector3(0, 400, 0)
	check(errands.prompt(player) == "", "nothing in reach = no prompt")
	get_first_node_in_group("dialogue_box").close()

	# Saved and loaded.
	var saved: Dictionary = player.save_state()
	player.bag = {}
	player.home = ""
	player.load_state(saved)
	check(player.bag.get("fish") == 1 and player.stash.get("fish") == 1 and player.home == sign.get_meta("house"), "bag, chest and home survive a save + load")
	await run_limits(gen, errands, world, worker, sign)
	run_traits(errands, folk)


## Waits with no conversation open (a friendly NPC may walk up and start one, which pauses the world).
func _unpaused(frames: int) -> void:
	for k in frames / 10:
		get_first_node_in_group("dialogue_box").close()
		await wait(10)


## The five known limits, resolved (2026-11-30).
func run_limits(gen: Node, errands: Node, world: Node, worker: Node, sign: Node3D) -> void:
	# 1. A job survives save + load.
	worker.set_meta("job_minutes", -99999.0)
	player.job = {}
	errands._offer_job(worker)
	var left_things: int = player.job.things.size()
	var saved: Dictionary = player.save_state()
	errands.drop_job("")
	check(player.job.is_empty(), "(job dropped)")
	player.load_state(saved)
	check(not player.job.is_empty() and player.job.boss == worker and player.job.things.size() == left_things, "a job in progress survives a save + load (%d things back on the ground)" % left_things)
	errands.drop_job("")

	# 2. Renting.
	player.home = ""
	player.rent_until = -1.0
	player.coins = 10000
	var rent: int = errands.Trade.rent_price(errands.jobs, errands._region_named(sign.get_meta("island", "")))
	errands._rent_house(sign, rent)
	check(player.home == sign.get_meta("house") and player.rent_until > world.clock.minutes and player.coins == 10000 - rent, "rent the house for a week (%d coins)" % rent)
	world.clock.minutes = player.rent_until + 10.0
	errands._rent_tick()
	check(player.home == "" and player.rent_until < 0.0, "when the week runs out, it isn't yours any more")

	# 3. The navy hunts you at sea.
	gen.terrain.stream_around(Vector2(boat.global_position.x, boat.global_position.z), 999)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	player.bounty["navy"] = 900000.0
	player.word.settled.bounty["navy"] = 900000.0  # known everywhere (as if long ago)
	gen.refresh_known()
	var hull_before: float = boat.hull
	var isl: Dictionary = gen.world.islands.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary:  # stern to the open sea: the navy comes from behind
		return a if Vector2(a.pos[0], a.pos[1]).distance_to(Vector2(boat.global_position.x, boat.global_position.z)) - float(a.radius) < Vector2(b.pos[0], b.pos[1]).distance_to(Vector2(boat.global_position.x, boat.global_position.z)) - float(b.radius) else b)
	var out := (Vector2(boat.global_position.x, boat.global_position.z) - Vector2(isl.pos[0], isl.pos[1])).normalized()
	boat.rotation.y = atan2(out.x, out.y)
	errands._patrol_tick()
	var ship: Node3D = get_first_node_in_group("navy_patrol")
	check(ship != null, "a wanted captain at sea gets a navy ship on their tail")
	if ship:
		var d0: float = ship.global_position.distance_to(boat.global_position)
		await _unpaused(60)
		check(ship.global_position.distance_to(boat.global_position) < d0, "it sails toward you (%.0f -> %.0f m)" % [d0, ship.global_position.distance_to(boat.global_position)])
		check(absf(ship.global_position.y - ship.WATER_Y) < 0.01, "it stays on the water (physics)")
		ship.global_position = boat.global_position + Vector3(20, 0, 0)
		ship._fire_left = 0.0
		await _unpaused(120)  # real cannonballs now: they take a moment to fly (ADR-002)
		check(boat.hull < hull_before, "within range it fires at your hull (%.0f -> %.0f)" % [hull_before, boat.hull])
		player._toggle_boat()
		await _unpaused(10)
		check(not is_instance_valid(ship) or ship.is_queued_for_deletion(), "go ashore and it gives up")
	player.bounty.erase("navy")
	player.word.settled.bounty.erase("navy")
	gen.refresh_known()
	if player._boat:
		player._toggle_boat()

	# 4. Indoors: the roof hides and the camera looks down from closer.
	var house: Node3D = sign.get_parent()
	player.global_position = house.global_position + Vector3.UP * 0.3
	await _unpaused(20)
	check(player.indoors == house and not house.get_node("Top").visible and player._pivot.rotation.x <= player.INDOOR_PITCH + 0.01, "inside a house its roof hides and the camera looks down into the room")
	player.global_position = house.global_position + house.global_basis.z * 12.0 + Vector3.UP * 0.5
	await _unpaused(20)
	check(player.indoors == null and house.get_node("Top").visible, "outside again, the roof is back")


## More personality (2026-11-30): greed, honesty, loyalty, pride, each with something you can see.
func run_traits(errands: Node, folk: Array) -> void:
	var Traits := preload("res://src/sim/traits.gd")
	var everyone: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.id.begins_with("gen_"))
	check(everyone.all(func(n: Node) -> bool: return Traits.ALL.all(func(t: String) -> bool: return n.traits.has(t))), "every generated person has all %d traits" % Traits.ALL.size())
	var items: Dictionary = errands.items
	check(Trade.price(items, "club", {}, {"greed": 1.0}) > Trade.price(items, "club", {}, {"greed": 0.0}), "a greedy trader charges more than a generous one")
	check(Trade.job(errands.jobs, "fisher", {}, {"greed": 1.0}).pay < Trade.job(errands.jobs, "fisher", {}, {"greed": 0.0}).pay, "a greedy boss pays less")
	# A liar won't pay a debt when asked, even with money.
	var liar: Node = folk[3]
	var creditor: Node = folk[4]
	liar.traits.honesty = 0.1
	liar.coins = 2500.0
	var ask := {"kind": "debt", "giver": creditor.id, "giver_name": creditor.real_name, "target": liar.id, "target_name": liar.real_name, "amount": 500, "state": "open"}
	errands._collect(liar, ask)
	check(ask.state == "open" and liar.coins == 2500.0 and "a liar" in liar.known, "a liar won't pay up, money or not, and now you know what they are")
	get_first_node_in_group("dialogue_box").close()
	# Pride: the same insult hurts a proud person more.
	var Memory := preload("res://src/sim/memory.gd")
	var proud := Memory.new()
	proud.insult_scale = Traits.insult_scale({"pride": 1.0})
	var humble := Memory.new()
	humble.insult_scale = Traits.insult_scale({"pride": 0.0})
	proud.remember("insulted", "player", -10.0)
	humble.remember("insulted", "player", -10.0)
	check(proud.opinion_of("player") < humble.opinion_of("player"), "an insult hurts the proud more (%d vs %d)" % [proud.opinion_of("player"), humble.opinion_of("player")])
	# Loyalty: a loyal crewmate puts up with more.
	check(Traits.crew_limit({"loyalty": 1.0}) < Traits.crew_limit({"loyalty": 0.0}), "loyal crewmates forgive more before walking off")
	check(Traits.describe({"kindness": 0.5, "aggression": 0.2, "bravery": 0.5, "curiosity": 0.1, "greed": 0.9, "honesty": 0.1, "loyalty": 0.9, "pride": 0.9}).contains("greedy, a liar, loyal, proud"), "the AI is told who they are")
