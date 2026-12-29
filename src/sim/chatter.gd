extends RefCounted
## What people say, from a big pool (data/lines.json), so they stop repeating each other. A line is a string, or
## {"t": text, "role": "...", "trait": "kindness" (high), "low": "kindness", "time": "night", "weather": "rain", "times": "poor" (src/sim/times.gd)}: it fits
## only people it describes. Lines that fit YOU in particular come up more; recently heard lines are left out.

const MEMORY := 80  ## how many of the last lines anyone said are not said again
const SPECIFIC := 3  ## a line written for this job / trait / hour / weather counts this many times
const HARD := 9  ## ...one about how things stand on their island just now, this many
const OWN := 14  ## ...and one that only somebody of their temperament would say this many: that is how you tell people apart

static var _recent: Array = []


## ctx = {"role", "traits": {}, "time", "weather"}. `roll` is 0..1. "" if nothing fits.
static func pick(lines: Array, ctx: Dictionary, roll: float, recent: Array = _recent) -> String:
	var fresh: Array = []
	var all: Array = []
	for line: Variant in lines:
		var d: Dictionary = line if line is Dictionary else {"t": line}
		if not fits(d, ctx):
			continue
		for i in (HARD if d.has("times") else OWN if d.has("temper") else (SPECIFIC if d.size() > 1 else 1)):
			all.append(d.t)
			if not d.t in recent:
				fresh.append(d.t)
	if all.is_empty():
		return ""
	var pool := fresh
	if pool.is_empty():  # everything was heard lately: the one heard longest ago
		pool = [all[0]]
		for t: String in all:
			if recent.rfind(t) < recent.rfind(pool[0]):
				pool = [t]
	var out: String = pool[mini(int(roll * pool.size()), pool.size() - 1)]
	recent.erase(out)
	recent.append(out)
	if recent.size() > MEMORY:
		recent.pop_front()
	return out


static func fits(d: Dictionary, ctx: Dictionary) -> bool:
	if d.has("role") and d.role != ctx.get("role", ""):
		return false
	if d.has("time") and d.time != ctx.get("time", ""):
		return false
	if d.has("temper") and d.temper != ctx.get("temper", ""):
		return false
	if d.has("times") and not d.times in ctx.get("times", []):
		return false
	if d.has("weather") and d.weather != ctx.get("weather", ""):
		return false
	var traits: Dictionary = ctx.get("traits", {})
	if d.has("trait") and float(traits.get(d.trait, 0.5)) < 0.65:
		return false
	if d.has("low") and float(traits.get(d.low, 0.5)) > 0.35:
		return false
	return true
