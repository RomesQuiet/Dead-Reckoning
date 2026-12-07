extends RefCounted
## Checks every data file at startup so a typo in data/*.json gives a clear message instead of a
## crash deep in the game. Returns a list of problems ("" list = all good). Used by save_game.gd + tests.

const Data := preload("res://src/sim/data.gd")

const NPC_KEYS := ["id", "name", "color", "traits", "actions", "max_health", "move_speed", "aggro_range",
	"attack_range", "attack_windup", "attack_cooldown", "attack_damage", "attack_knockback", "help_damage"]
const TRAITS := ["bravery", "aggression", "kindness", "curiosity"]
const PUNCH_KEYS := ["damage", "reach", "arc_dot", "cooldown", "knockback"]
const LLM_KEYS := ["quality", "servers", "tiers", "keep_vram_free_mb", "port", "context", "reply_tokens",
	"history_turns", "rules", "memory_text"]


static func check_all() -> Array[String]:
	var problems: Array[String] = []
	for file in DirAccess.get_files_at("res://data/npcs"):
		if file.ends_with(".json"):
			problems += check_npc(Data.load_json("res://data/npcs/" + file), "data/npcs/" + file)
	for file in DirAccess.get_files_at("res://data/quests"):
		if file.ends_with(".json"):
			problems += _keys(Data.load_json("res://data/quests/" + file), ["id", "title", "text", "giver", "start_when", "done_when"], "data/quests/" + file)
	problems += _keys(Data.load_json("res://data/abilities/punch.json"), PUNCH_KEYS, "data/abilities/punch.json")
	problems += _keys(Data.load_json("res://data/llm/config.json"), LLM_KEYS, "data/llm/config.json")
	problems += _keys(Data.load_json("res://data/combat.json"), ["power", "ranks", "role_power", "parry", "enemy_guard_refill", "heavy",
		"perfect_dodge", "stamina_back", "mastery", "styles", "npc"], "data/combat.json")
	return problems


static func check_npc(npc: Dictionary, where: String) -> Array[String]:
	var problems := _keys(npc, NPC_KEYS, where)
	if not problems.is_empty():
		return problems
	problems += _keys(npc.traits, TRAITS, where + " traits")
	var actions := Data.load_json(npc.actions) if FileAccess.file_exists(npc.actions) else {}
	if not actions.get("actions") is Array:
		problems.append("%s: actions file %s missing or has no \"actions\" list" % [where, npc.actions])
	if npc.has("model") and not ResourceLoader.exists(npc.model):
		problems.append("%s: model file %s is missing" % [where, npc.model])
	if npc.has("dialogue"):
		if FileAccess.file_exists(npc.dialogue):
			problems += check_dialogue(Data.load_json(npc.dialogue), npc.dialogue)
		else:
			problems.append("%s: dialogue file %s is missing" % [where, npc.dialogue])
	for s: Variant in npc.get("routine", []):
		if not (s is Dictionary and s.has("from") and s.has("to") and s.has("doing")):
			problems.append("%s: routine slot needs from/to/doing: %s" % [where, str(s)])
		elif s.has("place") and not (s.place is Array and s.place.size() == 2):
			problems.append("%s: routine place must be [x, z]" % where)
	if npc.has("talk"):
		problems += _keys(npc.talk, ["persona", "situation", "events"], where + " talk")
		for label: String in npc.talk.get("events", {}):
			var e: Dictionary = npc.talk.events[label]
			problems += _keys(e, ["means", "example", "remember"], "%s talk event \"%s\"" % [where, label])
			if label == "none":
				problems.append("%s: talk event can't be called \"none\" (reserved)" % where)
		for g: String in npc.talk.get("goals", {}):
			problems += _keys(npc.talk.goals[g], ["means", "example", "feeling", "boost"], "%s goal \"%s\"" % [where, g])
	return problems


static func check_dialogue(dialogue: Dictionary, where: String) -> Array[String]:
	var problems := _keys(dialogue, ["start", "nodes"], where)
	if not problems.is_empty():
		return problems
	for rule: Dictionary in dialogue.start:
		if not dialogue.nodes.has(rule.get("node", "")):
			problems.append("%s: start rule points to missing node \"%s\"" % [where, rule.get("node", "")])
	for id: String in dialogue.nodes:
		var node: Dictionary = dialogue.nodes[id]
		if not node.has("text"):
			problems.append("%s: node \"%s\" has no text" % [where, id])
		for choice: Dictionary in node.get("choices", []):
			var next: String = choice.get("next", "")
			if next != "" and not dialogue.nodes.has(next):
				problems.append("%s: choice \"%s\" goes to missing node \"%s\"" % [where, choice.get("text", "?"), next])
	return problems


static func _keys(data: Dictionary, keys: Array, where: String) -> Array[String]:
	var problems: Array[String] = []
	if data.is_empty():
		problems.append(where + ": file missing, empty or not valid JSON")
		return problems
	for key: String in keys:
		if not data.has(key):
			problems.append("%s: missing \"%s\"" % [where, key])
	return problems
