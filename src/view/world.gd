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
var visited: Array[String] = ["start"]  ## places you've been (map + fast travel, src/sim/atlas.gd ids)


func _ready() -> void:
	reset()


func reset() -> void:
	world_seed = int(config.seed)
	clock = WorldClock.new(int(config.start_day), float(config.start_hour), float(config.game_minutes_per_second))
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
	return {"minutes": clock.minutes, "seed": world_seed, "visited": visited.duplicate(), "cheated": cheated}


func load_state(data: Dictionary) -> void:
	var m: Variant = data.get("minutes")
	if m is float or m is int:
		clock.minutes = maxf(float(m), 0.0)
	var s: Variant = data.get("seed")
	if s is float or s is int:
		world_seed = int(s)
	cheated = data.get("cheated") == true
	visited = ["start"]
	for id: Variant in data.get("visited", []) if data.get("visited") is Array else []:
		if id is String and not id in visited:
			visited.append(id)
