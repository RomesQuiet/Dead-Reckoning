extends "res://tests/test_base.gd"
## M2.3 follow-ups: jobs make goods (fishers/farmers sell to the trader, whose stock feeds meals and the
## island's stores), families (shared name + home, they look out for each other), migration (numbers AND
## people move from suffering islands to better ones).

const Living := preload("res://src/sim/living.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Memory := preload("res://src/sim/memory.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")


func _person(id: String, role: String, coins: float, produces: String = "") -> Living.Person:
	var p := Living.Person.new()
	p.id = id
	p.real_name = id.capitalize()
	p.island = "Testa Isle"
	p.role = role
	p.coins = coins * 50.0  # (the x50 money scale: test amounts are written in the old units)
	p.produces = produces
	p.traits = {"kindness": 0.5, "aggression": 0.1}
	p.memory = Memory.new()
	return p


func _region(id: String, pop: int, food_days: float, mood: float) -> Dictionary:
	return {"id": id, "name": id.capitalize() + " Isle", "population": pop, "food_rate": 1.0, "food": pop * food_days,
		"wealth": 2000.0, "mood": mood, "control": "independent", "unrest": false, "news": []}


func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# --- Jobs make goods.
	var fin := _person("fin", "fisher", 0, "fish")
	var vera := _person("vera", "trader", 100)
	fin.doing = "work"
	var region := _region("testa", 500, 10.0, 0.6)
	region.name = "Testa Isle"
	Living.step([fin, vera], 600.0, 4.0, rng, {"Testa Isle": region})
	check(fin.goods.get("fish", 0.0) == 0.0 and fin.coins > 0.0 and vera.goods.get("food", 0.0) == 8.0, "a fisher works 4 h, catches 8 fish and sells them to the trader (%d coins)" % fin.coins)
	check(fin.life_log[-1].text == "sold 8 fish to Vera", "...and writes it down: \"%s\"" % fin.life_log[-1].text)
	var alone := _person("alone", "farmer", 0, "crops")
	alone.doing = "work"
	var food_before: float = region.food
	Living.step([alone], 600.0, 4.0, rng, {"Testa Isle": region})
	check(region.food > food_before and alone.life_log[-1].text.contains("at the market"), "with no trader, crops go to the island's market (the Ledger's food)")
	vera.goods["food"] = 30.0
	food_before = region.food
	var vera_coins: float = vera.coins
	Living.step([vera], 600.0, 0.1, rng, {"Testa Isle": region})
	check(vera.goods.food == 20.0 and region.food > food_before and vera.coins > vera_coins, "a trader's spare stock goes to the island's stores, for coins")
	var ana := _person("ana", "fisher", 10, "fish")
	ana.doing = "eat"
	Living.step([ana, vera], 720.0, 0.1, rng, {"Testa Isle": region})
	check(vera.goods.food == 19.0, "a meal comes out of the trader's stock")

	# --- Families.
	var config := Data.load_json("res://data/worldgen.json")
	var w := WorldGen.generate(5, config)
	var pairs: Array = w.people.filter(func(p: Dictionary) -> bool: return not p.get("family", []).is_empty())
	check(pairs.size() >= 2, "the world has families (%d people with family)" % pairs.size())
	var a: Dictionary = pairs[0]
	var b: Dictionary = w.people.filter(func(p: Dictionary) -> bool: return p.id == a.family[0])[0]
	check(a.name.get_slice(" ", 1) == b.name.get_slice(" ", 1) and Vector2(a.home[0], a.home[1]).distance_to(Vector2(b.home[0], b.home[1])) < 4.0, "family shares a last name and a home (%s, %s)" % [a.name, b.name])

	var gen: Node = main.get_node("Generated")
	await wait(20)
	var family_people: Array = gen._people.filter(func(n: Node) -> bool: return not n.family.is_empty())
	check(not family_people.is_empty(), "the test world has families too")
	var x: Node = family_people[0]
	var y: Node = gen._people.filter(func(n: Node) -> bool: return n.id == x.family[0])[0]
	check(x.memory.opinion_of(y.id) >= 40.0, "family members love each other (opinion %+d), so they lend each other money" % int(x.memory.opinion_of(y.id)))
	y.global_position = x.global_position + Vector3(500, 0, 0)  # far apart: y can't see it
	x.give_up(player)
	await wait(5)
	check(x.memory.has_about("beat_me_up", "player"), "the one who gave in to you knows it was you")
	check(not y.memory.has_about("hurt_my_family", "player"), "their family doesn't know yet: nobody has told them")
	revive(x, x._home)
	for n: Node in [x, y]:
		n.doing = "eat"
		n.ate_day = -1
	Living.step([x, y], root.get_node("World").clock.minutes, 0.1, rng)
	var told: Array = y.life_log.filter(func(e: Dictionary) -> bool: return e.text.contains("beat them up"))
	check(y.memory.has_about("hurt_my_family", "player") and not told.is_empty(), "after dinner together they know, and hold it against you: \"%s\"" % (told[0].text if not told.is_empty() else "-"))

	# --- Migration: numbers.
	var regions := {"hungry": _region("hungry", 1000, 0.5, 0.2), "fine": _region("fine", 1000, 8.0, 0.8)}  # fine has nothing spare to ship
	regions.hungry.food_rate = 0.5
	var moved := 0
	for d in 5:
		for m: Dictionary in Ledger.step(regions, 1.0, d * 1440.0):
			moved += m.people
	check(moved > 50 and regions.fine.population > 1000, "people leave a starving island for a happy one (%d moved)" % moved)
	check(regions.hungry.news.any(func(n: Dictionary) -> bool: return n.kind == "leaving") and regions.fine.news.any(func(n: Dictionary) -> bool: return n.kind == "arriving"), "both islands hear about it")

	# --- Migration: people the sim follows really move (far from you, with their family).
	var world: Node = root.get_node("World")
	# The famine strikes the most populous island with people the sim follows (islands come in every size now: on an
	# islet of a dozen people, 3% leaving rounds down to nobody); life looks best on the next biggest.
	var by_size: Array = gen.ledger.values().filter(func(r: Dictionary) -> bool:
		return gen._people.any(func(n: Node) -> bool: return n.island == r.name and not n.knocked_out))
	by_size.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.population) > float(b.population))
	var bad: Dictionary = by_size[0]
	var good: Dictionary = gen.ledger.values().filter(func(r: Dictionary) -> bool: return r.name != bad.name).reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if float(a.population) >= float(b.population) else b)
	var from_folk: Array = gen._people.filter(func(n: Node) -> bool: return n.island == bad.name and not n.knocked_out)
	var leaver_found := false
	for day in 40:  # a famine sends a few people a day; each has a chance to be someone the sim follows
		bad.food = 0.0
		bad.food_rate = 0.1
		bad.mood = 0.1
		good.mood = 0.9
		good.food = good.population * 8.0  # enough for itself, nothing spare to ship (or trade would fix the famine)
		world.clock.minutes += 1440.0
		gen.live()
		if from_folk.any(func(n: Node) -> bool: return n.has_meta("voyage")):
			leaver_found = true
			break
	var leaver: Node = from_folk.filter(func(n: Node) -> bool: return n.has_meta("voyage"))[0] if leaver_found else null
	if leaver:  # (ADR-023, law 3: they go by ship, and are on no island until she is in)
		var trip: Dictionary = leaver.get_meta("voyage")
		var arrive: float = trip.arrive
		good = gen.ledger.values().filter(func(r: Dictionary) -> bool: return r.name == trip.to)[0]  # wherever life looked best
		check(trip.from == bad.name and leaver.island == "" and not leaver.visible and arrive > world.clock.minutes, "they are at sea, on no island (%.1f days to go)" % ((arrive - world.clock.minutes) / 1440.0))
		world.clock.minutes = arrive - 30.0
		gen.Voyages.tick(gen, world.clock.minutes)
		check(leaver.island == "", "still at sea half an hour before")
		world.clock.minutes = arrive + 1.0
		gen.Voyages.tick(gen, world.clock.minutes)
		check(leaver.island == good.name and not leaver.has_meta("voyage"), "then she is in, and they are ashore on %s" % good.name)
	check(leaver != null, "someone from the suffering island packed up and moved (%d lived there)" % from_folk.size())
	if leaver:
		var town: Dictionary = gen.world.islands.filter(func(i: Dictionary) -> bool: return i.name == good.name)[0].towns[0]
		var new_home: Vector2 = Vector2(leaver._routine[0].place[0], leaver._routine[0].place[1])
		check(new_home.distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) + 10.0, "their new routine is in the new island's town (%.0f m from its middle, town radius %.0f)" % [new_home.distance_to(Vector2(town.pos[0], town.pos[1])), float(town.radius)])
		check(leaver.life_log.any(func(e: Dictionary) -> bool: return e.text.begins_with("left %s for %s" % [bad.name, good.name])), "their diary says why they left")
		var saves: Node = root.get_node("SaveGame")
		saves.save_game()
		saves.load_game()
		await wait(2)
		var again: Node = gen.get_node(str(leaver.name))
		check(again.island == good.name and Vector2(again._routine[0].place[0], again._routine[0].place[1]).distance_to(new_home) < 0.01, "after save/load they still live on the new island")
