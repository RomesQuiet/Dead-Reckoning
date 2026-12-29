extends RefCounted
## How things stand on an island, in a few words its people would use (developer, 2026-12-29: "adjust NPCs for the new simulation"):
## read off the books (food, purse, prices, news), it colours what they say (data/lines.json "times"), how they look and pass the
## day, what they buy, and what the AI knows. Pure. They know it because they live there (information rule).

const Books := preload("res://src/sim/books.gd")
const BAD := ["starving", "ruined", "poor"]


## Words that fit: starving / hungry, ruined / poor / rich, relief, settled, raided, short_<good>, plenty.
static func of(region: Dictionary, prices: Dictionary, goods: Dictionary, now: float) -> Array:
	if region.is_empty() or int(region.get("population", 0)) <= 0:
		return []
	var out: Array = []
	var days := float(region.get("food", 0.0)) / maxf(float(region.population), 1.0)
	var coins := float(region.get("wealth", 1000.0))
	if days < 2.0:
		out.append("starving")
	elif days < 4.0:
		out.append("hungry")
	elif days > 14.0:
		out.append("plenty")
	if coins < 350.0:
		out.append("ruined")
	elif coins < 750.0:
		out.append("poor")
	elif coins > 3000.0:
		out.append("rich")
	for g: String in goods:
		if float(prices.get(g, 0.0)) > float(goods[g].base_price) * 1.7:
			out.append("short_" + g)
	for n: Dictionary in region.get("news", []):
		if now - float(n.minutes) < 4320.0:
			var k := {"relief": "relief", "settled": "settled", "raid": "raided", "famine": "hungry"}.get(str(n.kind), "") as String
			if k != "" and not k in out and not (k == "hungry" and "starving" in out):
				out.append(k)
	return out


## How light or heavy the days are: -1 (starving, ruined) .. 1 (rich and full).
static func weight(times: Array) -> float:
	var w := 0.0
	for t: Array in [["starving", -1.0], ["hungry", -0.35], ["ruined", -0.7], ["poor", -0.3], ["raided", -0.3], ["rich", 0.4], ["plenty", 0.25], ["relief", 0.15]]:
		if t[0] in times:
			w += float(t[1])
	return clampf(w, -1.0, 1.0)


## The same as plain facts for the AI: only what is out of the ordinary.
static func note(times: Array, days: float, goods: Dictionary) -> String:
	var out := ""
	if "starving" in times:
		out += " There is hardly any food left here; people go hungry."
	elif "hungry" in times:
		out += " Food is short here (about %d days left)." % int(days)
	elif "plenty" in times:
		out += " The stores are full of food."
	if "ruined" in times:
		out += " The island is ruined: hardly anybody has coins, wages are not paid in full."
	elif "poor" in times:
		out += " The island is poor just now and wages are low."
	elif "rich" in times:
		out += " The island does well; wages are good, and the World Government takes its share in tax."
	if "relief" in times:
		out += " The World Government sent coins to help."
	if "raided" in times:
		out += " Pirates raided the island a few days ago."
	if "settled" in times:
		out += " Nobody lived here until lately: you and the others came to start again."
	var short: Array = goods.keys().filter(func(g: String) -> bool: return "short_" + g in times)
	if not short.is_empty():
		out += " %s is scarce and dear here." % " and ".join(short.map(func(g: String) -> String: return str(goods[g].name))).capitalize()
	return out
