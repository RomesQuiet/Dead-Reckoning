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


## `days` for every island; returns the cargo ships sent. transit (ADR-001): the ships at sea [{id, from, to, good,
## amount, depart, arrive, fx, fz, tx, tz, robbed}], updated in place (arrivals delivered or reported lost, new ones
## added); ports: {region id: [x, z, radius]}. Without them a shipment arrives at once (tests).
static func step(regions: Dictionary, shares: Dictionary, days: float, minutes: float, transit: Array = [], ports: Dictionary = {}) -> Array:
	var all := regions.values()
	var out: Array = bytes_to_var(_bridge().Step(var_to_bytes([all, shares, transit, ports]), days, minutes))
	for i in all.size():
		all[i].merge(out[0][i], true)
	transit.assign(out[1])
	return out[2]


## Where a ship at sea is now: Vector2(x, z) along its route.
static func where(ship: Dictionary, minutes: float) -> Vector2:
	var p: Array = _bridge().Where(ship, minutes)
	return Vector2(p[0], p[1])


## A unit of `good` on this island now.
static func price(region: Dictionary, good: String) -> float:
	return _bridge().Price(var_to_bytes(region), good)


## Takes (or with a negative amount, puts back) units of a good from an island's stock: a run on the market.
static func take(region: Dictionary, good: String, units: float) -> void:
	if not region.has("market"):
		return
	region.market[good] = maxf(float(region.market.get(good, 0.0)) - units, 0.0)
