extends RefCounted
## Phase 1.6 D3: quests that come from the simulation, not from a script. Ask someone "Anything I can help
## with?" and they tell you about a real problem they have right now (Living sim + Ledger state):
##   debt   - someone on the island owes them coins (Living debts): get it back.
##   grudge - someone they hate (their OWN memories): beat them up, or kill them if the giver is cruel (Q1).
##   food   - they're hungry, or their island is short of food: bring them something to eat.
##   bully  - a rough type on their island pushes people around and they're not brave: teach them a lesson.
## Q1 (2026-12-14): every ask carries TERMS the giver sets: a time limit, don't kill, don't be seen. The AI picks
## them from `allowed()` (game numbers only: `clean_terms`), `default_terms` without it. Breaking one fails it.
## Pure: a person is anything with id, real_name, role, traits, debts, ate_day, knocked_out (Living.Person works).

const HUNGRY_STOCK := 3.0  ## island food stock (days) under which everyone worries about food
const ROUGH := 0.7  ## aggression that makes someone a bully
const TIMID := 0.55  ## bravery under which you'd ask for help with one
const GRUDGE := -10.0  ## opinion of someone at or below which they want something done about them
const HOURS := [6, 12, 24, 48, 72]  ## time limits a giver may set


## The problem `p` would ask you about, or {} if none. folk = the people of their island (including p).
## {"kind", "giver", "target"?, "amount"?, "wish"?, "text"}.
static func problem(p: Object, folk: Array, region: Dictionary, day: int) -> Dictionary:
	for other: Object in folk:
		if other != p and float(other.debts.get(p.id, 0.0)) >= 1.0:
			return {"kind": "debt", "giver": p.id, "target": other.id, "amount": int(other.debts[p.id]),
				"text": "%s owes me %d coins and won't pay. Get it back for me and I'll give you a cut." % [other.real_name, int(other.debts[p.id])]}
	if p.memory != null and p.memory.has_method("opinion_of"):
		for other: Object in folk:
			if other != p and other.get("knocked_out") != true and p.memory.opinion_of(other.id) <= GRUDGE:
				var cruel := float(p.traits.get("aggression", 0.5)) >= 0.6 and float(p.traits.get("kindness", 0.5)) < 0.4
				return {"kind": "grudge", "wish": "kill" if cruel else "beat", "giver": p.id, "target": other.id,
					"text": ("I want %s dead. Do it and you'll be paid well." if cruel else "%s wronged me. Beat them till they give in. Alive, mind.") % other.real_name}
	var stock: float = region.food / maxf(float(region.population), 1.0) if not region.is_empty() else 99.0
	if stock < HUNGRY_STOCK or (p.ate_day >= 0 and p.ate_day < day):
		return {"kind": "food", "giver": p.id, "text": "Food's short and I haven't eaten. If you could bring me something, I'd never forget it."}
	if float(p.traits.get("bravery", 1.0)) < TIMID:
		for other: Object in folk:
			if other != p and other.get("knocked_out") != true and (other.role in ["thug", "pirate"] or float(other.traits.get("aggression", 0.0)) >= ROUGH):
				return {"kind": "bully", "giver": p.id, "target": other.id,
					"text": "%s pushes everyone around here. Somebody should make them give in, for once." % other.real_name}
	return {}


## The terms this ask may carry besides the time limit (no_kill means nothing for food or a killing).
static func allowed(ask: Dictionary) -> Array:
	var out: Array = []
	if ask.kind in ["debt", "bully"] or ask.get("wish") == "beat":
		out.append("no_kill")
	if ask.kind in ["bully", "grudge"]:
		out.append("unseen")
	return out


## Terms without the AI, from the giver's traits (missing = 0.5): {"hours", "no_kill", "unseen"}.
static func default_terms(ask: Dictionary, traits: Dictionary) -> Dictionary:
	return clean_terms(ask, {"hours": 12 if float(traits.get("patience", 0.5)) < 0.4 else (24 if ask.kind == "food" else 48),
		"no_kill": true, "unseen": float(traits.get("cunning", 0.5)) >= 0.6})


## Terms made safe (trust boundary: the AI's answer): only allowed ones, hours snapped to HOURS.
static func clean_terms(ask: Dictionary, picked: Dictionary) -> Dictionary:
	var ok := allowed(ask)
	var h: float = float(picked.hours) if (picked.get("hours") is int or picked.get("hours") is float) else 48.0
	var best: int = HOURS[0]
	for x: int in HOURS:
		if absf(x - h) < absf(best - h):
			best = x
	return {"hours": best, "no_kill": "no_kill" in ok and (picked.get("no_kill") == true or ask.get("wish") == "beat"),  # (a beating is not a killing)
		"unseen": "unseen" in ok and picked.get("unseen") == true}


## Why an open ask failed, or "" if it still stands. now = game minutes; target_dead / seen = what just happened.
static func broken(ask: Dictionary, now: float, target_dead: bool, seen: bool) -> String:
	if ask.get("state") != "open":
		return ""
	if now > float(ask.get("deadline", INF)):
		return "too_late"
	if target_dead and ask.get("no_kill", false):
		return "killed"
	if seen and ask.get("unseen", false):
		return "seen"
	return ""


## What doing it is worth: {"opinion", "coins"} (coins from the giver: a cut of a debt, a little for the rest).
## Each hard term (don't be seen, 12 h or less) adds a quarter: harder job, better pay. (That nobody dies goes without saying: law 11.)
static func reward(ask: Dictionary, giver_coins: float) -> Dictionary:
	var r := _base(ask, giver_coins)
	var hard := int(ask.get("unseen", false)) + int(float(ask.get("hours", 48)) <= 12.0)
	r.coins = int(r.coins * (1.0 + 0.25 * hard))
	return r


static func _base(ask: Dictionary, giver_coins: float) -> Dictionary:
	match ask.kind:
		"debt":
			return {"opinion": 15.0, "coins": int(ask.amount) / 4}
		"food":
			return {"opinion": 20.0, "coins": 0}
		"grudge":
			return {"opinion": 25.0, "coins": mini(int(giver_coins), 1200 if ask.wish == "kill" else 400)}
		_:
			return {"opinion": 18.0, "coins": mini(int(giver_coins), 500)}
