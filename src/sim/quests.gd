extends RefCounted
## Quest rules (data/quests/*.json). A quest is "active" once its giver's memory passes start_when, and
## "done" once it passes done_when; the reward is remembered by the giver. Conditions use the same
## format as dialogue "if" (has / not / min_opinion / max_opinion), so it reads like the rest of the data.

const Dialogue := preload("res://src/sim/dialogue.gd")


## state: {quest_id: "active" | "done"} (missing = not started). memories: {giver node name: Memory}.
## Changes `state` in place and returns what happened: [{"id", "now": "active" | "done"}, ...].
static func update(quests: Array, state: Dictionary, memories: Dictionary) -> Array:
	var changes: Array = []
	for q: Dictionary in quests:
		var memory: RefCounted = memories.get(q.giver)
		if memory == null or state.get(q.id) in ["done", "dropped"]:
			continue
		if not state.has(q.id) and Dialogue.passes(q.start_when, memory):
			state[q.id] = "active"
			changes.append({"id": q.id, "now": "active"})
		if state.get(q.id) == "active" and Dialogue.passes(q.done_when, memory):
			state[q.id] = "done"
			Dialogue.choose({"remember": q.get("reward", {})}, memory)
			changes.append({"id": q.id, "now": "done"})
	return changes
