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
## Some asks no coins will buy: hurting their own family, a killing by the very kind or the devout (unless they hate the
## target), anything for someone they hate. But nobody is out of reach (developer, 2026-12-28): WORDS move them, one way of
## talking a day each (sway()), and what you gained stays, so the hardest take you several days.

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
	# 2026-12-28 (developer: "you should be able to convince any NPC to doing anything")
	"wait": {"moral": 0.0, "danger": 0.0, "violent": false, "base": -0.05, "small": true},
	"go": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.1, "small": true},  ## to a place here, or home
	"show": {"moral": 0.0, "danger": 0.0, "violent": false, "base": 0.08, "small": true},  ## dance, sing, kneel...
	"carry": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.08, "small": true},  ## bring a parcel or a letter of yours to somebody (2026-12-31)
	"tell": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.05, "small": true},  ## carry your words to somebody
	"trail": {"moral": 0.1, "danger": 0.1, "violent": false, "base": 0.15},  ## go after somebody unseen, come back and tell
	"give": {"moral": 0.0, "danger": 0.0, "violent": false, "base": 1.7},  ## half their purse
	"forgive": {"moral": 0.1, "danger": 0.0, "violent": false, "base": 0.3},  ## let go of what you did to them
	"reconcile": {"moral": 0.0, "danger": 0.05, "violent": false, "base": 0.35},  ## make peace with somebody
	"shun": {"moral": 0.3, "danger": 0.1, "violent": false, "base": 0.45},  ## turn against somebody
	"distract": {"moral": 0.1, "danger": 0.15, "violent": false, "base": 0.2},  ## keep somebody talking
	"look_away": {"moral": 0.45, "danger": 0.4, "violent": false, "base": 0.35},  ## see nothing of what you do, for an hour
}
const TARGETED := ["attack", "rob", "kill", "steal", "apologise", "threaten", "praise", "fetch", "reconcile", "shun", "distract", "tell", "trail", "carry"]  ## they need to be told who
const HARMFUL := ["attack", "rob", "kill", "steal", "threaten", "shun"]  ## against family only with a great deal of talking; a grudge helps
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
	# what no coins will buy: only words can bring them there
	var wall := 0.0
	var hard := ""
	if deed == "give":
		hard = "purse"  # (to pay them for their own money makes no sense)
	if like <= HATES_YOU:
		wall += 1.6
		hard = "hates_you"
	if deed in HARMFUL and family:
		wall += 2.2
		hard = "family"
	if deed == "kill" and target_like > -20.0 and (Traits.of(traits, "kindness") >= 0.85 or Traits.of(traits, "faith") >= 0.85):
		wall += 1.2
		hard = "conscience"
	var score := -float(d.base) - wall + float(ask.get("moved", 0.0))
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
	var scale := maxf(float(ask.get("purse", 0.0)), 300.0) if not d.get("small", false) else 120.0  # (nobody asks a week's pay for a song)
	if hard != "":
		return {"ok": score > 0.0, "never": score <= 0.0, "score": score, "price": 0 if score > 0.0 else -1, "why": "" if score > 0.0 else hard}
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


## Ways of talking somebody round, and what each does to this person (about -0.4 .. 0.8 of score). about = {like, charisma, level,
## strength (yours / theirs)}. Everybody has a side to be taken from: the proud by praise, the kind by a plea, the timid by a threat.
const WAYS := ["reason", "flatter", "friend", "pity", "frighten", "lie"]


static func sway(traits: Dictionary, way: String, about: Dictionary) -> float:
	var t := func(k: String) -> float: return Traits.of(traits, k) - 0.5
	var like := clampf(float(about.get("like", 0.0)) / 50.0, -1.0, 1.0)
	var out := 0.0
	match way:
		"reason":
			out = maxf(0.3 + 0.3 * t.call("patience") + 0.3 * t.call("curiosity") - 0.3 * t.call("pride"), 0.25)  # (a good reason always counts for something: nobody is out of reach)
		"flatter":
			out = 0.25 + 0.7 * t.call("pride") + 0.3 * t.call("ambition") - 0.5 * t.call("cunning")
		"friend":
			out = 0.7 * like * (0.5 + Traits.of(traits, "loyalty")) + 0.2 * t.call("kindness")
		"pity":
			out = 0.2 + 0.8 * t.call("kindness") + 0.2 * t.call("faith") - 0.3 * t.call("aggression")
		"frighten":
			out = clampf(0.5 * (float(about.get("strength", 1.0)) - 0.8), -0.4, 0.6) - 0.9 * t.call("bravery")
		"lie":
			out = 0.3 - 0.8 * t.call("cunning") - 0.2 * t.call("honesty")
	return clampf(out + 0.04 * float(about.get("charisma", 0)) + 0.01 * float(about.get("level", 0)), -0.4, 0.8)
