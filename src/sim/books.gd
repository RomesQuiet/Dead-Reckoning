extends RefCounted
## Who pays, and out of what (ADR-020, the developer's law, 2026-12-29: nothing from nothing). An island's common purse is its
## wealth (coins a head, src/sim/ledger.gd) times its people; its stores are "market" and "food". Every coin or thing you are
## given comes out of one of these, of a person, of the Marines' chest or off the sea floor. Pure, no nodes.

const SHARE := 0.1  ## never more than this part of an island's purse at once


static func purse(region: Dictionary) -> float:
	return float(region.get("wealth", 0.0)) * maxf(float(region.get("population", 0)), 0.0)


## Coins out of an island's purse: what it could give (whole coins).
static func take(region: Dictionary, coins: float) -> int:
	var people := float(region.get("population", 0))
	if people < 1.0 or coins <= 0.0:
		return 0
	var got := floorf(minf(coins, purse(region) * SHARE))
	region.wealth = float(region.wealth) - got / people
	return int(got)


static func give(region: Dictionary, coins: float) -> void:
	var people := float(region.get("population", 0))
	if people >= 1.0:  # (coins < 0: they were paid out already)
		region.wealth = float(region.get("wealth", 0.0)) + coins / people
	elif not region.is_empty():
		region.estate = float(region.get("estate", 0.0)) + coins  # nobody lives there: the World Government collects it


## More or fewer people on an island; its purse stays what it was.
static func people(region: Dictionary, n: int) -> void:
	var was := purse(region)
	var none := int(region.get("population", 0)) <= 0
	region.population = maxi(n, 0)
	if n <= 0:
		region.estate = float(region.get("estate", 0.0)) + was
		region.wealth = 0.0
	else:
		if none:
			was = float(region.get("estate", 0.0))
			region.estate = 0.0
		region.wealth = was / float(n)


## A person pays `coins`; what they haven't got, their island's purse adds. Returns what was really paid.
static func pay(npc: Object, region: Dictionary, coins: int) -> int:
	var own := clampi(coins, 0, int(maxf(npc.coins, 0.0)))
	npc.coins -= float(own)
	return own + take(region, float(coins - own))


## Units of a good (or "food") out of an island's stores: what there was, up to `share` of the stock.
static func draw(region: Dictionary, good: String, units: float, share := 1.0) -> float:
	var have := stock(region, good)
	var got := clampf(units, 0.0, have * share)
	_put(region, good, have - got)
	return got


## All of it or nothing: a part that is no use to anybody stays where it is.
static func draw_all(region: Dictionary, good: String, units: float) -> bool:
	if stock(region, good) < units or region.is_empty():
		return false
	draw(region, good, units)
	return true


static func store(region: Dictionary, good: String, units: float) -> void:
	_put(region, good, stock(region, good) + maxf(units, 0.0))


static func stock(region: Dictionary, good: String) -> float:
	return maxf(float(region.get("food", 0.0) if good == "food" else region.get("market", {}).get(good, 0.0)), 0.0)


static func _put(region: Dictionary, good: String, units: float) -> void:
	if good == "food":
		region.food = units
	elif region.has("market"):
		region.market[good] = units
