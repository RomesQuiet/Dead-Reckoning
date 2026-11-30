extends Node
## Autoload "Quests": checks quest conditions once a second, shows changes, keeps the quest log.
## Rules: src/sim/quests.gd. Data: data/quests/*.json.

const Data := preload("res://src/sim/data.gd")
const QuestRules := preload("res://src/sim/quests.gd")
const Dialogue := preload("res://src/sim/dialogue.gd")

var quests: Array = []
var state: Dictionary = {}  ## {id: "active" | "done"}
var _check_left := 0.0


func _ready() -> void:
	for file in DirAccess.get_files_at("res://data/quests"):
		if file.ends_with(".json"):
			quests.append(Data.load_json("res://data/quests/" + file))


func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = 1.0
		check_now()


func check_now() -> void:
	var memories := {}
	for npc in get_tree().get_nodes_in_group("npc"):
		memories[npc.name] = npc.memory
	for change: Dictionary in QuestRules.update(quests, state, memories):
		var q := by_id(change.id)
		SaveGame.say(tr("New quest: %s" if change.now == "active" else "Quest complete: %s") % tr(q.title))
		var player := get_tree().get_first_node_in_group("player")
		if change.now == "done" and player and q.get("coins", 0) > 0:
			player.coins += int(q.coins)
			SaveGame.say(tr("Quest complete: %s") % tr(q.title) + "  +%d %s" % [int(q.coins), tr("coins")])


func by_id(id: String) -> Dictionary:
	for q: Dictionary in quests:
		if q.id == id:
			return q
	return {}


## What the quest's giver knows ({brute_where}...), for its text.
func _giver_vars(q: Dictionary) -> Dictionary:
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.name == q.get("giver", ""):
			return npc._stats.get("vars", {})
	return {}


## Map markers of active quests: [{"name", "pos": Vector3}] (the giver told you where: quest "marker").
func markers() -> Array:
	var out: Array = []
	for q: Dictionary in quests:
		if state.get(q.id) == "active" and q.has("marker"):
			for npc in get_tree().get_nodes_in_group("npc"):
				if npc.name == q.marker:
					out.append({"name": tr(q.title), "pos": npc._home})
	return out


## For the HUD.
func log_text() -> String:
	var t := ""
	for q: Dictionary in quests:
		if state.get(q.id) == "active":
			t += "\n• %s: %s" % [tr(q.title), Dialogue.fill(tr(q.text), _giver_vars(q))]
	return t


func save_state() -> Dictionary:
	return state.duplicate()


func load_state(data: Dictionary) -> void:
	state.clear()
	for id: String in data:
		if data[id] in ["active", "done"] and not by_id(id).is_empty():
			state[id] = data[id]
