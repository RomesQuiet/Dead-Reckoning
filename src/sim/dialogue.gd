extends RefCounted
## Data-driven conversations (data/dialogue/*.json):
##   "start": rules checked in order, the first whose "if" passes picks the opening node.
##   "nodes": {id: {"text", "choices": [{"text", "if"?, "remember"?: {event: weight}, "next"?}]}}
## Conditions ("if"): "has": [events], "not": [events], "min_opinion", "max_opinion".
## Choices write into the speaker's memory, which changes how they greet you AND what they decide to do.
## Text may use templates: {name} {player_feeling} {time_of_day} {doing} (see fill / template_vars).


static func start_node(dialogue: Dictionary, memory: RefCounted) -> String:
	for rule: Dictionary in dialogue.start:
		if passes(rule.get("if", {}), memory):
			return rule.node
	return ""


static func choices(dialogue: Dictionary, node_id: String, memory: RefCounted) -> Array:
	return dialogue.nodes[node_id].get("choices", []).filter(
		func(c: Dictionary) -> bool: return passes(c.get("if", {}), memory))


## Applies a choice to memory. Returns the next node id ("" = conversation over).
static func choose(choice: Dictionary, memory: RefCounted) -> String:
	var remember: Dictionary = choice.get("remember", {})
	for event: String in remember:
		memory.remember(event, "player", remember[event])
	return choice.get("next", "")


static func passes(condition: Dictionary, memory: RefCounted) -> bool:
	for event: String in condition.get("has", []):
		if not memory.has(event):
			return false
	for event: String in condition.get("not", []):
		if memory.has(event):
			return false
	var opinion: float = memory.opinion_of("player")
	return opinion >= condition.get("min_opinion", -INF) and opinion <= condition.get("max_opinion", INF)


## Templates: "{name}" style placeholders in node/choice text, filled from vars (see template_vars).
## Unknown placeholders stay as they are, so a typo is visible instead of silently blank.
static func fill(text: String, vars: Dictionary) -> String:
	for key: String in vars:
		text = text.replace("{" + key + "}", str(vars[key]))
	return text


## The standard template values for a character (keep in sync with the list in the header comment).
## {name} {player_feeling} = "friend" / "stranger" / "trouble"; {time_of_day} = "morning" / "afternoon" / "evening" / "night";
## {doing} = their routine activity.
static func template_vars(name: String, memory: RefCounted, hour: float, doing: String) -> Dictionary:
	var opinion: float = memory.opinion_of("player")
	var feeling := "friend" if opinion >= 15.0 else ("trouble" if opinion <= -10.0 else "stranger")
	var time := "night"
	if hour >= 5.0 and hour < 12.0:
		time = "morning"
	elif hour >= 12.0 and hour < 18.0:
		time = "afternoon"
	elif hour >= 18.0 and hour < 22.0:
		time = "evening"
	return {"name": name, "player_feeling": feeling, "time_of_day": time, "doing": doing if doing else "resting"}
