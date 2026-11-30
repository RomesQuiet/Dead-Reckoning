extends RefCounted
## The Living sim (M2.3 v1): the people of an island live their days even when you're far away.
## Money: meals cost coins (paid to the island's trader); broke people borrow from friends and pay back later.
## Social: awake islanders meet: they chat (and gossip), argue, or fight, by their traits and what they think of
## each other. Everything goes into their memory (opinions of each other) and a short diary (life_log), which
## is what they tell you about (dialogue {news}, AI talk). Pure rules: character.gd holds the state.
##
## A "person" is anything with: id, real_name, island, role, traits, coins, doing, debts {creditor id: coins},
## life_log [{"minutes", "text", "with"}], ate_day, memory (Memory). Tests use the Person class below.

const FOOD_PRICE := 3.0
const LEND_OPINION := 15.0  ## a lender must think at least this well of the borrower
const REPAY_AT := 3.0  ## pay a debt back once you have this many meals' worth of coins
const MEETINGS_PER_HOUR := 0.35  ## per awake person
const LOG_SIZE := 12
const MEMORY_LIMIT := 80  ## oldest memories about other islanders are dropped beyond this (the player's stay)
const MAKE_PER_HOUR := 2.0  ## goods a fisher/farmer makes per hour of work (1 good = 1 person-day of food)
const SELL_AT := 8.0  ## a producer sells once they have this many goods
const TRADER_KEEPS := 20.0  ## a trader's stock beyond this goes to the island's stores (the Ledger's food)
const Ledger := preload("res://src/sim/ledger.gd")
const Factions := preload("res://src/sim/factions.gd")
const Traits := preload("res://src/sim/traits.gd")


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


## One step for everyone on the sim: `hours` of game time ending at `minutes`. Returns the events (for tests/F3).
## regions: {island name: Ledger region} (src/sim/ledger.gd): meal prices come from it and goods flow into it.
## politics: factions state (src/sim/factions.gd): members of factions at war don't get along.
static func step(people: Array, minutes: float, hours: float, rng: RandomNumberGenerator, regions: Dictionary = {}, politics: Dictionary = {}) -> Array:
	var events: Array = []
	var day := int(minutes / 1440.0) + 1
	var by_island := {}
	for p: Object in people:
		if p.island != "":
			by_island.get_or_add(p.island, []).append(p)
	for island: String in by_island:
		var folk: Array = by_island[island]
		var region: Dictionary = regions.get(island, {})
		var food_price: float = Ledger.price(region) if not region.is_empty() else FOOD_PRICE
		for p: Object in folk:
			if p.doing == "work" and p.produces != "":
				p.goods[p.produces] = p.goods.get(p.produces, 0.0) + MAKE_PER_HOUR * hours
				if p.goods[p.produces] >= SELL_AT:
					events.append(_sell(p, folk, region, food_price, minutes))
			if p.doing == "eat" and p.ate_day != day:
				events.append(_meal(p, folk, day, minutes, food_price))
				_family_dinner(p, folk, minutes)
			if p.role == "trader":
				_stock_island(p, region, food_price, minutes)
			_repay(p, folk, minutes, events)
		var awake := folk.filter(func(p: Object) -> bool: return p.doing != "sleep")
		if awake.size() >= 2:
			var meetings := _count(awake.size() * MEETINGS_PER_HOUR * hours, rng)
			for m in meetings:
				var a: Object = awake[rng.randi() % awake.size()]
				var b: Object = awake[rng.randi() % awake.size()]
				if a != b:
					events.append(meet(a, b, minutes, rng, politics))
		for p: Object in folk:
			_prune(p.memory)
	return events.filter(func(e: Dictionary) -> bool: return not e.is_empty())


