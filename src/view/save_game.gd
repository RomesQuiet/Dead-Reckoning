extends Node
## Autoload "SaveGame": F5 = quick save, F9 = quick load, saves you make yourself (Esc > Save makes a new one),
## death (you choose one of your saves), and the startup data check. It also saves by itself: src/view/autosave.gd (developer, 2026-12-28).
## Collects each node's save_state() (player, boats, characters by node name); format: src/sim/save.gd.

const ShipStyle := preload("res://src/sim/ship_style.gd")
const Save := preload("res://src/sim/save.gd")
const TerrainCache := preload("res://src/view/terrain_cache.gd")
const Validate := preload("res://src/sim/validate.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const DEATH_DELAY := 2.5  ## seconds of "You died" (the screen fades to red) before you choose a save
const SaveList := preload("res://src/view/menu/save_list.gd")

var slot_dir := "user://"  ## tests point this at their own folder so they never touch real saves

var message: String = ""  ## shown by the HUD for a few seconds
var popups: Array = []  ## [title, text] waiting to be shown big (fame, great news); [title, text, "tip"] = a hint (src/view/notices.gd)
var continue_after_load := false  ## main menu "Continue" / "Load game": load `continue_path` (or the newest) once the game scene is up
var continue_path := ""
var _chooser: Node = null
var _fade: CanvasLayer = null
var data_problems: Array[String] = []
var pending_look: Dictionary = {}  ## the body, face and clothes chosen for a new game (looks_screen.gd)
var pending_name := ""  ## the name typed for a new game, picked up by the player when the world is built
var _message_left: float = 0.0
var auto: Node = preload("res://src/view/autosave.gd").new()
var _last_day := -1
var dying := false  ## the "You died" moment: the game ignores input until the save loads


func quick_slot() -> String:
	return slot_dir + "save_1.json"


## Every save you made, newest first: [{path, time, label}]. (autosave.json from older versions is left out.)
func list_saves() -> Array:
	var out: Array = []
	var dir := DirAccess.open(slot_dir)
	if dir == null:
		return out
	for f: String in dir.get_files():
		if f.begins_with("save_") and f.ends_with(".json"):
			var path := slot_dir + f
			var info := _info(path)
			var when := int(FileAccess.get_modified_time(path))
			var label := String(info.get("name", ""))
			var where := String(info.get("where", ""))
			var stamp := Time.get_datetime_string_from_unix_time(when, true)
			var title := tr("Quick save") if f == "save_1.json" else (tr("Autosave") if f.begins_with("save_auto_") else tr("Save"))
			out.append({"path": path, "time": when, "label": "%s  -  %s%s%s\n%s" % [title, label if label != "" else tr("(unnamed)"), ("  -  " + tr("Day %d") % int(info.get("day", 1))) if info.has("day") else "", ("  -  " + where) if where != "" else "", stamp]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.time) > int(b.time))
	return out


## The newest save you made, or "" if there's none.
func latest_slot() -> String:
	var all := list_saves()
	return String(all[0].path) if not all.is_empty() else ""


func _info(path: String) -> Dictionary:
	var f := FileAccess.open(path + ".info", FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _write_info(path: String) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var gen := get_tree().get_first_node_in_group("world_gen")
	var info := {"name": "", "day": World.clock.day(), "where": ""}
	if player:
		info.name = String(player.get("player_name"))
		if gen:
			var near: String = gen.island_near(player.global_position)
			info.where = near if near != "" else "Open sea"
	var f := FileAccess.open(path + ".info", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(info))


## A new save of its own (the Save button): never overwrites an older one.
func save_new() -> String:
	var stamp := int(Time.get_unix_time_from_system())
	var path := slot_dir + "save_%d.json" % stamp
	while FileAccess.file_exists(path):
		stamp += 1
		path = slot_dir + "save_%d.json" % stamp
	return save_game(path)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto.name = "Autosave"
	add_child(auto)
	data_problems = Validate.check_all()
	for problem in data_problems:
		push_error("DATA: " + problem)


## Fresh world for "New game" (autoloads keep state between scenes).
func new_game() -> void:
	pending_name = ""
	pending_look = {}
	World.reset()
	World.world_seed = randi_range(1, 999999999)  # every new game is a new world (tests use data/world.json's seed)
	Quests.state.clear()
	Reflection.queue.clear()
	get_node("/root/Errands").bodies.clear()


## Before the game scene is made (title screen): the save's own world, clock and settings, so that world_gen builds
## the right world the first time. It used to build the default seed's and then throw it away for the saved one.
func ready_world(path: String) -> void:
	var data := Save.read(path if path != "" else latest_slot())
	if data.get("world") is Dictionary:
		World.load_state(data.world)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if continue_after_load and player:
		continue_after_load = false
		var pick := continue_path if continue_path != "" else latest_slot()
		continue_path = ""
		Loading.span(0.52, 0.98)
		say(load_game(pick))
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen and DisplayServer.get_name() != "headless":
			gen.warm_day()  # (held back while the world was built: world_gen.gd)
	_message_left -= delta / maxf(Engine.time_scale, 1.0)  # (read at your speed, however fast time runs)
	if _message_left <= 0.0:
		message = ""


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return  # not during conversations
	if event.is_action_pressed("quick_save"):
		say(save_game())
	elif event.is_action_pressed("quick_load"):
		say(load_game())


## A good moment to save (docked, slept): done as soon as all is calm (src/view/autosave.gd).
func autosave() -> void:
	auto.ask("rest")


## The player died: the screen fades to red ("You died"), then YOU choose which of your saves to go back to.
func player_died() -> void:
	if dying:
		return
	dying = true
	auto.stop()  # (an autosave half done would have written you down dead)
	say(tr("You died."))
	_fade = CanvasLayer.new()
	_fade.layer = 90
	_fade.process_mode = Node.PROCESS_MODE_ALWAYS
	var red := ColorRect.new()
	red.color = Color(0.35, 0.0, 0.0, 0.0)
	red.set_anchors_preset(Control.PRESET_FULL_RECT)
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.add_child(red)
	add_child(_fade)
	create_tween().tween_property(red, "color:a", 0.75, DEATH_DELAY * 0.9)
	await get_tree().create_timer(DEATH_DELAY).timeout
	choose_after_death()


## The death screen: your saves (newest first), or "Start again" when there are none.
func choose_after_death() -> void:
	if _chooser:
		return
	var saves := list_saves()
	var extras: Array = [["menu", tr("Quit to menu")]]
	if saves.is_empty():
		extras.push_front(["again", tr("Start again")])
	_chooser = SaveList.new()
	add_child(_chooser)
	_chooser.setup(tr("You died"), tr("Choose a save to go back to.") if not saves.is_empty() else tr("You have no saves yet."), saves, extras, false, Color(0, 0, 0, 0.0))
	_chooser.chosen.connect(after_death.bind(false))
	_chooser.extra_pressed.connect(func(id: String) -> void:
		if id == "again":
			after_death("", true)
		else:
			_close_death()
			get_node("/root/Pause").quit_to_menu())
	get_tree().paused = true


## You picked a save (or "start again"): the death screen goes and the game goes on.
func after_death(path: String, again: bool) -> void:
	_close_death()
	if again:  # (law 11: the dead don't come back. Somebody else begins, in a world of their own)
		_begin_anew()
		return
	var result := load_game(path)
	say(tr("You died. Back to your save.") if result == tr("Loaded") else result)


## A new game, straight from the death screen (as the title screen's "New world" makes it).
func _begin_anew() -> void:
	var was := [pending_name, pending_look]
	var player := get_tree().get_first_node_in_group("player")
	if player:
		was = [String(player.get("player_name")), load("res://src/view/people/looks.gd").to_save(player.appearance) if player.get("appearance") is Dictionary and not player.appearance.is_empty() else {}]
	new_game()
	pending_name = was[0]
	pending_look = was[1]
	get_tree().paused = false
	Loading.step(tr("A new world"), 0.0)
	var scene := get_tree().current_scene
	if scene:
		get_tree().change_scene_to_file(scene.scene_file_path)
	else:  # (a test's world, put in by hand: this world again, at its first morning)
		started_anew.emit()


signal started_anew


func _close_death() -> void:
	dying = false
	if _chooser:
		_chooser.queue_free()
		_chooser = null
	if _fade:
		_fade.queue_free()
		_fade = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Load from a list: Esc > Load, and the title screen. `then` gets the chosen path.
func open_load_list(parent: Node, then: Callable) -> void:
	var saves := list_saves()
	var list := SaveList.new()
	var had: Variant = get_viewport().gui_get_focus_owner()
	parent.add_child(list)
	list.setup(tr("Load game"), tr("You have no saves yet.") if saves.is_empty() else "", saves, [], true, Color(0, 0, 0, 0.55))
	list.chosen.connect(func(path: String) -> void:
		list.queue_free()
		then.call(path))
	list.cancelled.connect(func() -> void:
		list.queue_free()
		if is_instance_valid(had) and had.is_inside_tree():
			had.grab_focus())


## Everything a save holds. later = without the people of the streets one by one (autosave.gd has them) and with the two big parts
## begun on worker threads (world_gen.save_done / save_take).
func gather(later: bool) -> Dictionary:
	var data := {"world": World.save_state(), "quests": Quests.save_state(), "player": {}, "boats": {}, "characters": {},
		"world_builder": WorldGen.BUILDER}
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		gen.finish_live()  # (the world's last heartbeat, if it is still being worked through)
		if not later:
			gen.population.Finish()
		gen.take_dues()
		data.ledger = gen.ledger_state()
		data.politics = gen.politics_state()
		data.population = gen.population_state(later)
		data.shipments = gen.shipments.duplicate(true)
		if gen.has_node("Wrecks"):
			data.wrecks = gen.get_node("Wrecks").save_state()
		data.order = gen.order_state(later)
		data.trade = gen.trade_state()
		data.bodies = get_node("/root/Errands").bodies.save_state()
	var player := get_tree().get_first_node_in_group("player")
	if player:
		data.player = player.save_state()
	for boat in get_tree().get_nodes_in_group("boat"):
		data.boats[boat.name] = boat.save_state()
	if not later:
		for npc in get_tree().get_nodes_in_group("npc"):
			data.characters[npc.name] = npc.save_state()
	return data


## The two files of a save (also on a worker thread: it touches nothing but `data`).
func write_files(path: String, data: Dictionary) -> Error:
	var blob: Variant = data.get("population", {}).get("blob") if data.get("population") is Dictionary else null
	if data.get("population") is Dictionary:
		data.population.erase("blob")
	if blob is PackedByteArray and blob.size() > 0:  # the known people, binary, beside the save (written first: the .json is the one that counts)
		var pf := FileAccess.open(path + ".pop", FileAccess.WRITE)
		if pf:
			pf.store_buffer(blob)
			pf.close()
	elif FileAccess.file_exists(path + ".pop"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".pop"))
	return Save.write(path, data)


## Returns a short message for the player.
func save_game(path: String = "") -> String:
	if dying:
		return tr("You died.")  # (F5 during the red fade must not overwrite a living save)
	if path == "":
		path = quick_slot()
	var who := get_tree().get_first_node_in_group("player")
	if who and who.get("guide") != null:
		who.guide.saved = true  # (the guide: you know how to save)
	Loading.step(tr("Saving your game"), 0.0)  # (a big world takes a few seconds: the screen says so, instead of freezing)
	auto.stop()
	Loading.step(tr("Saving your game"), 0.1)
	var data := gather(false)
	Loading.step(tr("Saving your game"), 0.45)
	var err := write_files(path, data)
	_write_info(path)
	Loading.step(tr("Saving your game"), 0.75)
	TerrainCache.save()  # the ground worked out so far goes to disk with the save
	preload("res://src/view/building_cache.gd").save()  # and the houses' wall meshes
	Loading.done()
	return tr("Saved") if err == OK else tr("Save FAILED (%s)") % error_string(err)


## Ships taken at sea are not in the world until a save puts them back.
func _load_prizes(boats: Variant) -> void:
	if not boats is Dictionary:
		return
	var Fleet := load("res://src/view/fleet.gd")
	var world_: Node = Fleet._world(get_tree())
	var mine: Node3D = Fleet.own(get_tree())
	if not boats.has("Boat") and mine != null:  # (saved without a ship of your own: she was lost)
		mine.remove_from_group("boat")
		mine.name = "Gone"
		mine.queue_free()
	elif boats.has("Boat") and mine == null:
		mine = load("res://src/view/boat/boat.tscn").instantiate()
		mine.name = "Boat"
		mine.position.y = -0.3
		world_.add_child(mine)
	for old: Node in get_tree().get_nodes_in_group("boat"):
		if old.prize:
			for r: Array in old.souls:  # (the save brings its own)
				if is_instance_valid(r[0]) and r[0].get_meta("row", -1) < 0:
					r[0].queue_free()
			old.remove_from_group("boat")
			old.name = "Gone"
			old.queue_free()
	for n: Variant in boats:
		var p: Variant = boats[n].get("prize") if boats[n] is Dictionary else null
		if not (n is String and p is Dictionary and p.get("class") is String and p.get("slot") is String):
			continue
		if boats[n].get("ferry") is Dictionary and boats[n].ferry.get("what") == "launched":
			continue  # (new off a slip, on her way to her owners: their books have her)
		var cls: String = p["class"]
		if not load("res://src/sim/order.gd").cfg().ships.has(cls) or p.slot != p.slot.validate_node_name() or not (p.slot.begins_with("pirate_") or p.slot.begins_with("marine_") or p.slot == "boat_player"):
			continue
		var boat: Node3D = load("res://src/view/boat/boat.tscn").instantiate()
		boat.name = n
		boat.prize = true
		boat.gift = p.get("gift") == true
		boat.slot = p.slot
		world_.add_child(boat)
		var kept: Dictionary = p.kept if p.get("kept") is Dictionary else {}
		if not kept.is_empty():  # (your own ship once)
			var fit := {}
			for k: Variant in kept.upgrades if kept.get("upgrades") is Dictionary else {}:
				fit[str(k)] = clampi(int(Save.number(kept.upgrades[k], 0)), 0, 9)
			boat.kept = {"upgrades": fit, "look": ShipStyle.clean(kept.get("look"))}
			boat.apply_class(cls, fit, ShipStyle.dressed(boat.kept.look, fit, null))
		else:
			boat.apply_class(cls, {})


func load_game(path: String = "") -> String:
	if path == "":
		path = quick_slot()
	auto.stop()
	Loading.step(tr("Loading your game"), 0.0)
	var data := Save.read(path)
	if data.has("error"):
		Loading.done()
		return tr("Can't load: %s") % tr(data.error)
	if data.get("world") is Dictionary:
		World.load_state(data.world)
	Loading.step(tr("Loading your game"), 0.15)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.built_seed != World.world_seed:
		gen.build_seed(World.world_seed)  # the save is from another world: rebuild it before placing people
	var same_world := int(Save.number(data.get("world_builder"), 0)) == WorldGen.BUILDER
	if not same_world:  # an older game made this seed's world differently: its places and people don't line up any more
		for key: String in ["ledger", "politics", "population", "shipments", "order", "boats", "characters"]:
			data.erase(key)
	if gen:
		Loading.step(tr("Counting the islanders"), 0.25)
		gen.load_ledger(data.get("ledger"))
		gen.load_politics(data.get("politics"))
		Loading.step(tr("Naming everyone in the world"), 0.3)
		var pop_file := path + ".pop"
		gen.load_population(data.get("population"), FileAccess.get_file_as_bytes(pop_file) if FileAccess.file_exists(pop_file) else PackedByteArray())  # before the characters: bodies that must exist are made here
		Loading.step(tr("Raising pirate crews and the Marines"), 0.7)
		gen.load_shipments(data.get("shipments"))
		if gen.has_node("Wrecks"):
			gen.get_node("Wrecks").load_state(data.get("wrecks"))
		gen.load_order(data.get("order"))
		gen.load_trade(data.get("trade"))
	get_node("/root/Errands").bodies.load_state(data.get("bodies") if same_world else null)
	Loading.step(tr("Waking the townsfolk"), 0.85)
	Quests.load_state(data.quests if data.get("quests") is Dictionary else {})
	if data.has("boats"):
		_load_prizes(data.boats)
	for boat in get_tree().get_nodes_in_group("boat"):  # boats before the player (he may board one)
		var saved: Variant = data.get("boats", {}).get(boat.name)
		if saved is Dictionary:
			boat.load_state(saved)
	for npc in get_tree().get_nodes_in_group("npc"):
		var saved: Variant = data.get("characters", {}).get(npc.name)
		if saved is Dictionary:
			npc.load_state(saved)
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.has_meta("purse_of"):  # (a crew's man still standing about from before: what he had is back in its purse already)
			npc.coins = 0.0
			npc.remove_meta("purse_of")
	if gen:
		gen.Arms.again(gen)
	var player := get_tree().get_first_node_in_group("player")
	if player and data.get("player") is Dictionary:
		player.load_state(data.player)
		if not same_world:
			player._respawn()  # (where you stood may be sea or rock now)
	if gen and gen.population and DisplayServer.get_name() != "headless":
		gen.population.Tidy()  # (while the screen is still up)
	Loading.done()
	if not same_world:
		return tr("Loaded from an older version: the world was rebuilt. You keep yourself (coins, bag, skills, name), back at the start.")
	return tr("Loaded")


## Short on-screen message (also used by quests).
func announce(title: String, text: String) -> void:
	popups.append([title, text])
	if popups.size() > 4:
		popups.pop_front()


## A hint: a small card at the side, not the banner.
func hint(title: String, text: String) -> void:
	announce(title, text)
	popups[-1].append("tip")


func say(text: String) -> void:
	message = text
	_message_left = 3.0
