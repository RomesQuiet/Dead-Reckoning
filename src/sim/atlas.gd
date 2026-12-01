extends RefCounted
## Map + fast travel rules (M2.1c). Pure: the view (src/view/map_screen.gd) draws and acts.
## A place = an island you can discover and travel to: {"id", "name", "center": Vector2, "radius", "arrive": Vector2}.

## The hand-made starter islands of the TEST world (tests/fixtures/handmade_world.tscn + data/islands/layout.json).
const STARTER := [
	{"id": "start", "name": "Start Island", "center": [0, 0], "radius": 30, "arrive": [-16, -21]},
	{"id": "harbor", "name": "Harbor Isle", "center": [110, 0], "radius": 22, "arrive": [93, -8]},
	{"id": "far", "name": "Far Island", "center": [0, -110], "radius": 20, "arrive": [-8, -94]},
]
const TRAVEL_SPEED := 14.0  ## m/s: travel time = the time the sloop would take at full speed
const DISCOVER_MARGIN := 10.0  ## metres past an island's edge that still count as "being there"


## Every place: each generated island (arrive = its town; the real game's start island has id "start"),
## plus the hand-made starter islands in the test world.
static func places(generated_islands: Array, with_starter: bool = false) -> Array:
	var out: Array = []
	for p: Dictionary in STARTER if with_starter else []:
		out.append({"id": p.id, "name": p.name, "center": Vector2(p.center[0], p.center[1]), "radius": float(p.radius),
			"arrive": Vector2(p.arrive[0], p.arrive[1])})
	for i in generated_islands.size():
		var isl: Dictionary = generated_islands[i]
		var town: Dictionary = isl.towns[0]
		out.append({"id": isl.get("id", "gen_%d" % i), "name": isl.name, "center": Vector2(isl.pos[0], isl.pos[1]), "radius": float(isl.radius),
			"arrive": Vector2(town.pos[0], town.pos[1]), "biome": isl.get("biome", ""), "culture_name": isl.get("culture_name", "")})
	return out


## The place this point is on (or right next to), or "" at sea.
static func place_at(places_list: Array, point: Vector2) -> String:
	for p: Dictionary in places_list:
		if point.distance_to(p.center) <= p.radius + DISCOVER_MARGIN:
			return p.id
	return ""


static func by_id(places_list: Array, id: String) -> Dictionary:
	for p: Dictionary in places_list:
		if p.id == id:
			return p
	return {}


## Game minutes a trip takes (1 real second = 1 game minute, data/world.json).
static func travel_minutes(from: Vector2, to: Vector2) -> float:
	return from.distance_to(to) / TRAVEL_SPEED


## Why you can't fast travel right now ("" = you can).
static func travel_blocked(destination_known: bool, enemy_near: bool, busy: bool) -> String:
	if not destination_known:
		return "You haven't been there yet."
	if enemy_near:
		return "You can't travel with enemies nearby."
	if busy:
		return "You can't travel right now."
	return ""


## "Day 3 14:20, 2 h ago" style text for when you last saw someone.
static func seen_text(seen_minutes: float, now_minutes: float) -> String:
	var day := int(seen_minutes / 1440.0) + 1
	var minute := int(seen_minutes) % 1440
	var ago := now_minutes - seen_minutes
	var ago_text := "just now" if ago < 2.0 else ("%d min ago" % int(ago) if ago < 60.0 else ("%d h ago" % int(ago / 60.0) if ago < 1440.0 else "%d days ago" % int(ago / 1440.0)))
	return "Day %d %02d:%02d, %s" % [day, minute / 60, minute % 60, ago_text]
