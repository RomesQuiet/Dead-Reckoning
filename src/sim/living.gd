extends RefCounted
## The Living sim (M2.3 v1): the people of an island live their days even when you're far away.
## Money: meals cost coins (paid to the island's trader); broke people borrow from friends and pay back later.
## Social: awake islanders meet: they chat (and gossip), argue, or fight, by their traits and what they think of
## each other. Everything goes into their memory (opinions of each other) and a short diary (life_log), which
## is what they tell you about (dialogue {news}, AI talk). The rules are C# (csharp/Sim/Living.cs, Phase 1.7 C2);
## this file forwards to them and keeps the small diary helpers the game uses. character.gd holds the state.
##
## A "person" is anything with: id, real_name, island, role, traits, coins, doing, debts {creditor id: coins},
## life_log [{"minutes", "text", "with"}], ate_day, memory (Memory). Tests use the Person class below.

const FOOD_PRICE := 150.0  ## (same as Sim.Living.FoodPrice)
const LEND_OPINION := 15.0  ## a lender must think at least this well of the borrower
const REPAY_AT := 3.0  ## pay a debt back once you have this many meals' worth of coins
const MEETINGS_PER_HOUR := 0.35  ## per awake person
const LOG_SIZE := 12
const MEMORY_LIMIT := 80  ## oldest memories about other islanders are dropped beyond this (the player's stay)
const MAKE_PER_HOUR := 2.0  ## goods a fisher/farmer makes per hour of work (1 good = 1 person-day of food)
const SELL_AT := 8.0  ## a producer sells once they have this many goods
const TRADER_KEEPS := 20.0  ## a trader's stock beyond this goes to the island's stores (the Ledger's food)


class Person:
	var id := ""
	var real_name := ""
	var island := ""
	var role := ""
	var traits := {}
	var coins := 0.0
	var doing := ""
	var debts := {}
	var life_log: Array = []
	var ate_day := -1
	var produces := ""  ## "fish", "crops" or "" (data role "produces")
	var family: Array = []  ## ids of family members
	var faction := ""  ## faction id they serve ("" = none)
	var goods := {}  ## {"fish": units}
	var memory: RefCounted


static var _cs: RefCounted


static func _bridge() -> RefCounted:
	if _cs == null:
		_cs = load("res://src/bridge/LivingBridge.cs").new()
	return _cs


## One step for everyone on the sim: `hours` of game time ending at `minutes`. Returns the events (for tests/F3).
## regions: {island name: Ledger region}: meal prices come from it and goods flow into it.
## politics: factions state (src/sim/factions.gd): members of factions at war don't get along.
## The rules are C# since Phase 1.7 C2 (csharp/Sim/Living.cs); the same objects are updated in place.
static func step(people: Array, minutes: float, hours: float, rng: RandomNumberGenerator, regions: Dictionary = {}, politics: Dictionary = {}) -> Array:
	return _bridge().Step(people, minutes, hours, rng, regions, politics)


## Two islanders meet: chat (and gossip), argue, or fight (C#).
static func meet(a: Object, b: Object, minutes: float, rng: RandomNumberGenerator, politics: Dictionary = {}) -> Dictionary:
	return _bridge().Meet(a, b, minutes, rng, politics)


## Adds a line to someone's diary (verb phrase, past tense: "argued with Kai Hook").
static func write(p: Object, minutes: float, text: String, with_id: String = "") -> void:
	p.life_log.append({"minutes": minutes, "text": text, "with": with_id})
	if p.life_log.size() > LOG_SIZE:
		p.life_log.pop_front()


## Their most interesting recent event as something they'd say ("I argued with Kai Hook earlier."), or "".
static func news_line(p: Object, now: float) -> String:
	for i in range(p.life_log.size() - 1, -1, -1):
		var e: Dictionary = p.life_log[i]
		if now - float(e.minutes) > 720.0:
			break
		if not e.text.begins_with("cooked") and not e.text.begins_with("bought a meal"):
			return "I %s earlier." % e.text
	return ""


## Their day so far, for the AI: "Earlier today you: argued with Kai Hook; bought a meal from Vera."
static func day_text(p: Object, now: float) -> String:
	var recent: Array = p.life_log.filter(func(e: Dictionary) -> bool: return now - float(e.minutes) <= 720.0).slice(-3)
	if recent.is_empty():
		return ""
	return "Earlier today you: %s." % "; ".join(recent.map(func(e: Dictionary) -> String: return e.text))