## Buying food: from the island's trader if there is one. Broke: borrow from someone who likes you, or go hungry.
static func _meal(p: Object, folk: Array, day: int, minutes: float, food_price: float = FOOD_PRICE) -> Dictionary:
	var seller: Object = null
	for o: Object in folk:
		if o != p and o.role == "trader":
			seller = o
	if p.coins < food_price:
		var lender: Object = null
		for o: Object in folk:
			if o != p and o.coins >= food_price * 2.0 and o.memory.opinion_of(p.id) >= LEND_OPINION and Traits.lends(o.traits):
				lender = o
		if lender == null:
			p.ate_day = day
			write(p, minutes, "couldn't afford food and went hungry")
			p.memory.remember("went_hungry", p.id, 0.0)
			return {"kind": "hungry", "who": p.id}
		lender.coins -= food_price
		p.coins += food_price
		p.debts[lender.id] = p.debts.get(lender.id, 0.0) + food_price
		write(lender, minutes, "lent %s %d coins for food" % [p.real_name, ceili(food_price)], p.id)
		write(p, minutes, "borrowed %d coins from %s for food" % [ceili(food_price), lender.real_name], lender.id)
		lender.memory.remember("lent_money", p.id, 2.0)
		p.memory.remember("lent_me_money", lender.id, 8.0)
	p.coins -= food_price
	p.ate_day = day
	if seller:
		seller.coins += food_price
		seller.goods["food"] = maxf(seller.goods.get("food", 0.0) - 1.0, 0.0)  # the meal comes out of their stock
		write(p, minutes, "bought a meal from %s" % seller.real_name, seller.id)
		return {"kind": "meal", "who": p.id, "from": seller.id}
	write(p, minutes, "cooked a meal at home")
	return {"kind": "meal", "who": p.id}


## Over dinner, family on the same island tells each other what happened to them. That's how a family learns
## you beat one of them up: only once someone who knows tells them (no one knows what nobody told them).
static func _family_dinner(p: Object, folk: Array, minutes: float) -> void:
	var family: Array = p.get("family") if p.get("family") != null else []
	for relative: Object in folk:
		if not relative.id in family:
			continue
		for e: Dictionary in p.memory.entries:
			if e.about == relative.id or e.event.begins_with("heard_") or absf(e.weight) < 10.0:
				continue
			if e.event == "beat_me_up":
				if not relative.memory.has_about("hurt_my_family", e.about):
					relative.memory.remember("hurt_my_family", e.about, -25.0)
					write(relative, minutes, "heard from %s that %s beat them up" % [p.real_name, "a stranger" if e.about == "player" else "someone"], p.id)
			elif not relative.memory.has_about("heard_" + e.event, e.about) and not relative.memory.has_about(e.event, e.about):
				relative.memory.remember("heard_" + e.event, e.about, e.weight * 0.5)


## A fisher/farmer sells their catch: to the island's trader (who stocks it for meals), else at the market
## (straight into the island's stores). Half the meal price per good.
static func _sell(p: Object, folk: Array, region: Dictionary, food_price: float, minutes: float) -> Dictionary:
	var units: float = p.goods[p.produces]
	var pay := units * food_price * 0.5
	var trader: Object = null
	for o: Object in folk:
		if o != p and o.role == "trader" and o.coins >= pay:
			trader = o
	p.goods[p.produces] = 0.0
	p.coins += pay
	if trader:
		trader.coins -= pay
		trader.goods["food"] = trader.goods.get("food", 0.0) + units
		write(p, minutes, "sold %d %s to %s" % [int(units), p.produces, trader.real_name], trader.id)
		trader.memory.remember("sold_to_me", p.id, 1.0)
		return {"kind": "sold", "who": p.id, "to": trader.id, "units": units}
	if not region.is_empty():
		region.food += units
	write(p, minutes, "sold %d %s at the market" % [int(units), p.produces])
	return {"kind": "sold", "who": p.id, "to": "market", "units": units}


## A trader's spare stock goes to the island's stores (the Ledger), for a price.
static func _stock_island(trader: Object, region: Dictionary, food_price: float, minutes: float) -> void:
	var spare: float = trader.goods.get("food", 0.0) - TRADER_KEEPS
	if spare <= 0.0 or region.is_empty():
		return
	trader.goods["food"] -= spare
	region.food += spare
	trader.coins += spare * food_price * 0.6
	write(trader, minutes, "sold %d goods to the island's stores" % int(spare))


static func _repay(p: Object, folk: Array, minutes: float, events: Array) -> void:
	if not Traits.pays_debts(p.traits):
		return  # a liar keeps the money (their creditor may ask you about it: src/sim/asks.gd)
	for creditor_id: String in p.debts.keys():
		var owed: float = p.debts[creditor_id]
		if p.coins < owed + FOOD_PRICE * REPAY_AT:
			continue
		for o: Object in folk:
			if o.id == creditor_id:
				p.coins -= owed
				o.coins += owed
				p.debts.erase(creditor_id)
				write(p, minutes, "paid %s back %d coins" % [o.real_name, int(owed)], o.id)
				write(o, minutes, "got %d coins back from %s" % [int(owed), p.real_name], p.id)
				o.memory.remember("paid_me_back", p.id, 6.0)
				events.append({"kind": "repaid", "who": p.id, "to": o.id})


