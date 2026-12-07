extends RefCounted
## ADR-007, pure rules: the player's name, their own flag's design (from the parts in flags.gd) and the nickname
## made from that flag and a deed (words: data/nicknames.json).

const Flags := preload("res://src/sim/flags.gd")
const Data := preload("res://src/sim/data.gd")
const MAX_NAME := 10
const DEFAULT := "Sailor"
## The colours you can pick: one per colour name in flags.gd, so "red flag" means one thing.
const COLOURS := ["#151515", "#f2f2f2", "#8b1a1a", "#c9a227", "#1d3f8a", "#1d6b3a", "#6a2a7a", "#e67e22", "#16a085", "#7f8c8d"]


## A usable name: letters (accents too), spaces, ' and -, at most MAX_NAME; DEFAULT when nothing is left.
static func clean(v: Variant) -> String:
	var out := ""
	var letters := false
	for c: String in (v if v is String else "").strip_edges():
		var letter := c.to_upper() != c.to_lower()
		letters = letters or letter
		if letter or c in [" ", "'", "-"]:
			out += c
	out = out.left(MAX_NAME).strip_edges()
	return out if letters and out != "" else DEFAULT


## A checked flag design in the shape flags.gd paints; {} if `v` isn't one.
static func flag(v: Variant) -> Dictionary:
	if not v is Dictionary or not v.get("pattern") in Flags.PATTERNS or not v.get("emblem") in Flags.EMBLEMS:
		return {}
	var c: Variant = v.get("colors")
	if not c is Array or c.size() != 3 or not c.all(func(x: Variant) -> bool: return x is String and x in COLOURS):
		return {}
	var mark := "#f2f2f2" if Color(c[0]).get_luminance() < 0.5 else "#151515"
	return {"key": "player", "kind": "crew", "pattern": v.pattern, "colors": c.duplicate(), "emblem": v.emblem, "mark": mark}


static func random_flag() -> Dictionary:
	return flag({"pattern": Flags.PATTERNS.pick_random(), "emblem": Flags.EMBLEMS.pick_random(),
		"colors": [COLOURS.pick_random(), COLOURS.pick_random(), COLOURS.pick_random()]})


## "Red Reaper": a word from the flag (its main colour or its emblem) and one for the deed ("rob", "sink", "beat").
static func nickname(design: Dictionary, kind: String, seed_value: int) -> String:
	var words: Dictionary = Data.load_json("res://data/nicknames.json")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var first: Array = [String(Flags.COLOR_NAMES.get(design.colors[0], "black")).capitalize()]
	if words.emblems.has(design.emblem):
		first.append(String(words.emblems[design.emblem]))
	var deeds: Array = words.deeds.get(kind, words.deeds.rob)
	return "%s %s" % [first[rng.randi() % first.size()], deeds[rng.randi() % deeds.size()]]
