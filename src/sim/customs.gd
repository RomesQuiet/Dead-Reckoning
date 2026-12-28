extends RefCounted
## What sets the people of one island apart (2026-12-27, developer: "uniqueness and diversity of the world"): people used to dress and
## talk the same from the snow to the desert. Each island has its own greeting, oath, saying, dish, colours, the one thing most of
## them wear, what they like to do of an evening and a feast every so many days. Pure, from the island's own seed, culture, land and
## history: old worlds have them too, and no other dice move. Words: data/customs.json.

const Data := preload("res://src/sim/data.gd")
const Places := preload("res://src/sim/places.gd")
const EVERY := [7, 9, 11]  ## days from one feast to the next
const FROM := 15.0  ## the hours of a feast
const TO := 23.0

static var _made := {}  ## [seed, island name] -> its ways


static func cfg() -> Dictionary:
	return Data.shared("res://data/customs.json")


static func of(seed: int, isl: Dictionary) -> Dictionary:
	var key := [seed, str(isl.get("name", ""))]
	if _made.has(key):
		return _made[key]
	var c := cfg()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, int(isl.get("seed", 0)), str(isl.get("name", "")), "ways"])
	var pick := func(list: Array) -> Variant: return list[rng.randi() % list.size()]
	var culture := str(isl.get("culture", "harbour"))
	if not c.cultures.has(culture):
		culture = "harbour"
	var k: Dictionary = c.cultures[culture]
	var tale := Places.history(isl, seed)
	var token: Dictionary = pick.call(c.tokens.filter(func(t: Dictionary) -> bool: return not culture in t.get("not", [])))
	var dye: String = pick.call(token.dyes)
	var feast: Array = pick.call(c.feasts[tale])
	var every: int = pick.call(EVERY)
	var out := {"culture": culture, "history": tale, "greet": pick.call(k.greet), "bye": pick.call(k.bye), "oath": pick.call(k.oath), "saying": pick.call(c.sayings[tale]), "boast": c.boasts[tale],
		"dish": pick.call(c.dishes.get(str(isl.get("biome", "")), []) + c.dishes._), "dyes": pick.call(k.dyes), "fond": k.fond,
		"token": {"piece": token.piece, "dye": dye, "say": str(token.say).replace("{dye}", c.dye_words[dye])}, "why": pick.call(c.why),
		"feast": {"name": feast[0], "why": feast[1], "every": every, "first": rng.randi() % every}, "island": str(isl.get("name", ""))}
	_made[key] = out
	return out


## Days until their feast (0 = today).
static func days_to(ways: Dictionary, day: int) -> int:
	return posmod(int(ways.feast.first) - day, int(ways.feast.every))


static func feasting(ways: Dictionary, minutes: float) -> bool:
	var hour := fmod(minutes, 1440.0) / 60.0
	return days_to(ways, int(minutes / 1440.0)) == 0 and hour >= FROM and hour < TO


static func fill(text: String, ways: Dictionary, day := 0) -> String:
	var feast: String = ways.feast.name
	var left := days_to(ways, day)
	var v := {"greet": ways.greet, "bye": ways.bye, "oath": ways.oath, "saying": ways.saying, "boast": ways.boast, "dish": ways.dish, "dish_c": str(ways.dish).left(1).to_upper() + str(ways.dish).substr(1), "island": ways.island,
		"token": ways.token.say, "why": ways.why, "feast_a": feast, "feast_a_c": feast.left(1).to_upper() + feast.substr(1), "feast_why": ways.feast.why,
		"when": "It's today! Come to the square before dark." if left == 0 else ("It's tomorrow." if left == 1 else "The next one is in %d days." % left)}
	for k: String in v:
		text = text.replace("{%s}" % k, str(v[k]))
	return text


## A line of theirs for this moment ("" = say what anybody says). roll, which: 0..1.
static func line(ways: Dictionary, kind: String, minutes: float, roll: float, which: float) -> String:
	var l: Dictionary = cfg().lines
	var feast := feasting(ways, minutes) or (days_to(ways, int(minutes / 1440.0)) == 0 and fmod(minutes, 1440.0) > 420.0)
	var pool: String = "bark" if kind.begins_with("bark_") and not kind.ends_with("trouble") else kind
	if feast and l.has(pool + "_feast"):
		pool += "_feast"
		roll *= 0.45  # (they talk of little else)
	if not l.has(pool) or roll > {"farewell": 0.35, "friend": 0.3}.get(pool, 0.26):
		return ""
	var some: Array = l[pool]
	return fill(some[mini(int(which * some.size()), some.size() - 1)], ways, int(minutes / 1440.0))


## Did you greet them their way? 1 = yes, -1 = another island's way, 0 = neither.
static func greets(text: String, ways: Dictionary) -> int:
	var said := text.to_lower().strip_edges()
	if said.begins_with(str(ways.greet).to_lower()):
		return 1
	for c: String in cfg().cultures:
		for g: String in cfg().cultures[c].greet:
			if said.begins_with(g.to_lower()):
				return -1
	return 0


## For the AI: true things about how people live here.
static func ai_note(ways: Dictionary, minutes: float) -> String:
	return fill(" Ways of your island: people greet each other with \"{greet}\", swear \"{oath}\", wear {token}, eat {dish}, say \"{saying}\", and keep a feast, {feast_a} ({feast_why}). {when} Say the greeting only when you meet, the oath or the saying once in a talk at most: mostly just talk.", ways, int(minutes / 1440.0))
