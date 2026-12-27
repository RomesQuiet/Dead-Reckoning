extends RefCounted
## Talking someone into doing something for you (developer, 2026-12-13: "NPCs may do anything the player can do if
## convinced; some things are just impossible: ask a timid guy to kill his neighbour... but offer great prizes and
## there it is; the personality of the NPC changes its reaction").
##
## Pure rules: the game (src/view/deeds.gd) gathers the facts, judge() says yes, no, "for this much", or never.
## The AI never decides this: at most it tells the game WHICH deed, WHO and HOW MUCH you offered (spec §2 guardrail).
##
## What weighs in:
##   + how much they like you (loyal people weigh it more), + what you offer next to what they own (greedy and
##   ambitious people weigh it more), + a grudge against the one you name, + a hot temper for violent deeds;
##   - conscience (kindness, honesty, faith) x how dark the deed is, - fear (timid people, a strong target),
##   - a friend or family as the target, - dark deeds at night for the superstitious.
## Some asks are never taken, at any price: hurting their own family, a killing by the very kind or the devout
## (unless they hate the target), anything from someone who hates you.

const Traits := preload("res://src/sim/traits.gd")

## moral: how dark (0..1); danger: how risky (0..1); violent: needs a temper; base: reluctance before anything else
const DEEDS := {
	"crew": {"moral": 0.0, "danger": 0.3, "violent": false, "base": 0.3},  ## sign on with you for good (2026-12-27)
	"follow": {"moral": 0.0, "danger": 0.15, "violent": false, "base": 0.15},
	"attack": {"moral": 0.35, "danger": 0.5, "violent": true, "base": 0.3},
	"rob": {"moral": 0.55, "danger": 0.35, "violent": true, "base": 0.3},
	"kill": {"moral": 1.0, "danger": 0.6, "violent": true, "base": 0.45},
	"steal": {"moral": 0.45, "danger": 0.2, "violent": false, "base": 0.25},
	"sail": {"moral": 0.0, "danger": 0.35, "violent": false, "base": 0.25},
	"apologise": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.1},
	"threaten": {"moral": 0.2, "danger": 0.35, "violent": true, "base": 0.2},
	"praise": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.1},  ## Q7: speak well of you to someone
	"fetch": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.15},  ## Q7: bring someone to you
	"betray": {"moral": 0.6, "danger": 0.6, "violent": false, "base": 0.45},  ## Q7: walk out on their own faction
}
const TARGETED := ["attack", "rob", "kill", "steal", "apologise", "threaten", "praise", "fetch"]  ## they need to be told who
const HARMFUL := ["attack", "rob", "kill", "steal", "threaten"]  ## never against family; a grudge helps
const PRICE_CAP := 400.0  ## a price over this many times their purse = no price will do
const HATES_YOU := -40.0


## ask = {deed, offer (coins), purse (what they own), like (their opinion of you), target_like (their opinion of the
## target; 40 = family), family (the target is family), strength (target power / their power), night, storm}.
## Returns {ok: bool, never: bool, score: float, price: int (coins that would do it; -1 = none), why: String}.
static func judge(traits: Dictionary, ask: Dictionary) -> Dictionary:
	var deed: String = ask.deed
	var d: Dictionary = DEEDS[deed]
	var like := float(ask.get("like", 0.0))
	var target_like := float(ask.get("target_like", 0.0))
	var family := bool(ask.get("family", false))
	var dark := deed in ["rob", "kill", "steal"]
	# never, at any price
	if like <= HATES_YOU:
		return _no(true, "hates_you")
	if deed in HARMFUL and family:
		return _no(true, "family")
	if deed == "kill" and target_like > -20.0 and (Traits.of(traits, "kindness") >= 0.85 or Traits.of(traits, "faith") >= 0.85):
		return _no(true, "conscience")
	var score := -float(d.base)
	score += clampf(like / 50.0, -1.0, 1.0) * (0.4 + 0.5 * Traits.of(traits, "loyalty")) * (1.0 - 0.4 * Traits.of(traits, "ambition"))
	if deed in HARMFUL:
		score += clampf(-target_like / 50.0, -1.0, 1.0) * 0.6  # a grudge helps, a friend hinders
	var conscience := 0.25 + 1.1 * Traits.of(traits, "kindness") + 0.35 * Traits.of(traits, "honesty") + 0.5 * Traits.of(traits, "faith")
	score -= float(d.moral) * conscience
	var fear := (1.0 - Traits.of(traits, "bravery")) * clampf(float(ask.get("strength", 1.0)), 0.3, 3.0)
	score -= float(d.danger) * fear * 0.9
	if bool(d.violent):
		score += 0.45 * Traits.of(traits, "aggression") + 0.15 * (1.0 - Traits.of(traits, "patience"))
	if dark and (bool(ask.get("night", false)) or bool(ask.get("storm", false))):
		score -= 0.35 * Traits.of(traits, "superstition")
	var appeal_k := 0.25 + 0.8 * Traits.of(traits, "greed") + 0.35 * Traits.of(traits, "ambition")
	var scale := maxf(float(ask.get("purse", 0.0)), 600.0)
	score += log(1.0 + float(ask.get("offer", 0.0)) / scale) * appeal_k
	# what it would take: solve log(1 + price / scale) * k = what's missing (the sly ask for more)
	var missing := -score + log(1.0 + float(ask.get("offer", 0.0)) / scale) * appeal_k
	var price := 0
	if missing > 0.0:
		var p := (exp(missing / appeal_k) - 1.0) * scale * (1.0 + 0.5 * Traits.of(traits, "cunning"))
		price = -1 if p > PRICE_CAP * scale else int(ceilf(p / 10.0) * 10.0)
	if score > 0.0:
		return {"ok": true, "never": false, "score": score, "price": 0, "why": ""}
	var why := "conscience" if float(d.moral) * conscience > 0.6 else ("fear" if float(d.danger) * fear > 0.4 else "not_enough")
	return {"ok": false, "never": price < 0, "score": score, "price": price, "why": why}


## A hired hand who was SEEN is questioned: do they give your name? Loyal, brave, sly and fond people hold their
## tongue; honest ones don't.
static func talks(traits: Dictionary, like: float) -> bool:
	var holds := 0.45 * Traits.of(traits, "loyalty") + 0.25 * Traits.of(traits, "bravery") + 0.2 * Traits.of(traits, "cunning") \
		+ 0.3 * clampf(like / 50.0, -1.0, 1.0) - 0.25 * Traits.of(traits, "honesty")
	return holds < 0.35


## Does the one being robbed feel the hand in their pocket? A sly thief is hard to feel, more so in the dark.
static func noticed(thief: Dictionary, victim: Dictionary, night: bool) -> bool:
	return Traits.of(victim, "cunning") + 0.3 * Traits.of(victim, "energy") > Traits.of(thief, "cunning") + 0.3 + (0.3 if night else 0.0)


static func _no(never: bool, why: String) -> Dictionary:
	return {"ok": false, "never": never, "score": -9.0, "price": -1, "why": why}
