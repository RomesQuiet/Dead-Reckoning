extends RefCounted
## Data-driven conversations (data/dialogue/*.json):
##   "start": rules checked in order, the first whose "if" passes picks the opening node.
##   "nodes": {id: {"text", "choices": [{"text", "if"?, "remember"?: {event: weight}, "next"?}]}}
## Conditions ("if"): "has": [events], "not": [events], "min_opinion", "max_opinion".
## Choices write into the speaker's memory, which changes how they greet you AND what they decide to do.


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
