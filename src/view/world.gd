extends Node
## Autoload "World": the in-game clock and the world seed. Pauses with the game (conversations stop time).
## F3 toggles the debug overlay (drawn by hud.gd).

const Data := preload("res://src/sim/data.gd")
const WorldClock := preload("res://src/sim/world_clock.gd")
const Sailing := preload("res://src/sim/sailing.gd")

var config: Dictionary = Data.load_json("res://data/world.json")
var clock: WorldClock
var world_seed: int
var debug_overlay := false
var wind := Vector2(1, 0)  ## where the wind blows to (x, z); length = strength 0..1
var wind_locked := false  ## tests set a fixed wind
var cheated := false  ## the cheat console was used in this game (shown on the HUD, saved)
var met_people: Dictionary = {}  ## {id: {name, x, z, minutes}}: islanders you met whose body has gone (the map remembers them)
var seen: Dictionary = {}  ## {place id: what you saw there last time (population, stock, mood, unrest, ruler, color, minutes)}
var visited: Array[String] = ["start"]  ## places you've been (map + fast travel, src/sim/atlas.gd ids)


func _ready() -> void:
	reset()


func reset() -> void:
	world_seed = int(config.seed)
	clock = WorldClock.new(int(config.start_day), float(config.start_hour), float(config.game_minutes_per_second))
	seen = {}
	met_people = {}
	visited = ["start"]
	cheated = false


func _process(delta: float) -> void:
	clock.advance(delta)
	if not wind_locked:
		wind = Sailing.wind_at(world_seed, clock.minutes)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		debug_overlay = not debug_overlay


func save_state() -> Dictionary:
	return {"minutes": clock.minutes, "seed": world_seed, "visited": visited.duplicate(), "cheated": cheated, "seen": seen.duplicate(true), "met_people": met_people.duplicate(true)}


func load_state(data: Dictionary) -> void:
	var m: Variant = data.get("minutes")
	if m is float or m is int:
		clock.minutes = maxf(float(m), 0.0)
	var s: Variant = data.get("seed")
	if s is float or s is int:
		world_seed = int(s)
	cheated = data.get("cheated") == true
	seen = {}
	var saved_seen: Variant = data.get("seen")
	if saved_seen is Dictionary:
		for id: Variant in saved_seen:
			var v: Variant = saved_seen[id]
			if id is String and v is Dictionary and ["population", "stock", "mood", "minutes"].all(func(k: String) -> bool: return v.get(k) is float or v.get(k) is int) \
					and v.get("ruler") is String and v.get("color") is String:
				seen[id] = {"population": v.population, "stock": v.stock, "mood": v.mood, "unrest": v.get("unrest") == true,
					"ruler": v.ruler, "color": v.color, "minutes": v.minutes}
				var pr: Variant = v.get("prices")
				if pr is Dictionary and ["food", "timber", "iron", "cloth"].all(func(k: String) -> bool: return pr.get(k) is float or pr.get(k) is int):
					seen[id].prices = {"food": float(pr.food), "timber": float(pr.timber), "iron": float(pr.iron), "cloth": float(pr.cloth)}
	met_people = {}
	var saved_met: Variant = data.get("met_people")
	if saved_met is Dictionary:
		for id: Variant in saved_met:
			var v: Variant = saved_met[id]
			if id is String and v is Dictionary and v.get("name") is String and ["x", "z", "minutes"].all(func(k: String) -> bool: return v.get(k) is float or v.get(k) is int):
				met_people[id] = {"name": v.name, "x": float(v.x), "z": float(v.z), "minutes": float(v.minutes)}
	visited = ["start"]
	for id: Variant in data.get("visited", []) if data.get("visited") is Array else []:
		if id is String and not id in visited:
			visited.append(id)
