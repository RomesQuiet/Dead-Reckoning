extends RefCounted
## Word travels (the information rule: nobody knows what nobody told them). The player's deeds start on the
## island where they happened and reach the other islands at ship speed (data/world.json "word_km_per_day").
## Rules: csharp/Sim/Word.cs (via src/bridge/WordBridge.cs). The player saves the deeds; world_gen.gd keeps
## what each island knows (known_at) fresh. Everything that reacts to the player's name uses that, never totals.

static var _cs: RefCounted


static func _bridge() -> RefCounted:
	if _cs == null:
		_cs = load("res://src/bridge/WordBridge.cs").new()
	return _cs


static func empty() -> Dictionary:
	return {"settled": known_empty(), "deeds": []}


static func known_empty() -> Dictionary:
	return {"rep": {}, "bounty": {}, "members": []}


## A deed done at `where` (island NAME, "" at sea) and `pos`, at game minute `minutes`.
static func deed(faction: String, rep: float, bounty: float, joined: String, where: String, pos: Vector3, minutes: float) -> Dictionary:
	return {"faction": faction, "rep": rep, "bounty": bounty, "joined": joined, "island": where, "x": pos.x, "z": pos.z, "minutes": minutes}


## Settles what every island has heard (in place) and returns {island name: {rep, bounty, members}}.
static func update(word: Dictionary, islands: Array, now: float, km_per_day: float) -> Dictionary:
	return _bridge().Update(word, islands, now, km_per_day)


## A saved word dictionary, checked (save files can be edited): anything malformed is dropped.
static func from_save(v: Variant) -> Dictionary:
	var w := empty()
	if not v is Dictionary:
		return w
	var s: Variant = v.get("settled")
	if s is Dictionary:
		for part: String in ["rep", "bounty"]:
			if s.get(part) is Dictionary:
				for f: Variant in s[part]:
					if f is String and (s[part][f] is float or s[part][f] is int):
						w.settled[part][f] = float(s[part][f])
		if s.get("members") is Array:
			for f: Variant in s.members:
				if f is String:
					w.settled.members.append(f)
	if v.get("deeds") is Array:
		for d: Variant in v.deeds:
			if d is Dictionary and d.get("faction") is String and d.get("joined") is String and d.get("island") is String \
					and [d.get("rep"), d.get("bounty"), d.get("x"), d.get("z"), d.get("minutes")].all(func(n: Variant) -> bool: return n is float or n is int):
				w.deeds.append(deed(d.faction, d.rep, d.bounty, d.joined, d.island, Vector3(d.x, 0, d.z), d.minutes))
	return w
