extends "res://tests/test_base.gd"
## Phase 1.7 C4 in the real game: island markets for timber, iron and cloth; prices and jobs react to a famine
## and to you buying out a market; merchant ships carry the spare (csharp/Sim/Market.cs, Population jobs).

const Market := preload("res://src/sim/market.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Trade := preload("res://src/sim/trade.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	await wait(30)
	_days(gen, world, 0.2)
	# The smallest island that has a smithy's iron at all (islands come in every size: on a city island 8 cutlasses
	# are a drop in its stock).
	var region: Dictionary = gen.ledger.values().filter(func(r: Dictionary) -> bool: return float(r.get("market", {}).get("iron", 0.0)) > 0.0 and r.get("id", "") != "start") \
		.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if float(a.population) <= float(b.population) else b)
	check(region.has("market") and region.market.has("iron") and region.market.has("timber"), "every island has a market (%s)" % str(region.get("market", {}).keys()))
	# Buy out the smithy: each cutlass takes iron off the island's stock, so the next one costs more.
	var items: Dictionary = errands.items
	var first: int = Trade.price(items, "cutlass", region)
	var bag := {}
	var coins := 10000000
	for k in 8:
		coins = Trade.buy(items, "cutlass", region, coins, bag)
	var after: int = Trade.price(items, "cutlass", region)
	check(after > first * 1.3, "buy 8 cutlasses and the next one costs more: iron is scarce now (%d -> %d coins)" % [first, after])
	# A famine: food runs out, its price soars, and people leave other trades to fish and farm (on the busiest island:
	# small ones get only a handful of population rows under POPULATION_MAX, so one person changing job swings the share).
	region = gen.ledger.values().filter(func(r: Dictionary) -> bool: return r.get("id", "") != "start") \
		.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if float(a.population) >= float(b.population) else b)
	var name: String = region.name
	var food_jobs := func() -> float:
		var mix: Dictionary = gen.population.Shares().get(name, {})
		return float(mix.get("fisher", 0.0)) + float(mix.get("farmer", 0.0))
	var before: float = food_jobs.call()
	for d in 6:
		region.food = 0.0
		_days(gen, world, 0.5)
	region.food = 0.0
	check(Ledger.price(region) > Ledger.BASE_PRICE * 3.0, "a famine: a meal costs %d (normally %d)" % [Ledger.price(region), Ledger.BASE_PRICE])
	check(food_jobs.call() > before + 0.03, "...and people take up fishing and farming (%.0f%% -> %.0f%% of the island)" % [before * 100.0, food_jobs.call() * 100.0])
	check(gen.shipments.size() > 0 or get_nodes_in_group("merchant_ship").size() > 0 or gen.ledger.values().any(func(r: Dictionary) -> bool: return r.news.any(func(n: Dictionary) -> bool: return n.kind.begins_with("cargo_"))), "merchant ships carry goods between islands (and it's news)")


## Lets `days` of game time pass in 10-minute ticks (the market + the population's background ticks).
func _days(gen: Node, world: Node, days: float) -> void:
	for k in int(days * 144.0):
		world.clock.minutes += 10.0
		gen.live()
		gen.population.Finish()
	await wait(1)
