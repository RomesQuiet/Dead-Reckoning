extends RefCounted
## The Ledger (M2.3): every island is a REGION of numbers, living on whether anyone is there or not.
## The few people you can meet (Living, src/sim/living.gd) are the visible tip; the Ledger is everyone else.
## Per region: population, food (days of stock), wealth (coins per person), mood (0..1), control, unrest.
## Each day: produce food, eat, trade surpluses to hungry regions, grow or starve, mood follows.
## Pure + deterministic. Living reads it: local food price and wages (price/wage below).

const FOOD_PER_PERSON := 1.0  ## food units a person eats per day
const BASE_PRICE := 3.0  ## coins per meal when food is normal (Living.FOOD_PRICE)
const TRADE_SHARE := 0.25  ## share of a surplus traders ship each day
const UNREST_MOOD := 0.25  ## below this mood a region turns restless (rebellions build on it later, M2.2)
const LEAVE_SHARE := 0.03  ## share of a suffering region's people who leave per day
const BETTER_BY := 0.2  ## people only move to a region this much happier (mood) that has food


## The starting numbers of every island, from the generated world (data/worldgen.json "regions").
static func create(islands: Array, config: Dictionary, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 9001
	var regions := {}
	for i in islands.size():
		var isl: Dictionary = islands[i]
		var t: Dictionary = config.regions.get(isl.template, config.regions.village)
		var size := 1.0 if isl.template == "start" else float(isl.radius) / 500.0  # bigger islands hold more people (the start hamlet is what it is)
		var pop := int(rng.randf_range(t.population[0], t.population[1]) * maxf(size, 0.1))
		var id: String = isl.get("id", "gen_%d" % i)
		regions[id] = {"id": id, "name": isl.name, "population": pop,
			"food_rate": rng.randf_range(t.food_per_person[0], t.food_per_person[1]),  # food made per person per day
			"food": float(pop) * rng.randf_range(5.0, 20.0),  # days of stock x people
			"wealth": rng.randf_range(t.wealth[0], t.wealth[1]), "mood": rng.randf_range(0.5, 0.8),
			"control": "independent", "unrest": false, "news": []}
	return regions


## `days` of time for all regions (fractions are fine: the world steps it every 10 game minutes).
## Returns the migrations that happened: [{"from": id, "to": id, "people": n}].
static func step(regions: Dictionary, days: float, minutes: float) -> Array:
	var ids: Array = regions.keys()
	ids.sort()  # dictionary order must not change the result
	for id: String in ids:
		var r: Dictionary = regions[id]
		var made: float = r.population * r.food_rate * days
		var eaten: float = r.population * FOOD_PER_PERSON * days
		r.food = maxf(r.food + made - eaten, 0.0)
	_trade(regions, ids, days, minutes)
	for id: String in ids:
		var r: Dictionary = regions[id]
		var stock_days := stock(r)
		var before_unrest: bool = r.unrest
		# Growth: fed + happy grows slowly; hunger kills and drives people away.
		var growth := 0.0
		if stock_days < 1.0:
			growth = -0.02 * days
			_news(r, minutes, "famine", "Food has run out on %s." % r.name)
		elif stock_days > 10.0 and r.mood > 0.5:
			growth = 0.002 * days
		r.population = maxi(int(round(r.population * (1.0 + growth))), 0) if r.population > 0 else 0
		r.wealth = maxf(r.wealth * (1.0 + (0.003 if stock_days > 5.0 else -0.004) * days), 0.5)
		# Mood drifts toward what life is like: food first, then money.
		var target := clampf(0.15 + clampf(stock_days / 15.0, 0.0, 0.6) + clampf(r.wealth / 100.0, 0.0, 0.25) - (0.35 if stock_days < 1.0 else 0.0), 0.0, 1.0)  # money can't buy food that isn't there
		r.mood = lerpf(r.mood, target, clampf(0.3 * days, 0.0, 1.0))
		r.unrest = r.mood < UNREST_MOOD and r.population > 0
		if r.unrest and not before_unrest:
			_news(r, minutes, "unrest", "People on %s are angry; there's talk of rising up." % r.name)
	return _migrate(regions, ids, days, minutes)


## People leave regions in famine or unrest for the happiest region that has food (if it's clearly better).
static func _migrate(regions: Dictionary, ids: Array, days: float, minutes: float) -> Array:
	var moves: Array = []
	for id: String in ids:
		var r: Dictionary = regions[id]
		if r.population <= 0 or not (r.unrest or stock(r) < 2.0):
			continue
		var best: Dictionary = {}
		for other_id: String in ids:
			var o: Dictionary = regions[other_id]
			if other_id != id and o.population > 0 and stock(o) > 5.0 and o.mood >= r.mood + BETTER_BY and (best.is_empty() or o.mood > best.mood):
				best = o
		if best.is_empty():
			continue
		r.leaving = r.get("leaving", 0.0) + r.population * LEAVE_SHARE * days  # fractions add up over steps
		var n := mini(int(r.leaving), r.population)
		if n <= 0:
			continue
		r.leaving -= n
		r.population -= n
		best.population += n
		best.food += n * 3.0  # they bring a little with them
		moves.append({"from": id, "to": best.id, "people": n})
		_news(r, minutes, "leaving", "Families are leaving %s for %s." % [r.name, best.name])
		_news(best, minutes, "arriving", "Newcomers from %s are arriving on %s." % [r.name, best.name])
	return moves


## Traders ship part of each surplus to the hungriest region; the seller gets richer.
static func _trade(regions: Dictionary, ids: Array, days: float, minutes: float) -> void:
	for id: String in ids:
		var seller: Dictionary = regions[id]
		var spare: float = seller.food - seller.population * FOOD_PER_PERSON * 10.0  # keep 10 days for yourself
		if spare <= 0.0:
			continue
		var buyer: Dictionary = {}
		for other_id: String in ids:
			var o: Dictionary = regions[other_id]
			if other_id != id and o.population > 0 and stock(o) < 5.0 and (buyer.is_empty() or stock(o) < stock(buyer)):
				buyer = o
		if buyer.is_empty():
			continue
		var amount := spare * clampf(TRADE_SHARE * days, 0.0, 1.0)
		seller.food -= amount
		buyer.food += amount
		seller.wealth += amount * price(buyer) / maxf(seller.population, 1.0) * 0.1
		if amount > buyer.population * 0.5:
			_news(buyer, minutes, "trade_" + id, "Ships from %s brought food to %s." % [seller.name, buyer.name])


## Days of food left.
static func stock(r: Dictionary) -> float:
	return r.food / maxf(r.population * FOOD_PER_PERSON, 1.0)


## Coins a meal costs here: scarce food is dear (x4 at most), plenty is cheap (x0.7).
static func price(r: Dictionary) -> float:
	return BASE_PRICE * clampf(10.0 / maxf(stock(r), 0.1), 0.7, 4.0) if r.population > 0 else BASE_PRICE


## How much a wage is worth here (Living: wage per hour x this).
static func wage_factor(r: Dictionary) -> float:
	return clampf(r.wealth / 40.0, 0.4, 2.5)


## One line someone from here would say about their island (news first, then how things are).
static func talk_line(r: Dictionary, now: float) -> String:
	if not r.news.is_empty() and now - float(r.news[-1].minutes) < 2880.0:
		return r.news[-1].text
	var s := stock(r)
	if s < 2.0:
		return "Food's running out on %s." % r.name
	if r.unrest:
		return "People here are angry. Something's going to break."
	if s > 20.0 and r.mood > 0.6:
		return "Good times on %s: full stores, full bellies." % r.name
	return ""


## The news a trader hears from other islands: the most recent item anywhere else.
static func rumor_from_elsewhere(regions: Dictionary, here: String, now: float) -> String:
	var best: Dictionary = {}
	for id: String in regions:
		if id == here:
			continue
		for n: Dictionary in regions[id].news:
			if now - float(n.minutes) < 2880.0 and (best.is_empty() or n.minutes > best.minutes):
				best = n
	return "They say: %s" % best.text if not best.is_empty() else ""


static func _news(r: Dictionary, minutes: float, kind: String, text: String) -> void:
	for n: Dictionary in r.news:  # one of each kind per two days
		if n.kind == kind and minutes - float(n.minutes) < 2880.0:
			return
	r.news.append({"minutes": minutes, "kind": kind, "text": text})
	if r.news.size() > 6:
		r.news.pop_front()
