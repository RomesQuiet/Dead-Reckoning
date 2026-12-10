extends Node
## Autoload "SaveGame": F5 = quick save, F9 = quick load, autosave, death (= load the newest save), and the
## startup data check. Autosave: every world.json autosave_seconds, on docking, each new day; never mid-fight.
## Collects each node's save_state() (player, boats, characters by node name); format: src/sim/save.gd.

const Save := preload("res://src/sim/save.gd")
const TerrainCache := preload("res://src/view/terrain_cache.gd")
const Validate := preload("res://src/sim/validate.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const SAFE_RANGE := 20.0  ## no autosave with an enemy this close
const DEATH_DELAY := 1.5  ## seconds of "You died" before the save loads

var slot_dir := "user://"  ## tests point this at their own folder so they never touch real saves

var message: String = ""  ## shown by the HUD for a few seconds
var popups: Array = []  ## [title, text] waiting to be shown big (fame, great news), one after another
var continue_after_load := false  ## main menu "Continue": load the quick slot once the game scene is up
var data_problems: Array[String] = []
var pending_name := ""  ## the name typed for a new game, picked up by the player when the world is built
var _message_left: float = 0.0
var _autosave_left: float = 0.0
var _last_day := -1
var dying := false  ## the "You died" moment: the game ignores input until the save loads


func quick_slot() -> String:
	return slot_dir + "save_1.json"


func auto_slot() -> String:
	return slot_dir + "autosave.json"


## The newest existing save (quick or auto), or "" if there's none.
func latest_slot() -> String:
	var best := ""
	for path in [quick_slot(), auto_slot()]:
		if FileAccess.file_exists(path) and (best == "" or FileAccess.get_modified_time(path) > FileAccess.get_modified_time(best)):
			best = path
	return best


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_autosave_left = float(World.config.autosave_seconds)
	data_problems = Validate.check_all()
	for problem in data_problems:
		push_error("DATA: " + problem)


## Fresh world for "New game" (autoloads keep state between scenes).
func new_game() -> void:
	pending_name = ""
	World.reset()
	World.world_seed = randi_range(1, 999999999)  # every new game is a new world (tests use data/world.json's seed)
	Quests.state.clear()
	Reflection.queue.clear()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if continue_after_load and player:
		continue_after_load = false
		say(load_game(latest_slot()))
	if player and not get_tree().paused and not dying:
		_autosave_left -= delta
		if World.clock.day() != _last_day:
			if _last_day != -1:
				_autosave_left = 0.0  # a new day: save
			_last_day = World.clock.day()
		if _autosave_left <= 0.0:
			_autosave_left = 10.0 if not autosave() else float(World.config.autosave_seconds)  # unsafe now: retry soon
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


## Saves to the autosave slot if it's safe (no enemy near, HP at least half). Returns true if it saved.
func autosave() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null or dying or player.health.current * 2 < player.health.maximum:
		return false
	for enemy: Node3D in get_tree().get_nodes_in_group("enemy"):
		if enemy.global_position.distance_to(player.global_position) < SAFE_RANGE:
			return false
	if save_game(auto_slot()) != tr("Saved"):
		return false
	say(tr("Autosaved"))
	return true


## The player died: a moment of "You died", then the newest save loads (or a fresh start if there's none).
func player_died() -> void:
	if dying:
		return
	dying = true
	say(tr("You died."))
	await get_tree().create_timer(DEATH_DELAY).timeout
	dying = false
	var player := get_tree().get_first_node_in_group("player")
	var slot := latest_slot()
	if slot != "":
		var result := load_game(slot)
		say(tr("You died. Back to your last save.") if result == tr("Loaded") else result)
	elif player:
		player._respawn()
		say(tr("You died. No save yet: back to the start."))


## Returns a short message for the player.
func save_game(path: String = "") -> String:
	if path == "":
		path = quick_slot()
	var data := {"world": World.save_state(), "quests": Quests.save_state(), "player": {}, "boats": {}, "characters": {}, "world_settings": Settings.world_state(),
		"world_builder": WorldGen.BUILDER}
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		data.ledger = gen.ledger_state()
		data.politics = gen.politics_state()
		data.population = gen.population_state()
		data.shipments = gen.shipments.duplicate(true)
		data.order = gen.order_state()
	var player := get_tree().get_first_node_in_group("player")
	if player:
		data.player = player.save_state()
	for boat in get_tree().get_nodes_in_group("boat"):
		data.boats[boat.name] = boat.save_state()
	for npc in get_tree().get_nodes_in_group("npc"):
		data.characters[npc.name] = npc.save_state()
	var err := Save.write(path, data)
	TerrainCache.save()  # the ground worked out so far goes to disk with the save
	return tr("Saved") if err == OK else tr("Save FAILED (%s)") % error_string(err)


func load_game(path: String = "") -> String:
	if path == "":
		path = quick_slot()
	var data := Save.read(path)
	if data.has("error"):
		return tr("Can't load: %s") % tr(data.error)
	if data.get("world") is Dictionary:
		World.load_state(data.world)
	Settings.load_world(data.get("world_settings"))  # this world's own crowds, depth, talk choices
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.built_seed != World.world_seed:
		gen.build_seed(World.world_seed)  # the save is from another world: rebuild it before placing people
	var same_world := int(Save.number(data.get("world_builder"), 0)) == WorldGen.BUILDER
	if not same_world:  # an older game made this seed's world differently: its places and people don't line up any more
		for key: String in ["ledger", "politics", "population", "shipments", "order", "boats", "characters"]:
			data.erase(key)
	if gen:
		gen.load_ledger(data.get("ledger"))
		gen.load_politics(data.get("politics"))
		gen.load_population(data.get("population"))  # before the characters: bodies that must exist are made here
		gen.load_shipments(data.get("shipments"))
		gen.load_order(data.get("order"))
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
		if not same_world:
			player._respawn()  # (where you stood may be sea or rock now)
	if not same_world:
		return tr("Loaded from an older version: the world was rebuilt. You keep yourself (coins, bag, skills, name), back at the start.")
	return tr("Loaded")


## Short on-screen message (also used by quests).
func announce(title: String, text: String) -> void:
	popups.append([title, text])
	if popups.size() > 4:
		popups.pop_front()


func say(text: String) -> void:
	message = text
	_message_left = 3.0