## Two islanders meet. Kind people who get on chat (and swap gossip); prickly ones argue; enemies may fight.
static func meet(a: Object, b: Object, minutes: float, rng: RandomNumberGenerator, politics: Dictionary = {}) -> Dictionary:
	var mutual: float = (a.memory.opinion_of(b.id) + b.memory.opinion_of(a.id)) / 2.0
	var fa: String = a.get("faction") if a.get("faction") != null else ""
	var fb: String = b.get("faction") if b.get("faction") != null else ""
	if fa != "" and fb != "" and not politics.is_empty() and Factions.relation(politics, fa, fb) < -50.0:
		mutual -= 30.0  # a navy sailor and a pirate on the same island: trouble
	var kindness: float = (a.traits.get("kindness", 0.5) + b.traits.get("kindness", 0.5)) / 2.0
	var temper: float = maxf(a.traits.get("aggression", 0.0), b.traits.get("aggression", 0.0))
	if temper > 0.7 and mutual < -15.0 and rng.randf() < 0.5:
		return _fight(a, b, minutes, rng)
	if rng.randf() < kindness + mutual / 100.0 - temper * 0.3:
		for pair: Array in [[a, b], [b, a]]:
			pair[0].memory.remember("chatted", pair[1].id, 3.0)
			write(pair[0], minutes, "chatted with %s" % pair[1].real_name, pair[1].id)
		_gossip(a, b, minutes)
		_gossip(b, a, minutes)
		return {"kind": "chat", "a": a.id, "b": b.id}
	if temper > 0.4 and rng.randf() < temper - kindness * 0.5:
		for pair: Array in [[a, b], [b, a]]:
			pair[0].memory.remember("argued", pair[1].id, -6.0)
			write(pair[0], minutes, "argued with %s" % pair[1].real_name, pair[1].id)
		return {"kind": "argue", "a": a.id, "b": b.id}
	return {}


static func _fight(a: Object, b: Object, minutes: float, rng: RandomNumberGenerator) -> Dictionary:
	var a_power: float = a.traits.get("bravery", 0.5) + a.traits.get("aggression", 0.5) + rng.randf()
	var b_power: float = b.traits.get("bravery", 0.5) + b.traits.get("aggression", 0.5) + rng.randf()
	var winner: Object = a if a_power >= b_power else b
	var loser: Object = b if winner == a else a
	var taken := minf(loser.coins, FOOD_PRICE * 2.0)
	loser.coins -= taken
	winner.coins += taken
	loser.memory.remember("beat_me_up", winner.id, -20.0)
	winner.memory.remember("fought", loser.id, -5.0)
	write(winner, minutes, "fought %s and won" % loser.real_name, loser.id)
	write(loser, minutes, "got beaten up by %s and lost %d coins" % [winner.real_name, int(taken)], winner.id)
	return {"kind": "fight", "winner": winner.id, "loser": loser.id}


## The teller passes on their strongest first-hand memory about someone else (the player included) at half weight.
static func _gossip(teller: Object, listener: Object, minutes: float) -> void:
	var best: Dictionary = {}
	for e: Dictionary in teller.memory.entries:
		if e.event.begins_with("heard_") or e.about == teller.id or e.about == listener.id or absf(e.weight) < 10.0:
			continue
		if listener.memory.has_about(e.event, e.about) or listener.memory.has_about("heard_" + e.event, e.about):
			continue
		if best.is_empty() or absf(e.weight) > absf(best.weight):
			best = e
	if best.is_empty():
		return
	listener.memory.remember("heard_" + best.event, best.about, best.weight * 0.5)
	var about_name: String = "you" if best.about == "player" else "someone"
	write(listener, minutes, "heard some gossip from %s about %s" % [teller.real_name, about_name], teller.id)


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


## A whole number of events from an expected count (keeps long time jumps fair without looping per minute).
static func _count(expected: float, rng: RandomNumberGenerator) -> int:
	var n := int(expected)
	if rng.randf() < expected - n:
		n += 1
	return mini(n, 40)


static func _prune(memory: RefCounted) -> void:
	var extra: int = memory.entries.size() - MEMORY_LIMIT
	var i := 0
	while extra > 0 and i < memory.entries.size():
		if memory.entries[i].about != "player":
			memory.entries.remove_at(i)
			extra -= 1
		else:
			i += 1
