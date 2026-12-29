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
	_check_left -= delta / maxf(Engine.time_scale, 1.0)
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
		if change.now == "done":
			SaveGame.auto.ask("quest")
		var player := get_tree().get_first_node_in_group("player")
		if change.now == "done" and player and q.get("coins", 0) > 0:
			var giver: Node = null
			for n: Node in get_tree().get_nodes_in_group("npc"):
				if n.name == q.get("giver", ""):
					giver = n
			var paid: int = Errands.Books.pay(giver, Errands._region(giver), int(q.coins)) if giver else 0  # (their coins, and their island's)
			player.coins += paid
			SaveGame.say(tr("Quest complete: %s") % tr(q.title) + "  +%d %s" % [paid, tr("coins")])


func by_id(id: String) -> Dictionary:
	for q: Dictionary in quests:
		if q.id == id:
			return q
	return {}


## What the quest's giver knows ({brute_where}...), for its text. Kept once read: the giver may be out of sight (not
## loaded) later, and the journal showed the raw "{brute_where}" then (2026-12-13).
var _told: Dictionary = {}


func _giver_vars(q: Dictionary) -> Dictionary:
	var npc := _named(str(q.get("giver", "")))
	if npc != null and npc._stats.has("vars"):
		_told[q.id] = npc._stats.vars
	return _told.get(q.id, {})


var _who: Dictionary = {}  ## node name -> the person, once found
var _ask_again: Dictionary = {}  ## node name -> when to look for them again (ms): nobody by that name is about


## The person with that node name (the whole world of people is walked only until they are found).
func _named(who: String) -> Node:
	var n: Variant = _who.get(who)
	if is_instance_valid(n) and n.is_inside_tree() and n.name == who:
		return n
	var now := Time.get_ticks_msec()
	if now < int(_ask_again.get(who, 0)):
		return null
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.name == who:
			_who[who] = npc
			return npc
	_ask_again[who] = now + 250
	return null


static var _tag_rx: RegEx


## The quest's text with what you were told; anything never told reads as a plain phrase, never a {tag}.
func text_of(q: Dictionary) -> String:
	var t := Dialogue.fill(tr(q.text), _giver_vars(q))
	if _tag_rx == null:
		_tag_rx = RegEx.create_from_string("\\{\\w+\\}")
	return _tag_rx.sub(t, tr("spot you were told of"), true)


var _marks: Array = []
var _marks_frame := -1


## Map markers of active quests: [{"name", "pos": Vector3}] (the giver told you where: quest "marker"). Worked out once a
## frame: the compass and the marks in the world both ask. Only read the list.
func markers() -> Array:
	if _marks_frame != Engine.get_process_frames():
		_marks_frame = Engine.get_process_frames()
		_marks = _find_markers()
	return _marks


func _find_markers() -> Array:
	var out: Array = []
	for q: Dictionary in quests:
		if state.get(q.id) == "active" and q.has("marker"):
			var npc := _named(str(q.marker))
			if npc != null:
				out.append({"name": tr(q.title), "pos": npc._home})
	var player := get_tree().get_first_node_in_group("player")
	if player and "maps" in player:  # Q4 maps + who a quest names (src/view/quest_world.gd)
		out.append_array(preload("res://src/view/quest_world.gd").markers(player))
		out.append_array(Errands.guide.markers())
	return out


## For the HUD.
func log_text() -> String:
	var t := ""
	for q: Dictionary in quests:
		if state.get(q.id) == "active":
			t += "\n• %s: %s" % [tr(q.title), text_of(q)]
	return t


func save_state() -> Dictionary:
	return state.duplicate()


func load_state(data: Dictionary) -> void:
	state.clear()
	_who.clear()
	_ask_again.clear()
	_marks_frame = -1
	for id: String in data:
		if data[id] in ["active", "done"] and not by_id(id).is_empty():
			state[id] = data[id]
