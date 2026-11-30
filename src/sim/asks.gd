extends RefCounted
## Phase 1.6 D3: quests that come from the simulation, not from a script. Ask someone "Anything I can help
## with?" and they tell you about a real problem they have right now (Living sim + Ledger state):
##   debt  - someone on the island owes them coins (Living debts): get it back.
##   food  - they're hungry, or their island is short of food: bring them something to eat.
##   bully - a rough type on their island pushes people around and they're not brave: teach them a lesson.
## Pure: a person is anything with id, real_name, role, traits, debts, ate_day, knocked_out (Living.Person works).

const HUNGRY_STOCK := 3.0  ## island food stock (days) under which everyone worries about food
const ROUGH := 0.7  ## aggression that makes someone a bully
const TIMID := 0.55  ## bravery under which you'd ask for help with one


## The problem `p` would ask you about, or {} if none. folk = the people of their island (including p).
## {"kind", "giver", "target"?, "amount"?, "text"} (text: {target} = the target's name).
static func problem(p: Object, folk: Array, region: Dictionary, day: int) -> Dictionary:
	for other: Object in folk:
		if other != p and float(other.debts.get(p.id, 0.0)) >= 1.0:
			return {"kind": "debt", "giver": p.id, "target": other.id, "amount": int(other.debts[p.id]),
				"text": "%s owes me %d coins and won't pay. Get it back for me and I'll give you a cut." % [other.real_name, int(other.debts[p.id])]}
	var stock: float = region.food / maxf(float(region.population), 1.0) if not region.is_empty() else 99.0
	if stock < HUNGRY_STOCK or (p.ate_day >= 0 and p.ate_day < day):
		return {"kind": "food", "giver": p.id, "text": "Food's short and I haven't eaten. If you could bring me something, I'd never forget it."}
	if float(p.traits.get("bravery", 1.0)) < TIMID:
		for other: Object in folk:
			if other != p and other.get("knocked_out") != true and (other.role in ["thug", "pirate"] or float(other.traits.get("aggression", 0.0)) >= ROUGH):
				return {"kind": "bully", "giver": p.id, "target": other.id,
					"text": "%s pushes everyone around here. Somebody should teach them a lesson." % other.real_name}
	return {}


## What doing it is worth: {"opinion", "coins"} (coins from the giver: a cut of a debt, a little for the rest).
static func reward(ask: Dictionary, giver_coins: float) -> Dictionary:
	match ask.kind:
		"debt":
			return {"opinion": 15.0, "coins": int(ask.amount) / 4}
		"food":
			return {"opinion": 20.0, "coins": 0}
		_:
			return {"opinion": 18.0, "coins": mini(int(giver_coins), 500)}
