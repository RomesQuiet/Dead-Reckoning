extends Node
## The game saves by itself (2026-12-28, developer: "auto saves everytime a fight is finished or a quest is completed, or the player
## arrives to another island or enters an important building or town"). Child of SaveGame. A wish waits for a calm moment; then the
## small things are copied over a few frames, the two big ones (the order, the known people) are read on worker threads, and another
## writes the files: a whole save on the game's own thread was a freeze of 0.7 to 1.4 s. Three files take turns.

const Save := preload("res://src/sim/save.gd")
const SLOTS := 3
const GAP := 20.0  ## seconds between two of them: what happens sooner is in the next one
const SAME_PLACE := 300.0  ## seconds before entering the same town again counts
const NPCS_A_FRAME := 45
const CALM := 20.0  ## metres to anybody who is after you

var on := DisplayServer.get_name() != "headless"  ## (tests turn it on)
var wish := ""  ## why a save is due ("" = none)
var made := 0  ## how many so far (tests)
var _since := GAP
var _look := 0.0
var _fought := 0.0
var _quiet := 0.0
var _island := "?"
var _places := {}  ## place -> seconds since you were last there
var _data := {}  ## the save being put together ({} = none)
var _copy := {}
var _npcs: Array = []
var _gen: Node = null
var _writing := -1
var _path := ""


func _saves() -> Node:
	return get_parent()


func ask(why: String) -> void:
	wish = why


func busy() -> bool:
	return not _data.is_empty() or _writing >= 0


func _process(delta: float) -> void:
	_since += delta
	if busy():
		_go_on()
		return
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if not on or p == null or get_tree().paused:
		return
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		_watch(p, 0.5)
	if wish != "" and _since >= GAP and calm(p):
		start(p)


# ---------------------------------------------------------------- when

func _watch(p: Node3D, delta: float) -> void:
	if _foes(p, 30.0) or not get_node("/root/Naval").fight.is_empty():
		_fought += delta
		_quiet = 0.0
	elif _fought > 0.0:
		_quiet += delta
		if _quiet >= 2.0:
			if _fought >= 1.5:
				ask("fight")
			_fought = 0.0
	for k: String in _places:
		_places[k] += delta
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.world.is_empty():
		return
	var island: String = gen.island_near(p.global_position)
	if island != "" and island != _island:
		if _island != "?":
			ask("island")
		else:
			for k: String in _here(gen, p, island):
				_places[k] = 0.0  # (where the game began or was loaded is no arrival)
		_island = island
	if p.get("_boat") != null:
		return
	for k: String in _here(gen, p, island):
		if float(_places.get(k, INF)) > SAME_PLACE:
			ask("place")
		_places[k] = 0.0


## The town and the important buildings (shipyard, Marine base, fortress, headquarters) you are in now.
func _here(gen: Node, p: Node3D, island: String) -> Array:
	var out: Array = []
	var town: Dictionary = gen.town_at(p.global_position)
	if not town.is_empty():
		out.append("%s/%s" % [island, town.get("name", "town")])
	var i: int = gen.island_index(island) if island != "" else -1
	if i >= 0:
		for s: Dictionary in gen.world.islands[i].get("sites", []):
			if Vector2(p.global_position.x - s.pos[0], p.global_position.z - s.pos[1]).length() < maxf(float(s.get("radius", 0.0)), 24.0):
				out.append("%s/%s/%d" % [island, s.kind, int(s.pos[0])])
	return out


func _foes(p: Node3D, reach: float) -> bool:
	return get_tree().get_nodes_in_group("enemy").any(func(n: Node3D) -> bool: return not n.get("sparring") and n.global_position.distance_to(p.global_position) < reach)


## A moment to come back to: alive, on your feet (or your deck), nobody after you.
func calm(p: Node3D) -> bool:
	if _saves().dying or p.health.current <= 0 or p.is_busy() or p.climb.active or p.stunned_left > 0.0 or p.grabbed_by != null:
		return false
	var boat: Node3D = p._boat
	if boat != null and boat.sinking >= 0.0 or boat == null and not p.is_on_floor():
		return false
	return get_node("/root/Naval").fight.is_empty() and not _foes(p, CALM)


# ---------------------------------------------------------------- how

func start(_p: Node3D) -> bool:
	_gen = get_tree().get_first_node_in_group("world_gen")
	if _gen and _gen.world.is_empty():
		_gen = null
	if _gen and (not _gen.save_ready() or not _gen._living_steps.is_empty()):
		return false  # (the world is in the middle of a sum: a few frames later)
	wish = ""
	_since = 0.0
	_path = _oldest()
	_npcs = get_tree().get_nodes_in_group("npc")
	_data = {"characters": {}}
	return true


func _oldest() -> String:
	var best := ""
	var when := INF
	for k in SLOTS:
		var path: String = _saves().slot_dir + "save_auto_%d.json" % (k + 1)
		var t := float(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else 0.0
		if t < when:
			when = t
			best = path
	return best


func _go_on() -> void:
	if _writing >= 0:
		if WorkerThreadPool.is_task_completed(_writing):
			_written()
		return
	if not _npcs.is_empty():
		for n: Variant in _npcs.slice(0, NPCS_A_FRAME):
			if is_instance_valid(n):
				_data.characters[n.name] = n.save_state().duplicate(true)  # (its own copy: the world goes on while it is written)
		_npcs = _npcs.slice(NPCS_A_FRAME)
		if _npcs.is_empty():
			var small: Dictionary = _saves().gather(true)
			small.characters = _data.characters
			_data = small
		return
	if _gen:
		if not is_instance_valid(_gen):
			_data = {}
			return
		if not _gen.save_done():
			return
		if _copy.is_empty():
			_gen.save_take(_data)
	for k: String in _data:  # a copy of the rest, one part a frame (all of it at once took 25 ms)
		if not _copy.has(k):
			_copy[k] = _data[k] if k == "characters" else (_data[k].duplicate(true) if _data[k] is Dictionary or _data[k] is Array else _data[k])
			return
	var data := _copy
	_copy = {}
	_data = {}
	_saves()._write_info(_path)
	var path := _path
	_writing = WorkerThreadPool.add_task(func() -> void: _saves().write_files(path, data), false, "autosave")


func _written() -> void:
	WorkerThreadPool.wait_for_task_completion(_writing)
	_writing = -1
	made += 1
	if _saves().message == "":
		_saves().say(tr("Autosaved"))


## Before a game is loaded or left: nothing half done.
func stop() -> void:
	wish = ""
	_data = {}
	_copy = {}
	_npcs = []
	_fought = 0.0
	_island = "?"
	_places = {}
	if _writing >= 0:
		_written()


func _exit_tree() -> void:
	if _writing >= 0:
		WorkerThreadPool.wait_for_task_completion(_writing)
		_writing = -1
