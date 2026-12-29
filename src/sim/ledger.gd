extends RefCounted
## The Ledger (M2.3): every island is a REGION of numbers, living on whether anyone is there or not.
## Since Phase 1.7 C1 the rules are C#: csharp/Sim/Ledger.cs (pure, tested by csharp/SimTests), reached through
## src/bridge/LedgerBridge.cs. This file only forwards, so every caller stays the same. Regions stay dictionaries
## here (saved in save files; factions.gd changes them too): {id, name, population, food_rate, food, wealth,
## mood, control, unrest, news, leaving?}.
## Needs the Godot .NET editor (/Applications/Godot_mono.app) and the C# built (tests/run_all.sh does it).

const FOOD_PER_PERSON := 1.0  ## food units a person eats per day (same as Sim.Ledger.FoodPerPerson)
const BASE_PRICE := 150.0  ## coins per meal when food is normal (same as Sim.Ledger.BasePrice)

static var _cs: RefCounted


static func _bridge() -> RefCounted:
	if _cs == null:
		_cs = load("res://src/bridge/LedgerBridge.cs").new()
	return _cs


## The starting numbers of every island, from the generated world (data/worldgen.json "regions").
static func create(islands: Array, config: Dictionary, seed: int) -> Dictionary:
	return _bridge().Create(islands, config, seed)


## `days` of time for all regions. Returns the migrations: [{"from": id, "to": id, "people": n}].
static func step(regions: Dictionary, days: float, minutes: float) -> Array:
	var out: Array = bytes_to_var(_bridge().Step(var_to_bytes(regions.values()), days, minutes))
	var all := regions.values()
	for i in all.size():
		all[i].merge(out[0][i], true)
	return out[1]


## Days of food left.
static func stock(r: Dictionary) -> float:
	return _bridge().Stock(var_to_bytes(r))


## Coins a meal costs here: scarce food is dear (x4 at most), plenty is cheap (x0.7).
static func price(r: Dictionary) -> float:
	return _bridge().Price(var_to_bytes(r))


## How much a wage is worth here.
static func wage_factor(r: Dictionary) -> float:
	return _bridge().WageFactor(var_to_bytes({"wealth": r.get("wealth", 0.0)}))


## One line someone from here would say about their island.
static func talk_line(r: Dictionary, now: float) -> String:
	return _bridge().TalkLine(var_to_bytes(r), now)


## The news a trader hears from other islands: only what a ship could have brought by now (delays: {region id:
## game minutes from there to here}; {} = no travel time).
static func rumor_from_elsewhere(regions: Dictionary, here: String, now: float, delays: Dictionary = {}) -> String:
	return _bridge().RumorFromElsewhere(regions, here, now, delays)
