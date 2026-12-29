extends RefCounted
## Phase 1.6 "Something to do": the money side of what you can do. Pure rules, no nodes.
## D1 jobs (data/jobs.json), D2 items + prices (data/items.json), D6 house prices.
## region = an island's Ledger region (src/sim/ledger.gd) or {} (then plain prices).

const Ledger := preload("res://src/sim/ledger.gd")
const Traits := preload("res://src/sim/traits.gd")
const Market := preload("res://src/sim/market.gd")
const Combat := preload("res://src/sim/combat.gd")


## What a thing is like, as [[name, value], ...]: the box at a trader's and the Bag page.
static func specs(items: Dictionary, item: String) -> Array:
	var it: Dictionary = items.items.get(item, {})
	match str(it.get("kind", "")):
		"food", "medicine":
			return [["Kind", "Food" if it.kind == "food" else "Medicine"], ["Heals", "%d HP" % int(it.heal)]]
		"weapon":
			return [["Kind", "Blade or club"], ["Damage", "+%d" % int(it.damage)], ["Extra reach", "%.2f m" % float(it.reach)],
				["Time between blows", "%.2f s" % float(it.swing)], ["Way of fighting", str(Combat.family(it).text)]]
		"gun":
			var out := [["Kind", "Firearm"], ["Damage", ("%d x %d" % [int(it.pellets), int(it.damage)]) if it.has("pellets") else str(int(it.damage))],
				["Range", "%d m" % int(it.range)], ["Time to load", "%.1f s" % float(it.reload)]]
			if it.has("head"):
				out.append(["Head shot", "x%.1f" % float(it.head)])
			if int(it.get("barrels", 1)) > 1:
				out.append(["Shots before loading", str(int(it.barrels))])
			return out
		"thrown":
			var out := [["Kind", "Thrown"], ["Damage", str(int(it.damage))], ["Range", "%d m" % int(it.range)], ["In a bundle", str(int(it.get("pack", 1)))]]
			if it.has("blast"):
				out.append(["Blast", "%d m" % int(it.blast)])
			return out
		"ammo":
			return [["Kind", "For guns"], ["Shots in a bundle", str(int(it.get("pack", 1)))]]
	return []


# ---------------------------------------------------------------- returns (data/items.json "refunds")

## Coins back for something bought for `paid` at game minute `at`: all of it within full_hours, part_share of it within
## part_hours, nothing after.
static func refund(rules: Dictionary, paid: int, at: float, now: float) -> int:
	var hours := (now - at) / 60.0
	if hours <= float(rules.full_hours):
		return paid
	return int(float(paid) * float(rules.part_share)) if hours <= float(rules.part_hours) else 0


static func refund_policy(rules: Dictionary) -> String:
	return "Returns: unused goods, to the trader who sold them. All your money back within %d hours, %d%% within %d hours. Cargo and ships are not taken back." % [
		int(rules.full_hours), int(float(rules.part_share) * 100.0), int(rules.part_hours)]


## The job `role` offers here: {"task", "thing", "color", "count", "pay", "done"} or {} if that role has none.
static func job(jobs: Dictionary, role: String, region: Dictionary, boss_traits: Dictionary = {}) -> Dictionary:
	if not jobs.roles.has(role):
		return {}
	var j: Dictionary = jobs.roles[role].duplicate()
	var wage: float = Ledger.wage_factor(region) if not region.is_empty() else 1.0
	j.pay = maxi(int(round(float(j.pay) * wage * Traits.pay_factor(boss_traits))), 1)  # a greedy boss pays less
	j.task = j.task % int(j.count)
	return j


## Coins `item` costs here. Food follows the island's meal price: scarce food is dear.
## seller: their traits (a greedy one charges up to 20% more, a generous one 20% less; {} = the plain price).
## discount: your Charisma's share off (ADR-004 R1; src/sim/progression.gd).
static func price(items: Dictionary, item: String, region: Dictionary, seller: Dictionary = {}, discount: float = 0.0) -> int:
	var it: Dictionary = items.items[item]
	var f: float = Traits.price_factor(seller) * (1.0 - discount)
	if it.kind == "food":
		var meal: float = Ledger.price(region) if not region.is_empty() else Ledger.BASE_PRICE
		return maxi(int(ceil(meal * float(it.meals) * f)), 1)
	if it.has("good"):  # made of a trade good: its price on this island's market (C4)
		return maxi(int(round(float(it.units) * Market.price(region, it.good) * f)), 1)
	return maxi(int(round(float(it.price) * f)), 1)


