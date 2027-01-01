extends RefCounted
## What things cost elsewhere, as the last ship told it (ADR-023: nobody knows today's price twenty kilometres off). Each island's asking
## prices are written down once a day; another island knows them as they were as many days ago as word takes to sail there. Pure.
## book = {day (text): {region id: {good: price}}}; world_gen.asked, saved.

const Market := preload("res://src/sim/market.gd")
const KEEP := 31  ## days


static func note(book: Dictionary, day: int, regions: Dictionary, goods: Array) -> void:
	var page := {}
	for id: String in regions:
		var all := {}
		var r: Dictionary = regions[id].duplicate()
		r.erase("news")  # (thousands of words nobody needs for a price)
		for g: String in goods:
			all[g] = snappedf(Market.price(r, g), 0.1)
		page[id] = all
	book[str(day)] = page
	while book.size() > KEEP:
		var old: Array = book.keys()
		old.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b))
		book.erase(old[0])


## {prices, days: how old the word is}; {} = no word at all. delay = minutes word takes from there.
static func of(book: Dictionary, id: String, day: int, delay: float) -> Dictionary:
	var want := day - int(ceil(delay / 1440.0))
	var best := ""
	var first := ""
	for d: String in book:
		if first == "" or int(d) < int(first):
			first = d
		if int(d) <= want and (best == "" or int(d) > int(best)):
			best = d
	best = best if best != "" else first  # (the world has only begun: what the ships said before you came)
	if best == "" or not book[best].has(id):
		return {}
	return {"prices": book[best][id], "days": maxi(day - int(best), 0)}


static func clean(d: Variant) -> Dictionary:
	var out := {}
	for day: Variant in d if d is Dictionary else {}:
		if day is String and day.is_valid_int() and d[day] is Dictionary:
			out[day] = {}
			for id: Variant in d[day]:
				if id is String and d[day][id] is Dictionary and d[day][id].values().all(func(v: Variant) -> bool: return v is float or v is int):
					out[day][id] = d[day][id]
	return out
