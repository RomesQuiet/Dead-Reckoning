extends RefCounted
## Quest chains grown from the simulation (2026-12-16, developer: "chains should be procedurally generated, like the
## buildings, and according to the simulation"). Pure: the view gathers FACTS about a person's world, this picks a
## MOTIVE the facts allow and grows its steps (a seeded grammar, as facade.gd grows a house): the same person and the
## same world always give the same chain; a different world, a different one.
##
## facts = {giver, home, near: [island names], crews: {island: [{id, name}]},
##          kin?: {name, rel, island}       a relative who lives on another island
##          lost?: {good, from}             this island's news: the <good> ship from <from> never came (pirates)
##          short?: {good, cheap}           this island pays dear for <good>; <cheap> sells it cheap
##          spot?/camp?/dead?: {place, dir, x, z, who?, crew?, crew_id?}   somewhere on their island they know (land.gd)}
## words = data/chains.json "grammar" (titles, offers, step lines, findings per motive).
## Returns {motive, title, offer, steps: [{kind, text, after?, days, island?, crew_id?, crew?, good?, to?}], reward}
## or {} if the facts allow nothing.

static func make(facts: Dictionary, seed: int, words: Dictionary) -> Dictionary:
	var motives: Array = []
	if facts.has("kin"):
		motives.append("kin")
	if facts.has("lost") and _crew_near(facts, facts.lost.from) != {}:
		motives.append("lost")
	if facts.has("short"):
		motives.append("short")
	if not _all_crews(facts).is_empty() and not facts.near.is_empty():
		motives.append("wolves")
	if facts.has("spot"):  # the land they know (ADR-013): each place is really there
		motives.append("keepsake")
	if facts.has("camp"):
		motives.append_array(["lights", "lights"])
	if facts.has("dead"):
		motives.append_array(["mourn", "mourn", "mourn"])
	if motives.is_empty():
		return {}
	var motive: String = motives[posmod(hash([seed, "motive"]), motives.size())]
	var v := {"giver": facts.giver, "home": facts.home}
	var steps: Array = []
	match motive:
		"kin":  # a relative abroad has gone quiet: go and see; what you find depends on their island
			v.merge({"kin": facts.kin.name, "rel": String(facts.kin.rel).capitalize(), "rel_low": String(facts.kin.rel).to_lower(), "island": facts.kin.island})
			steps.append(_step(words, motive, "visit", seed, v, {"island": facts.kin.island, "days": 6}))
			var crew := _crew_near(facts, facts.kin.island)
			if crew != {} and posmod(hash([seed, "trouble"]), 3) != 0:
				v.merge({"crew": crew.name})
				steps[-1].after = _pick(words, motive, "found_crew", seed, v)
				steps.append(_step(words, motive, "crew", seed, v, {"crew_id": crew.id, "crew": crew.name, "days": 14}))
			elif facts.has("short_there"):
				v.merge({"good": facts.short_there})
				steps[-1].after = _pick(words, motive, "found_short", seed, v)
				steps.append(_step(words, motive, "delivery", seed, v, {"good": facts.short_there, "to": facts.kin.island, "days": 8}))
			else:
				steps[-1].after = _pick(words, motive, "found_well", seed, v)
		"lost":  # the island's cargo was taken at sea: find out where, take it back from the crew, bring goods home
			var crew := _crew_near(facts, facts.lost.from)
			v.merge({"good": facts.lost.good, "island": facts.lost.from, "crew": crew.name})
			steps.append(_step(words, motive, "visit", seed, v, {"island": facts.lost.from, "days": 6, "after": _pick(words, motive, "found_crew", seed, v)}))
			steps.append(_step(words, motive, "crew", seed, v, {"crew_id": crew.id, "crew": crew.name, "days": 14}))
			if posmod(hash([seed, "cargo"]), 2) == 0:
				steps.append(_step(words, motive, "delivery", seed, v, {"good": facts.lost.good, "to": facts.home, "days": 8}))
		"short":  # this island is short of a good: fetch it from where it's cheap, past whoever watches that coast
			v.merge({"good": facts.short.good, "island": facts.short.cheap})
			var crew := _crew_near(facts, facts.short.cheap)
			if crew != {} and posmod(hash([seed, "guarded"]), 2) == 0:
				v.merge({"crew": crew.name})
				steps.append(_step(words, motive, "crew", seed, v, {"crew_id": crew.id, "crew": crew.name, "days": 14}))
			steps.append(_step(words, motive, "delivery", seed, v, {"good": facts.short.good, "to": facts.home, "days": 10}))
		"keepsake", "mourn", "lights":  # a walk to a place on their own island, and what is there
			var at: Dictionary = {"keepsake": facts.get("spot"), "mourn": facts.get("dead"), "lights": facts.get("camp")}[motive]
			v.merge({"place": at.place, "dir": at.get("dir", ""), "dead": at.get("who", ""), "crew": at.get("crew", "")})
			steps.append(_step(words, motive, "place", seed, v, {"x": at.x, "z": at.z, "place": at.place, "days": 3, "after": _pick(words, motive, "found_here", seed, v)}))
			if motive == "lights" or motive == "mourn" and at.has("crew_id"):
				steps.append(_step(words, motive, "crew", seed, v, {"crew_id": at.crew_id, "crew": at.crew, "days": 14}))
		"wolves":  # a crew preys on this island's boats: learn where they lie up, then beat them
			var all := _all_crews(facts)  # (any crew on the notices of their island or the ones near: each person names their own)
			var crew: Dictionary = all[posmod(hash([seed, "crew"]), all.size())]
			var hide: String = facts.near[posmod(hash([seed, "hide"]), facts.near.size())]
			v.merge({"crew": crew.name, "island": hide})
			steps.append(_step(words, motive, "visit", seed, v, {"island": hide, "days": 6, "after": _pick(words, motive, "found_crew", seed, v)}))
			steps.append(_step(words, motive, "crew", seed, v, {"crew_id": crew.id, "crew": crew.name, "days": 14}))
	steps.append(_step(words, motive, "return", seed, v, {}))
	var fights := steps.filter(func(s: Dictionary) -> bool: return s.kind == "crew").size()
	return {"motive": motive, "title": _pick(words, motive, "title", seed, v), "offer": _pick(words, motive, "offer", seed, v),
		"steps": steps, "reward": 500 + 450 * (steps.size() - 1) + 1200 * fights - (300 if motive in ["keepsake", "mourn"] else 0)}


