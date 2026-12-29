extends RefCounted
## What a trader really has (ADR-020, developer, 2026-12-29): a few small things on them ("me"), most of it and the big
## things on their bench ("bench"), the longest things and whole loads in their store ("store"). A world begins with its
## counters laid out; from then on a thing is always somewhere: sold, stolen, bought back, shipped to another trader. What
## is sold is made anew, a little a day, out of the island's own iron, timber, cloth and food. Pure.
## A shop = {"me": {item: count}, "bench": {}, "store": {}, "day": last restocked, "island"}; world_gen.shops, saved.

const Arsenal := preload("res://src/sim/arsenal.gd")
const Books := preload("res://src/sim/books.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const PLACES := ["me", "bench", "store"]
const BULK := 10  ## a sack or a crate of a small thing, out of the store
const ARMS := 16  ## blades and guns a trader has room for
const A_DAY := 3  ## things made a day to fill the gaps
const LEAVE := 0.5  ## of an island's stock of a good is not touched for a counter
## item -> how many are laid out: [on them, on the bench, in the store]
const SMALL := {"fish": [2, 6, 40], "meal": [2, 6, 20], "feast": [0, 3, 0], "bandage": [2, 5, 20], "shot": [2, 6, 30], "knife": [1, 2, 0], "throwing_knife": [1, 1, 0], "grenade": [0, 2, 0]}


## Where a thing is kept: "small" (they may carry it), "big" (the bench), "huge" (too long for a bench: the store).
static func size(items: Dictionary, id: String) -> String:
	var it: Dictionary = items.items.get(id, {})
	return str(it.get("size", "small" if it.get("kind", "") in ["food", "medicine", "ammo", "thrown"] else "big"))


## What one bundle of it is made of: [good, units].
static func matter(items: Dictionary, id: String) -> Array:
	var it: Dictionary = items.items[id]
	return ["food", float(it.meals)] if it.kind == "food" else [str(it.good), float(it.units)]


static func empty(island: String) -> Dictionary:
	return {"me": {}, "bench": {}, "store": {}, "day": 0, "island": island}


static func _keep(items: Dictionary, id: String) -> String:
	return "store" if size(items, id) == "huge" else "bench"


## A counter as the world begins. key = whose, wealth = their island's.
static func start(items: Dictionary, island: String, key: String, wealth: float) -> Dictionary:
	var shop := empty(island)
	for id: String in SMALL:
		for k in PLACES.size():
			if SMALL[id][k] > 0:
				shop[PLACES[k]][id] = int(SMALL[id][k])
	for id: String in Arsenal.on_offer(items, key, 0, wealth):
		if not SMALL.has(id):
			shop[_keep(items, id)][id] = 2 if items.items[id].get("common", false) else 1
	return shop


## A day's work: the food is made up again, a few other things too, out of the island's stores; what there is too much of
## goes back into them.
## keeper: the trader, who pays the island for what goes into it (null: tests).
static func restock(shop: Dictionary, items: Dictionary, region: Dictionary, key: String, day: int, keeper: Object = null) -> void:
	if int(shop.day) >= day:
		return
	shop.day = day
	var room := A_DAY
	for id: String in SMALL:
		for k in PLACES.size():
			var gap := int(SMALL[id][k]) - int(shop[PLACES[k]].get(id, 0))
			if gap > 0:
				_make(shop, items, region, PLACES[k], id, gap, keeper)
			elif -gap > 2 * int(SMALL[id][k]) + BULK:
				_unmake(shop, items, region, PLACES[k], id, -gap)
	var arms := 0
	for at: String in ["bench", "store"]:
		for id: String in shop[at]:
			arms += 0 if SMALL.has(id) else int(shop[at][id])
	for id: String in Arsenal.on_offer(items, key, day, float(region.get("wealth", 2000.0))):
		if room > 0 and arms < ARMS and not SMALL.has(id) and where(shop, id) == "":
			var made := _make(shop, items, region, _keep(items, id), id, 1, keeper)
			room -= made
			arms += made


static func _make(shop: Dictionary, items: Dictionary, region: Dictionary, at: String, id: String, want: int, keeper: Object = null) -> int:
	var m := matter(items, id)
	var n := mini(want, int(Books.stock(region, m[0]) * (1.0 - LEAVE) / m[1]))
	if keeper and n > 0:  # at the island's price, less the trader's third; never with their last coins
		var each: float = m[1] * (Ledger.price(region) if m[0] == "food" else Market.price(region, m[0])) * 0.67
		n = mini(n, int(maxf(keeper.coins - 300.0, 0.0) * 0.5 / maxf(each, 0.01)))
		keeper.coins -= n * each
		Books.give(region, n * each)
	if n > 0:
		Books.draw(region, m[0], n * m[1])
		shop[at][id] = int(shop[at].get(id, 0)) + n
	return n


static func _unmake(shop: Dictionary, items: Dictionary, region: Dictionary, at: String, id: String, n: int) -> void:
	if take(shop, at, id, n):
		var m := matter(items, id)
		Books.store(region, m[0], n * m[1])


## Ships carry things between traders: one blade or gun of each changes places, so a counter you know has something new.
static func swap(a: Dictionary, b: Dictionary, items: Dictionary, roll: int) -> void:
	var pick := func(s: Dictionary) -> String:
		var ids: Array = (s.bench.keys() + s.store.keys()).filter(func(id: String) -> bool: return not SMALL.has(id))
		ids.sort()
		return "" if ids.is_empty() else ids[posmod(roll, ids.size())]
	var x: String = pick.call(a)
	var y: String = pick.call(b)
	if x == "" or y == "" or x == y:
		return
	take(a, where(a, x), x)
	take(b, where(b, y), y)
	put(a, items, y)
	put(b, items, x)


## Everything it holds, by good: {good: units}.
static func holds(shop: Dictionary, items: Dictionary) -> Dictionary:
	var out := {}
	for at: String in PLACES:
		for id: String in shop[at]:
			var m := matter(items, id)
			out[m[0]] = float(out.get(m[0], 0.0)) + m[1] * float(shop[at][id])
	for id: String in shop.get("loose", {}):
		var m := matter(items, id)
		out[m[0]] = float(out.get(m[0], 0.0)) + m[1] * float(shop.loose[id]) / float(items.items[id].get("pack", 1))
	return out


static func take(shop: Dictionary, at: String, id: String, n := 1) -> bool:
	if n <= 0 or int(shop.get(at, {}).get(id, 0)) < n:
		return false
	shop[at][id] = int(shop[at][id]) - n
	if shop[at][id] <= 0:
		shop[at].erase(id)
	return true


static func put(shop: Dictionary, items: Dictionary, id: String, n := 1) -> void:
	var at := _keep(items, id)
	shop[at][id] = int(shop[at].get(id, 0)) + n


## The first place that has it: on them, on the bench, in the store ("" = nowhere).
static func where(shop: Dictionary, id: String) -> String:
	for at: String in PLACES:
		if int(shop[at].get(id, 0)) > 0:
			return at
	return ""


## Out of a save (checked: a file players can edit).
static func clean(d: Variant, items: Dictionary) -> Dictionary:
	var out := {}
	for who: Variant in d if d is Dictionary else {}:
		var s: Variant = d[who]
		if not who is String or not s is Dictionary or not s.get("island") is String:
			continue
		var shop := empty(s.island)
		shop.day = int(s.day) if s.get("day") is float or s.get("day") is int else 0
		for at: String in PLACES:
			for id: Variant in s.get(at, {}) if s.get(at) is Dictionary else {}:
				if id is String and items.items.has(id) and (s[at][id] is float or s[at][id] is int) and int(s[at][id]) > 0:
					shop[at][id] = mini(int(s[at][id]), 9999)
		if s.get("loose") is Dictionary:  # (a few shots sold back, not yet a bundle)
			shop.loose = {}
			for id: Variant in s.loose:
				if id is String and items.items.has(id) and (s.loose[id] is float or s.loose[id] is int) and int(s.loose[id]) > 0:
					shop.loose[id] = mini(int(s.loose[id]), 99)
		out[who] = shop
	return out
