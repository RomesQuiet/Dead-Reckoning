extends Node
## Autoload "World": the in-game clock and the world seed. Pauses with the game (conversations stop time).
## F3 toggles the debug overlay (drawn by hud.gd).

const Data := preload("res://src/sim/data.gd")
const WorldClock := preload("res://src/sim/world_clock.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const Climate := preload("res://src/sim/sea_climate.gd")

var config: Dictionary = Data.load_json("res://data/world.json")
var clock: WorldClock
var world_seed: int
var debug_overlay := false
var wind := Vector2(1, 0)  ## where the wind blows to (x, z); length = strength 0..1
var mean_wind := Vector2(1, 0)  ## the wind here without gusts: the sea's waves answer to this (equals `wind` while locked)
var current := Vector2.ZERO  ## the sea current where the player is (m/s)
var storm := 0.0  ## 0..1: how deep in a storm the player is (the sea state and the sky follow)
var forced_current: Variant = null  ## tests: a fixed current everywhere (a Vector2)
var wind_locked := false  ## tests set a fixed wind (and no current)
var cheated := false  ## the cheat console was used in this game (shown on the HUD, saved)
var emptied := false  ## everyone is dead but you (ADR-009): you were told
var met_people: Dictionary = {}  ## {id: {name, x, z, minutes}}: islanders you met whose body has gone (the map remembers them)
var seen: Dictionary = {}  ## {place id: what you saw there last time (population, stock, mood, unrest, ruler, color, minutes)}
var towns_seen: Array[String] = []  ## settlements you set foot in, "<place id>#<number>": you can travel straight there
var sighted: Array[String] = []  ## places you have seen the shore of, ashore or sailing by (src/view/known.gd)
var visited: Array[String] = ["start"]  ## places you've been (map + fast travel, src/sim/atlas.gd ids)


func _ready() -> void:
	reset()


func reset() -> void:
	world_seed = int(config.seed)
	clock = WorldClock.new(int(config.start_day), float(config.start_hour), float(config.game_minutes_per_second))
	seen = {}
	met_people = {}
	visited = ["start"]
	sighted = []
	towns_seen = []
	cheated = false
	emptied = false


func _process(delta: float) -> void:
	clock.advance(delta)
	if not wind_locked:  # the wind and current where YOU are (they differ from place to place: see wind_at / current_at)
		var p := get_tree().get_first_node_in_group("player") as Node3D if is_inside_tree() else null
		var here := Vector2(p.global_position.x, p.global_position.z) if p else Vector2.ZERO
		# eased toward the value here, so a jump (a teleport, a time skip) glides over a couple of seconds, never snaps
		var ease := 1.0 - exp(-delta / 1.5)
		_blow = lerpf(_blow, front, 1.0 - exp(-delta / 12.0))
		wind = wind.lerp(_blown(Climate.wind_at(world_seed, here, clock.minutes)), ease)
		mean_wind = mean_wind.lerp(_blown(Climate.mean_wind_at(world_seed, here, clock.minutes)), ease)
		current = Climate.current_at(world_seed, here, clock.minutes)
		storm = lerpf(storm, Climate.storm_at(world_seed, here, clock.minutes), ease)
	else:
		mean_wind = wind


## The wind (blows to, length 0..1) at a point on the sea plane (x, z), now.
func wind_at(p: Vector2) -> Vector2:
	return wind if wind_locked else _blown(Climate.wind_at(world_seed, p, clock.minutes))


var front := 0.0  ## 0..1 how bad the weather here is (sky.gd): rain comes with wind, a thunderstorm with a lot of it
var _blow := 0.0


func _blown(w: Vector2) -> Vector2:
	if _blow < 0.01:
		return w
	return w.normalized() * maxf(minf(w.length() * (1.0 + 0.5 * _blow), maxf(w.length(), 1.0)), 0.75 * _blow)


## What a route is planned in: the sea's real weather at that time (minutes), or one fixed wind while tests/cheats lock it.
func weather_for(minutes: float) -> Variant:
	return wind if wind_locked else minutes


## The sea current (m/s) at a point on the sea plane, now. None while the wind is locked (tests, cheats).
func current_at(p: Vector2) -> Vector2:
	if forced_current != null:
		return forced_current
	return Vector2.ZERO if wind_locked else Climate.current_at(world_seed, p, clock.minutes)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		debug_overlay = not debug_overlay


func save_state() -> Dictionary:
	return {"minutes": clock.minutes, "seed": world_seed, "visited": visited.duplicate(), "sighted": sighted.duplicate(), "towns_seen": towns_seen.duplicate(), "cheated": cheated, "seen": seen.duplicate(true), "met_people": met_people.duplicate(true), "emptied": emptied}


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
	emptied = data.get("emptied") == true
	met_people = {}
	var saved_met: Variant = data.get("met_people")
	if saved_met is Dictionary:
		for id: Variant in saved_met:
			var v: Variant = saved_met[id]
			if id is String and v is Dictionary and v.get("name") is String and ["x", "z", "minutes"].all(func(k: String) -> bool: return v.get(k) is float or v.get(k) is int):
				met_people[id] = {"name": v.name, "x": float(v.x), "z": float(v.z), "minutes": float(v.minutes)}
	towns_seen = []
	for id: Variant in data.towns_seen if data.get("towns_seen") is Array else []:
		if id is String and not id in towns_seen:
			towns_seen.append(id)
	sighted = []
	for id: Variant in data.sighted if data.get("sighted") is Array else []:
		if id is String and not id in sighted:
			sighted.append(id)
	visited = ["start"]
	for id: Variant in data.get("visited", []) if data.get("visited") is Array else []:
		if id is String and not id in visited:
			visited.append(id)
