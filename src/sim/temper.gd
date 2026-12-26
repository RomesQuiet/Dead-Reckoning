extends RefCounted
## One temperament for everybody (2026-12-26, developer: "people's personalities aren't understandable, it looks like they
## react the same"). They have sixteen traits; what YOU can tell about somebody is one thing: hot-headed, timid, kind,
## greedy, proud, merry, nosy, gloomy, devout or calm: whichever stands out most. It decides what they say, how they stand
## and what they do when something happens in front of them (src/view/happenings.gd). Data: data/tempers.json. Pure.

const Data := preload("res://src/sim/data.gd")
const Traits := preload("res://src/sim/traits.gd")

static var _all: Dictionary = {}


static func all() -> Dictionary:
	if _all.is_empty():
		_all = Data.load_json("res://data/tempers.json").tempers
	return _all


## The temperament that stands out most in these traits (always the same for the same person).
static func of(traits: Dictionary) -> String:
	var best := "calm"
	var most := -INF
	for id: String in all():
		for f: Array in all()[id].from:
			var v := Traits.of(traits, f[0])
			var out := (v - 0.5 if int(f[1]) == 1 else 0.5 - v) * float(f[2])
			if out > most:
				most = out
				best = id
	return best


static func word(id: String) -> String:
	return str(all().get(id, {}).get("word", ""))


## [what the body does, where they go] when `event` happens in front of them.
static func reaction(id: String, event: String) -> Array:
	var r: Dictionary = all().get(id, {}).get("react", {})
	return r.get(event, r.get("_", ["", "stay"]))
