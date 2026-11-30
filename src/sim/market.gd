extends RefCounted
## Markets (Phase 1.7 C4): timber, iron and cloth on every island (data/goods.json), made by the population's
## real job mix, used by everyone, shipped to where they pay most. Rules: csharp/Sim/Market.cs (via
## src/bridge/MarketBridge.cs). Stocks live in each Ledger region ("market"), saved with it.

static var _cs: RefCounted


static func _bridge() -> RefCounted:
	if _cs == null:
		_cs = load("res://src/bridge/MarketBridge.cs").new()
	return _cs


static func set_spec(goods: Dictionary) -> void:
	_bridge().SetSpec(goods)


## `days` for every island; returns the cargo ships sent [{from, to, good, amount}].
static func step(regions: Dictionary, shares: Dictionary, days: float, minutes: float) -> Array:
	return _bridge().Step(regions, shares, days, minutes)


## A unit of `good` on this island now.
static func price(region: Dictionary, good: String) -> float:
	return _bridge().Price(region, good)


## Takes (or with a negative amount, puts back) units of a good from an island's stock: a run on the market.
static func take(region: Dictionary, good: String, units: float) -> void:
	if not region.has("market"):
		return
	region.market[good] = maxf(float(region.market.get(good, 0.0)) - units, 0.0)
