extends RefCounted
## Utility AI. Each action scores  base + sum(weight * context value)  and the best one wins.
## "requires" sets minimum context values; if one isn't met the action can't be chosen.
## Actions live in data/ai/*.json. The context (traits, opinion, surroundings) comes from the body.


## bonus: {action_id: extra score} from the character's current goal (AI reflection). It only shifts
## scores; "requires" still decides what's possible, so a goal can never force a forbidden action.
static func choose(actions: Array, context: Dictionary, bonus: Dictionary = {}) -> String:
	var best := "idle"
	var best_score := -INF
	for action: Dictionary in actions:
		var s := score(action, context)
		if s > -INF:
			s += bonus.get(action.id, 0.0)
		if s > best_score:
			best = action.id
			best_score = s
	return best


## -INF when a requirement isn't met.
static func score(action: Dictionary, context: Dictionary) -> float:
	var requires: Dictionary = action.get("requires", {})
	for key in requires:
		if context.get(key, 0.0) < requires[key]:
			return -INF
	var total: float = action.get("base", 0.0)
	var weights: Dictionary = action.get("weights", {})
	for key in weights:
		total += weights[key] * context.get(key, 0.0)
	return total