## The first crew on `island`'s notices, else on the home island's, else {}.
static func _crew_near(facts: Dictionary, island: String) -> Dictionary:
	for isl: String in [island, facts.home]:
		var list: Array = facts.crews.get(isl, [])
		if not list.is_empty():
			return list[0]
	return {}


static func _step(words: Dictionary, motive: String, kind: String, seed: int, v: Dictionary, extra: Dictionary) -> Dictionary:
	var s := {"kind": kind, "text": _pick(words, motive, kind, seed, v)}
	s.merge(extra, true)
	return s


## One phrasing from the grammar (the motive's own list, else the shared one), filled in, chosen by the seed.
static func _pick(words: Dictionary, motive: String, part: String, seed: int, v: Dictionary) -> String:
	var pool: Array = words.get(motive, {}).get(part, words.get("any", {}).get(part, ["..."]))
	var text: String = pool[posmod(hash([seed, part]), pool.size())]
	for k: String in v:
		text = text.replace("{%s}" % k, str(v[k]))
	return text


## Every crew on the notices of the home island and the islands near it (no repeats).
static func _all_crews(facts: Dictionary) -> Array:
	var out: Array = []
	for isl: String in [facts.home] + facts.near:
		for c: Dictionary in facts.crews.get(isl, []):
			if not out.any(func(o: Dictionary) -> bool: return int(o.id) == int(c.id)):
				out.append(c)
	return out
