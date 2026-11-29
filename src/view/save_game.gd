extends Node
## Autoload "SaveGame": F5 = quick save, F9 = quick load (one slot for now), and the startup data check.
## Collects each node's save_state() (player, boats, characters by node name); format: src/sim/save.gd.

const Save := preload("res://src/sim/save.gd")
const Validate := preload("res://src/sim/validate.gd")
const QUICK_SLOT := "user://save_1.json"

var message: String = ""  ## shown by the HUD for a few seconds
var continue_after_load := false  ## main menu "Continue": load the quick slot once the game scene is up
var data_problems: Array[String] = []
var _message_left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	data_problems = Validate.check_all()
	for problem in data_problems:
		push_error("DATA: " + problem)


## Fresh world for "New game" (autoloads keep state between scenes).
func new_game() -> void:
	World.reset()
	Quests.state.clear()
	Reflection.queue.clear()


func _process(delta: float) -> void:
	if continue_after_load and get_tree().get_first_node_in_group("player"):
		continue_after_load = false
		say(load_game())
	_message_left -= delta
	if _message_left <= 0.0:
		message = ""


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return  # not during conversations
	if event.is_action_pressed("quick_save"):
		say(save_game())
	elif event.is_action_pressed("quick_load"):
		say(load_game())


## Returns a short message for the player.
func save_game(path: String = QUICK_SLOT) -> String:
	var data := {"world": World.save_state(), "quests": Quests.save_state(), "player": {}, "boats": {}, "characters": {}}
	var player := get_tree().get_first_node_in_group("player")
	if player:
		data.player = player.save_state()
	for boat in get_tree().get_nodes_in_group("boat"):
		data.boats[boat.name] = boat.save_state()
	for npc in get_tree().get_nodes_in_group("npc"):
		data.characters[npc.name] = npc.save_state()
	var err := Save.write(path, data)
	return tr("Saved") if err == OK else tr("Save FAILED (%s)") % error_string(err)


func load_game(path: String = QUICK_SLOT) -> String:
	var data := Save.read(path)
	if data.has("error"):
		return tr("Can't load: %s") % tr(data.error)
	if data.get("world") is Dictionary:
		World.load_state(data.world)
	Quests.load_state(data.quests if data.get("quests") is Dictionary else {})
	for boat in get_tree().get_nodes_in_group("boat"):  # boats before the player (he may board one)
		var saved: Variant = data.get("boats", {}).get(boat.name)
		if saved is Dictionary:
			boat.load_state(saved)
	for npc in get_tree().get_nodes_in_group("npc"):
		var saved: Variant = data.get("characters", {}).get(npc.name)
		if saved is Dictionary:
			npc.load_state(saved)
	var player := get_tree().get_first_node_in_group("player")
	if player and data.get("player") is Dictionary:
		player.load_state(data.player)
	return tr("Loaded")


## Short on-screen message (also used by quests).
func say(text: String) -> void:
	message = text
	_message_left = 3.0
