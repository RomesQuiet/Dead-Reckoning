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

const Books := preload("res://src/sim/books.gd")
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
	var lands := {}
	for p: Object in people:
		if regions.has(p.island):
			lands[p.island] = regions[p.island]
	var out: Array = bytes_to_var(_bridge().StepPacked(_pack(people, rng, lands, politics), minutes, hours))
	for name: String in out[1]:
		regions[name].food = out[1][name][0]
		Books.give(regions[name], out[1][name][1])  # (what the people paid in, or were paid: ADR-021)
	return _unpack(out, people, rng)


## Everything goes over as one block of bytes and comes back as one (csharp/Sim/Packed.cs says why).
static func _pack(people: Array, rng: RandomNumberGenerator, lands: Dictionary, politics: Dictionary) -> PackedByteArray:
	var rows: Array = []
	var ties: Variant = {} if politics.has("factions") else null  # {faction: {other: relation}} of the factions among them
	for p: Object in people:
		var m: Object = p.memory
		var scale: Variant = m.get("insult_scale")
		rows.append([p.id, p.real_name, p.island, p.role, p.doing, p.produces, p.faction, p.coins, p.ate_day, p.traits, p.debts,
			p.goods, p.family, p.life_log, m.now, m.half_life_days, 1.0 if scale == null else scale, m.entries, p.get("worked_hours") if p.get("worked_hours") != null else -1.0])
		if ties != null and p.faction != "" and not ties.has(p.faction) and politics.factions.has(p.faction):
			ties[p.faction] = politics.factions[p.faction].relations
	return var_to_bytes([rng.state, lands, ties, rows])


static func _unpack(out: Array, people: Array, rng: RandomNumberGenerator) -> Array:
	rng.state = out[0]
	for r: Array in out[2]:  # [index, coins, ate_day, debts, goods, diary, memories]; null = as it was
		var p: Object = people[r[0]]
		p.coins = r[1]
		p.ate_day = r[2]
		if r[3] != null:
			p.debts.clear()
			p.debts.merge(r[3])
		if r[4] != null:
			p.goods.clear()
			p.goods.merge(r[4])
		if r[5] != null:
			p.life_log.assign(r[5])
		if r[6] != null:
			p.memory.entries.assign(r[6])
	return out[3]


## Two islanders meet: chat (and gossip), argue, or fight (C#).
static func meet(a: Object, b: Object, minutes: float, rng: RandomNumberGenerator, politics: Dictionary = {}) -> Dictionary:
	return _unpack(bytes_to_var(_bridge().MeetPacked(_pack([a, b], rng, {}, politics), minutes)), [a, b], rng)[0]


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