## A greedy buyer pays you less for it, a generous one more.
static func sell_price(items: Dictionary, item: String, region: Dictionary, buyer: Dictionary = {}) -> int:
	return maxi(int(price(items, item, region) * float(items.sell_share) / float(items.items[item].get("pack", 1)) / Traits.price_factor(buyer)), 1)


## Buys one: changes `bag` ({item: count}) and returns the coins left, or -1 if you can't afford it.
static func buy(items: Dictionary, item: String, region: Dictionary, coins: int, bag: Dictionary, seller: Dictionary = {}, discount: float = 0.0) -> int:
	var cost := price(items, item, region, seller, discount)
	if cost > coins:
		return -1
	bag[item] = int(bag.get(item, 0)) + int(items.items[item].get("pack", 1))
	if items.items[item].has("good"):
		Market.take(region, items.items[item].good, float(items.items[item].units))  # a run on the market: the price rises
	return coins - cost


## Sells one: returns the coins you get, or 0 if you don't have it.
static func sell(items: Dictionary, item: String, region: Dictionary, bag: Dictionary, buyer: Dictionary = {}) -> int:
	if int(bag.get(item, 0)) <= 0:
		return 0
	var got := sell_price(items, item, region, buyer)
	take(bag, item)
	if items.items[item].has("good"):
		Market.take(region, items.items[item].good, -float(items.items[item].units) / float(items.items[item].get("pack", 1)))  # back on the market
	return got


static func take(bag: Dictionary, item: String) -> void:
	bag[item] = int(bag[item]) - 1
	if bag[item] <= 0:
		bag.erase(item)


## The hotbar: fists ("") first, then every weapon you carry, in data/items.json order.
static func hotbar(items: Dictionary, bag: Dictionary) -> Array:
	var out: Array = [""]
	for item: String in items.items:
		if items.items[item].kind in ["weapon", "gun", "thrown"] and int(bag.get(item, 0)) > 0:
			out.append(item)
	return out


## The first food in the bag ("" if none): sorted so it's the same every time.
static func any_food(items: Dictionary, bag: Dictionary) -> String:
	var keys := bag.keys()
	keys.sort()
	for item: String in keys:
		if items.items.get(item, {}).get("kind") == "food":
			return item
	return ""


static func house_price(jobs: Dictionary, region: Dictionary) -> int:
	var wage: float = Ledger.wage_factor(region) if not region.is_empty() else 1.0
	return int(round(float(jobs.house_price) * wage / 10.0)) * 10


## A week's rent for the same house: a fifth of its price (at least 250 coins).
static func rent_price(jobs: Dictionary, region: Dictionary) -> int:
	return maxi(house_price(jobs, region) / 5, 250)


# ---------------------------------------------------------------- cargo (2026-12-16, developer: "enhance the trading system")
## Goods by the hold-load at a trader: buy here, sail, sell where they are scarce. Prices follow the island's market
## (Market.price: stock vs use), with the trader's cut both ways; a greedy trader takes more.
const CARGO_MARGIN := 0.12
const CARGO_LOT := 5  ## units per click


## One unit of `good` here, buying (`buying`) or selling to a trader with `traits`.
static func cargo_price(market_price: float, buying: bool, traits: Dictionary = {}) -> int:
	var f: float = Traits.price_factor(traits)
	return maxi(int(round(market_price * ((1.0 + CARGO_MARGIN) * f if buying else (1.0 - CARGO_MARGIN) / f))), 1)


## What you have seen yourself (information rule): seen = {island: {"day": d, "goods": {good: sell price}}}. The best
## place you know to SELL `good`, other than `here`: {island, price, day} or {}.
static func best_seen(seen: Dictionary, good: String, here: String) -> Dictionary:
	var best := {}
	for island: String in seen:
		var p: Variant = seen[island].get("goods", {}).get(good)
		if island != here and (p is int or p is float) and (best.is_empty() or float(p) > float(best.price)):
			best = {"island": island, "price": int(p), "day": int(seen[island].get("day", 0))}
	return best
