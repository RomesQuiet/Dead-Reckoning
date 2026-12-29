extends "res://tests/test_base.gd"
## M2.3 Ledger: every island is a region of numbers (population, food, wealth, mood) that lives on by itself:
## famine and growth, trade between islands, food prices, unrest. Living uses its prices and wages;
## people talk about it; the map shows it; saves keep it.

const Ledger := preload("res://src/sim/ledger.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")


func _region(id: String, pop: int, food_days: float, rate: float, wealth: float = 40.0) -> Dictionary:
	return {"id": id, "name": id.capitalize() + " Isle", "population": pop, "food_rate": rate, "food": pop * food_days,
		"wealth": wealth, "mood": 0.6, "control": "independent", "unrest": false, "news": []}


func run() -> void:
	var config := Data.load_json("res://data/worldgen.json")
	var world := WorldGen.generate(42, config, true)
	var a := Ledger.create(world.islands, config, 42)
	check(JSON.stringify(a) == JSON.stringify(Ledger.create(world.islands, config, 42)), "same seed = same region numbers")
	check(a.size() == world.islands.size() and a.start.population < 60, "every island is a region; the start island is a hamlet (%d people)" % a.start.population)
	var biggest: Dictionary = a.values().reduce(func(x: Dictionary, y: Dictionary) -> Dictionary: return x if x.population > y.population else y)
	check(biggest.population > 300, "the biggest island holds hundreds or thousands (%s: %d)" % [biggest.name, biggest.population])

	# Alone, a region that can't feed itself starves; one that makes plenty grows.
	var poor := {"poor": _region("poor", 1000, 2.0, 0.5)}
	for d in 10:
		Ledger.step(poor, 1.0, d * 1440.0)
	check(poor.poor.population < 1000 and poor.poor.mood < 0.5, "a starving island shrinks and despairs (pop %d, mood %.2f)" % [poor.poor.population, poor.poor.mood])
	check(poor.poor.news.any(func(n: Dictionary) -> bool: return n.kind == "famine"), "famine is news")
	check(poor.poor.unrest, "a desperate island turns restless (unrest)")
	var rich := {"rich": _region("rich", 1000, 20.0, 1.3)}
	for d in 30:
		Ledger.step(rich, 1.0, d * 1440.0)
	check(rich.rich.population > 1000 and rich.rich.mood > 0.6, "a well-fed island grows (pop %d, mood %.2f)" % [rich.rich.population, rich.rich.mood])

	# Together: traders ship food from the surplus to the hungry, and get paid.
	var two := {"farm": _region("farm", 500, 30.0, 1.4), "fort": _region("fort", 300, 1.5, 0.6)}
	two.farm.wealth = 1000.0
	two.fort.wealth = 1000.0  # (they pay for what they eat: ADR-021)
	var wealth_before: float = two.farm.wealth
	for d in 10:
		Ledger.step(two, 1.0, d * 1440.0)
	check(Ledger.stock(two.fort) > 1.0 and two.fort.population >= 295, "food ships from the farm island keep the fort fed (%.1f days left)" % Ledger.stock(two.fort))
	check(two.farm.wealth > wealth_before, "the farm island gets richer selling it")
	check(two.fort.news.any(func(n: Dictionary) -> bool: return n.text.contains("Ships from")), "the shipments are news on the fort island")

	# Prices: scarce food is dear, plenty is cheap.
	check(Ledger.price(_region("x", 100, 1.0, 1.0)) > Ledger.price(_region("y", 100, 30.0, 1.0)), "food costs more where it's scarce (%.1f vs %.1f)" % [Ledger.price(_region("x", 100, 1.0, 1.0)), Ledger.price(_region("y", 100, 30.0, 1.0))])

	# In the world (the test world's generated islands).
	var gen: Node = main.get_node("Generated")
	var w: Node = root.get_node("World")
	await wait(20)
	check(gen.ledger.size() == gen.world.islands.size(), "every generated island has its numbers")
	var before := JSON.stringify(gen.ledger)
	for h in 48:
		w.clock.minutes += 60.0
		gen.live()
	check(JSON.stringify(gen.ledger) != before, "two days pass: the numbers move on their own")
	var someone: Node = gen._people[0]
	var region: Dictionary = gen.region_of(someone)
	check(not region.is_empty() and absf(someone.wage_factor - Ledger.wage_factor(region)) < 0.15, "an islander's wages follow their island's wealth (x%.2f)" % someone.wage_factor)

	# People talk about their island when they have no news of their own; traders pass on news from elsewhere.
	region.news.append({"minutes": w.clock.minutes, "kind": "test", "text": "Food has run out on %s." % region.name})
	someone.life_log.clear()
	check(gen.news_for(someone) == "Food has run out on %s." % region.name, "with nothing new in their own life, they talk about their island")
	var trader: Node = null
	for p: Node in gen._people:
		if p.role == "trader" and p.island != someone.island:
			trader = p
	if trader:
		trader.life_log.clear()
		check(not gen.news_for(trader).contains(region.name), "a trader on another island hasn't heard yet: no ship has brought it (\"%s\")" % gen.news_for(trader))
		w.clock.minutes += float(gen._news_delays(trader.island).get(region.id, 0.0)) + 60.0  # once a ship could bring it (word travels at ship speed; news stays fresh two days)
		check(gen.news_for(trader).begins_with("They say:"), "once a ship could have brought it, a trader from another island passes it on: \"%s\"" % gen.news_for(trader))

	# Saved and loaded.
	var saves: Node = root.get_node("SaveGame")
	gen.population.Finish()
	gen.take_dues()  # (saving settles these first)
	var saved := JSON.stringify(gen.ledger)
	saves.save_game()
	for r: Dictionary in gen.ledger.values():
		r.population = 1
	saves.load_game()
	check(JSON.stringify(gen.ledger) == saved, "the region numbers survive save/load")
