extends RefCounted
## Why a fight starts (developer, 2026-12-26: "review combat on land and on sea, specially the reasons why they start").
## Nobody attacks because they are "hostile": somebody wants something or has something against you, says so, and waits for an
## answer. Pure: the game says what they can SEE or have HEARD (information rule: never your real strength or your purse),
## this says why, what would settle it, and how long they wait. Words and seconds: data/quarrels.json.

const Data := preload("res://src/sim/data.gd")
const LAND := {"heard_theft": "word", "hit_me": "beat", "beat_me_up": "beat", "robbed": "rob", "robbed_me": "rob", "stole": "rob", "shook_me_down": "rob", "cheat": "rob", "saw_me_kill": "kill", "saw_crime": "kill", "killed": "kill", "murder": "kill",
	"insult": "insult", "threatened": "threat", "hired_against": "threat", "wronged_": "rob", "heard_": "word", "defeated_": "beat", "let_me_down": "trouble"}


static func cfg() -> Dictionary:
	return Data.shared("res://data/quarrels.json")


## A ship you meet. f: kind (pirate | marine), nature, guns, your_guns, load (units in your hold: a laden ship rides low), their_waters,
## flag (you fly your own), marine (you wear the uniform), enemy (you serve who they fight), price (the bounty known here), corsair,
## outlaw (known to sail as a pirate), shot (you fired on them), toll (coins they would ask).
## {} = they let you pass; else {why, grace, terms: [[id, coins]]}.
static func sea(f: Dictionary) -> Dictionary:
	if f.get("shot", false):
		return _sea("shot", [])
	var stronger: bool = float(f.get("guns", 0)) * 1.5 >= float(f.get("your_guns", 0))
	if f.kind == "marine":
		if f.get("corsair", false) or f.get("marine", false):
			return {}
		if float(f.get("price", 0.0)) >= float(f.get("least", 1.0)) or (f.get("outlaw", false) and float(f.get("price", 0.0)) > 0.0):
			return _sea("wanted", [["fine", int(f.price)]])
		return {}
	var toll := int(f.get("toll", 500))
	if f.get("marine", false) and f.nature != "adventurer":
		return _sea("marine", [])
	if f.get("enemy", false) and stronger:
		return _sea("war", [])
	match str(f.nature):
		"cruel":  # a bully: only what cannot hit back
			if stronger:
				return _sea("prey", [])
		"greedy":  # there must be something in it for them, and no great risk
			if int(f.get("load", 0)) > 0 and stronger:
				return _sea("cargo", [["cargo", 0], ["toll", toll]])
		"conqueror":
			if f.get("flag", false):
				return _sea("flag", [["strike", 0], ["toll", toll]])
			if f.get("their_waters", false):
				return _sea("waters", [["toll", toll], ["turn", 0]])
	return {}  # the honourable and the free spirits don't start it


static func _sea(why: String, terms: Array) -> Dictionary:
	return {"why": why, "grace": float(cfg().sea[why].grace), "terms": terms}


## What somebody ashore has against you, from their own memories (the weightiest) or what they have heard.
static func land(entries: Array, wanted: bool, enemy: bool, faded := Callable()) -> String:
	if wanted:
		return "arrest"
	var worst := {}
	var least := -0.5
	for e: Dictionary in entries:
		var w: float = faded.call(e) if faded.is_valid() else float(e.weight)
		if e.about == "player" and w < least:
			least = w
			worst = e
	if worst.is_empty():
		return "side" if enemy else "word"
	for k: String in LAND:
		if str(worst.event).begins_with(k) or str(worst.event).ends_with(k):
			return LAND[k]
	return "trouble"


## Would "I'm sorry" do? By who they are and how bad it was (opinion: -50 = hates you).
static func forgives(traits: Dictionary, opinion: float) -> bool:
	return float(traits.get("kindness", 0.5)) * 0.5 + float(traits.get("patience", 0.5)) * 0.35 - float(traits.get("pride", 0.5)) * 0.3 + (opinion + 30.0) / 60.0 > 0.12


## Do they stop when you give in? The cruel often don't, and nobody lets a killer go.
static func accepts(why: String, nature: String, traits: Dictionary, key: String) -> bool:
	if why == "kill":
		return float(traits.get("kindness", 0.5)) > 0.75
	if nature == "cruel":
		return posmod(hash(key), 100) < 45
	return true


## Seconds they wait for an answer: the hot-headed less, the patient more.
static func grace(why: String, traits: Dictionary) -> float:
	return float(cfg().land[why].grace) * clampf(0.6 + 0.8 * float(traits.get("patience", 0.5)), 0.6, 1.4)
