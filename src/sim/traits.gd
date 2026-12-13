extends RefCounted
## Personality traits (0..1 each). The first four have been there from the start; the last four (2026-11-30)
## each change something you can SEE, and you learn them by seeing it (character.gd learn()):
##   greed    - greedy traders charge more, greedy bosses pay less, greedy people won't lend; a greedy soldier
##              takes a smaller "fee" to make your bounty go away
##   honesty  - liars never pay their debts back (so people come to you about them) and won't pay when asked
##   loyalty  - loyal crewmates put up with more before they walk off
##   pride    - insults hurt proud people more (and barely touch humble ones); proud people take up a fight
## Missing traits (hand-made characters' older data) count as the middle, 0.5, so nothing changes for them.

const ALL := ["bravery", "aggression", "kindness", "curiosity", "greed", "honesty", "loyalty", "pride"]
## (2026-12-13) eight more, worked out from the person's name + role (data/traits.json): no random draw, so every
## old world and save gets them and nothing else in the world changes. complete() adds them to a traits dictionary.
const EXTRA := ["faith", "cunning", "patience", "humor", "superstition", "ambition", "energy", "sociability"]
const Data := preload("res://src/sim/data.gd")
static var _data: Dictionary = {}
const GREEDY := 0.65


static func extra_data() -> Dictionary:
	if _data.is_empty():
		_data = Data.load_json("res://data/traits.json").extra
	return _data


## Adds any missing EXTRA trait, the same every time for the same person (`who` = their name, `role` their job).
static func complete(traits: Dictionary, who: String, role: String) -> Dictionary:
	for t: String in EXTRA:
		if traits.has(t):
			continue
		var span: Array = extra_data()[t].roles.get(role, [0.0, 1.0])
		var roll := float(posmod(hash([who, t]), 10007)) / 10006.0
		traits[t] = snappedf(lerpf(float(span[0]), float(span[1]), roll), 0.01)
	return traits


## Words for the extra traits that stand out (high or low), for the AI's persona: "devout, sly, restless".
static func describe_extra(traits: Dictionary) -> String:
	var words: Array = []
	for t: String in EXTRA:
		if not traits.has(t):
			continue
		var v := of(traits, t)
		if v >= 0.7:
			words.append(extra_data()[t].high)
		elif v <= 0.25:
			words.append(extra_data()[t].low)
	return ", ".join(words)
const GENEROUS := 0.3
const LIAR := 0.35


static func of(traits: Dictionary, name: String) -> float:
	return float(traits.get(name, 0.5))


## What a seller charges, x this (0.8 generous .. 1.2 greedy).
static func price_factor(traits: Dictionary) -> float:
	return 0.8 + 0.4 * of(traits, "greed")


## What a boss pays, x this (1.2 generous .. 0.8 greedy).
static func pay_factor(traits: Dictionary) -> float:
	return 1.2 - 0.4 * of(traits, "greed")


static func lends(traits: Dictionary) -> bool:
	return of(traits, "greed") < 0.7


static func pays_debts(traits: Dictionary) -> bool:
	return of(traits, "honesty") >= LIAR


## A crewmate walks off once their opinion of you drops below this (loyal ones forgive more).
static func crew_limit(traits: Dictionary) -> float:
	return -40.0 * of(traits, "loyalty")


## Insults weigh this much more (proud) or less (humble) in their memory.
static func insult_scale(traits: Dictionary) -> float:
	return 0.5 + of(traits, "pride")


## What you'd notice about them from how they deal (a label fact), or "".
static func deal_fact(traits: Dictionary) -> String:
	var g := of(traits, "greed")
	return "greedy" if g >= GREEDY else ("generous" if g <= GENEROUS else "")


## Words for the AI's persona ("kind, calm, careful, greedy, proud").
static func describe(traits: Dictionary) -> String:
	var words: Array = []
	words.append("kind" if of(traits, "kindness") > 0.6 else ("cold" if of(traits, "kindness") < 0.3 else "fair"))
	words.append("hot-tempered" if of(traits, "aggression") > 0.6 else "calm")
	words.append("brave" if of(traits, "bravery") > 0.6 else ("timid" if of(traits, "bravery") < 0.3 else "careful"))
	if of(traits, "curiosity") > 0.6:
		words.append("curious")
	if traits.has("greed"):
		words.append("greedy" if of(traits, "greed") >= GREEDY else ("generous" if of(traits, "greed") <= GENEROUS else "careful with money"))
		words.append("honest" if of(traits, "honesty") >= 0.65 else ("a liar" if of(traits, "honesty") < LIAR else "mostly honest"))
		if of(traits, "loyalty") >= 0.7:
			words.append("loyal")
		words.append("proud" if of(traits, "pride") >= 0.65 else ("humble" if of(traits, "pride") <= 0.3 else "not vain"))
	return ", ".join(words)
