extends Control
signal closed  ## the game menu's Map tab comes back to the menu when this fires
## Map + fast travel (M2.1c). M / controller Back opens it (the world pauses). Shows every island (named once
## you've been there, grey before), you, your boat, and the people you've met where you last saw them.
## Up/down picks a place, Enter travels there (places you've been only), E zooms, Esc / M closes.
## Rules: src/sim/atlas.gd. Visited places live in World.visited (saved).

const Atlas := preload("res://src/sim/atlas.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const ZOOMS := [1.0, 20.0, 100.0, 300.0]  ## 1 = the whole sea; higher = closer around you (40+: streets of towns you've been to)
const TownPlan := preload("res://src/sim/town_plan.gd")
## The chart: a parchment-framed sea chart with a parchment page for the lists (ship's-log look, ui_theme.gd).
const SEA := Color("#2f6a8a")
const LAND := Color("#7fa05a")
const UNKNOWN := Color(0.85, 0.8, 0.65, 0.55)
const PARCH := Color("#e8dbbb")
const BRASS := Color("#b8893b")
const INK := Color("#2b1d12")
const RUST := Color("#8a3b1e")
const ENEMY_RANGE := 30.0

var places: Array = []
var _selected := 0
var _zoom := 0
var _built_seed := -2
var _check_left := 0.0
var _note := ""  ## why travel failed, shown in the list
var _towns := {}  ## {island name: {streets: [path props], walls: [wall props], houses: [house props]}}, per world
var _coasts := {}  ## {island name: PackedVector2Array of its coastline (world x/z)}: measured once, for islands you've been to


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_to_group("map_screen")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _refresh_places() -> void:
	var gen := _gen()
	var seed: int = gen.built_seed if gen else -1
	if seed != _built_seed:
		places = Atlas.places(gen.world.islands if gen else [], gen == null or not gen.generate_start)
		_built_seed = seed
		_towns = {}
		_coasts = {}
		if gen:  # each island's streets, walls and houses, for the close zooms (built once per world)
			var island_of_tag := {}
			for isl: Dictionary in gen.world.islands:
				_towns[isl.name] = {"streets": [], "walls": [], "houses": []}
				for town: Dictionary in isl.get("towns", []):
					island_of_tag[town.get("streets_key", "")] = isl.name
			for prop: Dictionary in gen.world.props:
				var tag := ""
				match prop.type:
					"path", "wall":
						tag = prop.get("town", "")
					"house":
						tag = String(prop.name).trim_prefix("GenHouse").rsplit("_", true, 1)[0]
				if island_of_tag.has(tag):
					_towns[island_of_tag[tag]][prop.type.replace("path", "street") + "s"].append(prop)


func _process(delta: float) -> void:
	_refresh_places()
	if visible:
		queue_redraw()
		return
	_check_left -= delta
	if _check_left > 0.0 or get_tree().paused:
		return
	_check_left = 0.5
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var here := Atlas.place_at(places, Vector2(player.global_position.x, player.global_position.z))
	if here != "" and not here in World.visited:
		World.visited.append(here)
		SaveGame.say(tr("Discovered: %s") % Atlas.by_id(places, here).name)
	var gen := _gen()
	if here != "" and gen and gen.ledger.has(here):  # you're there: you see how it is (the map keeps it when you leave)
		var r: Dictionary = gen.ledger[here]
		var ruler: Dictionary = gen.ruler_of(r)
		World.seen[here] = {"population": r.population, "stock": Ledger.stock(r), "mood": r.mood, "unrest": r.unrest,
			"ruler": ruler.get("name", ""), "color": ruler.get("color", ""), "minutes": World.clock.minutes,
			"prices": {"food": Ledger.price(r), "timber": Market.price(r, "timber"), "iron": Market.price(r, "iron"), "cloth": Market.price(r, "cloth")}}


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		if event.is_action_pressed("map") and not get_tree().paused:
			open()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") or event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		_selected = posmod(_selected + (1 if event.is_action_pressed("ui_down") else -1), places.size())
		_note = ""
	elif event.is_action_pressed("ui_accept"):
		_note = travel(places[_selected].id)
	elif event.is_action_pressed("interact"):
		_zoom = (_zoom + 1) % ZOOMS.size()
	else:
		return
	get_viewport().set_input_as_handled()


func open() -> void:
	_refresh_places()
	_note = ""
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func is_open() -> bool:
	return visible


## Fast travel. Returns "" on success, or the reason it can't (shown on the map).
## Your boat comes with you and is tied up at the nearest dock; friends following you come too.
## Time passes as if you'd sailed there at full speed.
func travel(id: String) -> String:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var place := Atlas.by_id(places, id)
	if player == null or place.is_empty():
		return tr("Unknown place.")
	var enemy_near := false
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):
		enemy_near = enemy_near or e.global_position.distance_to(player.global_position) < ENEMY_RANGE
	var why := Atlas.travel_blocked(id in World.visited, enemy_near, player.is_busy() or SaveGame.dying)
	if why != "":
		return tr(why)
	return arrive_at(place, true)


## Puts you (and your boat, and followers) at a place. Fast travel checks first; the cheat console doesn't.
func arrive_at(place: Dictionary, pass_time: bool) -> String:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var from := Vector2(player.global_position.x, player.global_position.z)
	var arrive: Vector2 = place.arrive
	if player._boat:
		player._toggle_boat()  # step off; the boat is moved below
	var y := _ground_y(arrive)
	var followers: Array = get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.following)
	player.global_position = Vector3(arrive.x, y + 1.0, arrive.y)
	player.velocity = Vector3.ZERO
	var boat := get_tree().get_first_node_in_group("boat") as Node3D
	var dock := _nearest_dock(arrive)
	if boat and dock:
		player.global_position = player.moor_at_dock(boat, dock) + Vector3.UP * 0.2
	for i in followers.size():
		followers[i].global_position = player.global_position + Vector3(1.5 + i, 0.5, 1.5)
		followers[i].velocity = Vector3.ZERO
	var minutes := Atlas.travel_minutes(from, Vector2(player.global_position.x, player.global_position.z)) if pass_time else 0.0
	World.clock.minutes += minutes
	if visible:
		close()
	get_tree().get_first_node_in_group("player").gain_xp("voyage")
	SaveGame.say(tr("Travelled to %s (%d h %02d min at sea).") % [place.name, int(minutes / 60.0), int(minutes) % 60])
	return ""


## Ground height where you arrive: generated islands from the terrain (and make sure it's built), starter islands are flat at 0.
func _ground_y(point: Vector2) -> float:
	var gen := _gen()
	if gen and gen.terrain and gen.terrain.terrain.island_at(point.x, point.y) != -1:
		gen.terrain.stream_around(point, 999)  # solid ground before you land on it
		return maxf(gen.terrain.terrain.height(point.x, point.y), 0.0)
	return 0.0


func _nearest_dock(point: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := 150.0  # only a dock that belongs to this place (generated docks sit ~85 m from the town)
	for dock: Node3D in get_tree().get_nodes_in_group("dock"):
		var d := Vector2(dock.global_position.x, dock.global_position.z).distance_to(point)
		if d < best_d:
			best = dock
			best_d = d
	return best


# --- Drawing -----------------------------------------------------------------------------------------

func _map_rect() -> Rect2:
	return Rect2(Vector2(20, 20), Vector2(size.y - 40, size.y - 40))


## World (x, z) -> screen. Zoom 1 shows the whole sea; closer zooms centre on the player.
func _to_screen(p: Vector2) -> Vector2:
	var r := _map_rect()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var center := Vector2.ZERO
	if ZOOMS[_zoom] > 1.0 and player:
		center = Vector2(player.global_position.x, player.global_position.z)
	var scale: float = r.size.x / (2.0 * 50700.0) * ZOOMS[_zoom]
	return r.get_center() + (p - center) * scale


func _draw() -> void:
	var r := _map_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.02, 0.7))
	draw_rect(r.grow(10), PARCH)  # the chart's paper frame
	draw_rect(r.grow(10), BRASS, false, 3.0)
	draw_rect(r, SEA)
	draw_rect(Rect2(r.end.x + 14, r.position.y - 10, size.x - r.end.x - 34, r.size.y + 20), PARCH)  # the page for the lists
	draw_rect(Rect2(r.end.x + 14, r.position.y - 10, size.x - r.end.x - 34, r.size.y + 20), BRASS, false, 3.0)
	draw_arc(_to_screen(Vector2.ZERO), 50500.0 * r.size.x / (2.0 * 50700.0) * ZOOMS[_zoom], 0, TAU, 128, Color(0.1, 0.1, 0.15), 6.0)  # the storm wall
	var font := get_theme_default_font()
	var scale: float = r.size.x / (2.0 * 50700.0) * ZOOMS[_zoom]
	for i in places.size():
		var p: Dictionary = places[i]
		var c := _to_screen(p.center)
		if not r.has_point(c):
			continue
		var known: bool = p.id in World.visited
		var fill := LAND if known else UNKNOWN
		var gen := _gen()
		if known and World.seen.get(p.id, {}).get("color", "") != "":
			fill = Color(World.seen[p.id].color)  # who ruled it when you were last there
		var coast := _coast_of(p.name) if known else PackedVector2Array()
		if coast.size() >= 3 and p.radius * scale > 3.0:  # the real coastline, with its rivers and lakes
			var pts := PackedVector2Array()
			for v in coast:
				pts.append(_to_screen(v))
			draw_colored_polygon(pts, fill)
			_draw_water(p.name)
		else:
			draw_circle(c, maxf(p.radius * scale, 3.0), fill)
		if i == _selected:
			draw_arc(c, maxf(p.radius * scale, 3.0) + 4.0, 0, TAU, 32, Color.YELLOW, 2.0)
		draw_string(font, c + Vector2(6, -6), p.name if known else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	_draw_towns(font, r, scale)
	for npc: Node in get_tree().get_nodes_in_group("npc"):  # people you've met, where you last saw them
		if npc.met() and npc.last_seen_minutes >= 0.0:
			var s := _to_screen(Vector2(npc.last_seen_pos.x, npc.last_seen_pos.z))
			if r.has_point(s):
				draw_circle(s, 3.0, Color.ORANGE)
				draw_string(font, s + Vector2(5, 12), npc.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.ORANGE)
	for id: String in World.met_people:  # islanders you met whose body has gone: where you last saw them
		var m: Dictionary = World.met_people[id]
		var s := _to_screen(Vector2(m.x, m.z))
		if r.has_point(s):
			draw_circle(s, 3.0, Color.ORANGE)
			draw_string(font, s + Vector2(5, 12), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.ORANGE)
	for m: Dictionary in Quests.markers():  # where someone told you to go
		var s := _to_screen(Vector2(m.pos.x, m.pos.z))
		if r.has_point(s):
			draw_line(s + Vector2(-6, -6), s + Vector2(6, 6), Color.YELLOW, 3.0)
			draw_line(s + Vector2(-6, 6), s + Vector2(6, -6), Color.YELLOW, 3.0)
			draw_string(font, s + Vector2(8, -6), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.YELLOW)
	var boat := get_tree().get_first_node_in_group("boat") as Node3D
	if boat:
		draw_circle(_to_screen(Vector2(boat.global_position.x, boat.global_position.z)), 4.0, Color("#8b5a2b"))
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		var pp := _to_screen(Vector2(player.global_position.x, player.global_position.z))
		draw_circle(pp, 5.0, Color.RED)
		draw_string(font, pp + Vector2(7, 4), tr("You"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.RED)
	_draw_lists(font, Vector2(r.end.x + 30, 44))


## An island's coastline: from each of 72 directions, walk in from the sea to the first land.
func _coast_of(island_name: String) -> PackedVector2Array:
	if _coasts.has(island_name):
		return _coasts[island_name]
	var out := PackedVector2Array()
	var gen := _gen()
	if gen and gen.terrain:
		for isl: Dictionary in gen.world.islands:
			if isl.name != island_name:
				continue
			var c := Vector2(isl.pos[0], isl.pos[1])
			var far := float(isl.radius) * 1.25
			for k in 72:
				var dir := Vector2.from_angle(TAU * k / 72.0)
				var at := c
				for n in 48:
					var q := c + dir * far * (1.0 - n / 48.0)
					if gen.terrain.terrain.height(q.x, q.y) > 0.0:
						at = q
						break
				out.append(at)
	_coasts[island_name] = out
	return out


func _draw_water(island_name: String) -> void:
	var gen := _gen()
	var blue := Color("#3f7fae")
	var scale: float = _map_rect().size.x / (2.0 * 50700.0) * ZOOMS[_zoom]
	for isl: Dictionary in gen.world.islands:
		if isl.name != island_name:
			continue
		for river: Dictionary in isl.get("rivers", []):
			var line := PackedVector2Array()
			for pt: Array in river.pts:
				line.append(_to_screen(Vector2(pt[0], pt[1])))
			draw_polyline(line, blue, maxf(float(river.pts[-1][3]) * scale, 1.5))
		for lake: Dictionary in isl.get("lakes", []):
			draw_circle(_to_screen(Vector2(lake.pos[0], lake.pos[1])), maxf(float(lake.r) * scale, 2.0), blue)


## Close up, the islands you've been to show their settlements (names), and closer still their streets, walls and
## houses, with the street names (you've walked them: the signs told you). Never an island you haven't seen.
func _draw_towns(font: Font, r: Rect2, scale: float) -> void:
	if ZOOMS[_zoom] < 20.0:
		return
	var gen := _gen()
	if gen == null:
		return
	for i in places.size():
		var place: Dictionary = places[i]
		if not place.id in World.visited or not _towns.has(place.name):
			continue
		var layer: Dictionary = _towns[place.name]
		if ZOOMS[_zoom] >= 100.0:
			for h: Dictionary in layer.houses:
				var c := _to_screen(Vector2(h.pos[0], h.pos[1]))
				if r.grow(20).has_point(c):
					var box := TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot))
					var pts := PackedVector2Array()
					for v in box:
						pts.append(_to_screen(v))
					draw_colored_polygon(pts, Color("#8a5a3a"))
			var named := {}  # the longest piece of each street carries its name
			for st: Dictionary in layer.streets:
				var a := _to_screen(Vector2(st.from[0], st.from[1]))
				var b := _to_screen(Vector2(st.to[0], st.to[1]))
				if r.has_point(a) or r.has_point(b):
					draw_line(a, b, PARCH, maxf(float(st.width) * scale, 1.5))
					if not named.has(st.street) or a.distance_to(b) > named[st.street][1]:
						named[st.street] = [(a + b) / 2.0, a.distance_to(b)]
			for w: Dictionary in layer.walls:
				var a := _to_screen(Vector2(w.from[0], w.from[1]))
				var b := _to_screen(Vector2(w.to[0], w.to[1]))
				if r.has_point(a) or r.has_point(b):
					draw_line(a, b, Color("#3a3530"), maxf(float(w.thick) * scale, 2.0))
			if ZOOMS[_zoom] >= 300.0:
				for street: String in named:
					var at: Vector2 = named[street][0]
					draw_string(font, at + Vector2(-street.length() * 2.6, 4), street, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
		for isl: Dictionary in gen.world.islands:
			if isl.name != place.name:
				continue
			for town: Dictionary in isl.get("towns", []):
				var c := _to_screen(Vector2(town.pos[0], town.pos[1]))
				if r.has_point(c) and town.get("name", "") != "":
					var label := "%s (%s)" % [town.name, tr(String(town.get("rank", "")))]
					draw_string(font, c + Vector2(-label.length() * 3.2, -float(town.radius) * scale - 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if ZOOMS[_zoom] < 100.0 else 16, Color.WHITE if ZOOMS[_zoom] < 100.0 else RUST)


func _draw_lists(font: Font, at: Vector2) -> void:
	var line := 22.0
	var y := at.y
	draw_string(font, Vector2(at.x, y), tr("PLACES  (Enter: travel, E: zoom, M: close)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RUST)
	y += line
	for i in places.size():
		var p: Dictionary = places[i]
		var known: bool = p.id in World.visited
		var text: String = ("▶ " if i == _selected else "   ") + (p.name if known else tr("??? (not visited)"))
		if known and p.has("biome"):  # what you saw: the land and the kind of town (diversity)
			text += "  (%s%s)" % [tr(String(p.biome)), ", " + tr(String(p.culture_name)) if p.get("culture_name", "") != "" else ""]
		var gen := _gen()
		if known and World.seen.has(p.id):  # what you SAW there, last time (nobody tells the map what changed since)
			var r: Dictionary = World.seen[p.id]
			text += "   " + tr("pop %d · food %d days · mood %d%%%s") % [r.population, int(r.stock), int(r.mood * 100.0), tr(" · UNREST") if r.unrest else ""]
			text += "   " + (tr("ruled by %s") % r.ruler if r.ruler != "" else tr("free"))
			if r.has("prices"):
				text += "   " + tr("meal %d · timber %d · iron %d · cloth %d") % [r.prices.food, r.prices.timber, r.prices.iron, r.prices.cloth]
			text += "   " + tr("(seen %s)") % Atlas.seen_text(r.minutes, World.clock.minutes)
		draw_string(font, Vector2(at.x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#1d4f7a") if i == _selected else (INK if known else Color("#8b7b5a")))
		y += line
	if _note != "":
		draw_string(font, Vector2(at.x, y), _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#a02a10"))
		y += line
	y += line
	draw_string(font, Vector2(at.x, y), tr("PEOPLE YOU'VE MET (last seen)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RUST)
	y += line
	for npc: Node in get_tree().get_nodes_in_group("npc"):
		if npc.met() and npc.last_seen_minutes >= 0.0:
			var where := Atlas.place_at(places, Vector2(npc.last_seen_pos.x, npc.last_seen_pos.z))
			var place_name: String = Atlas.by_id(places, where).get("name", tr("at sea"))
			draw_string(font, Vector2(at.x, y), "%s: %s, %s" % [npc.display_name, place_name, Atlas.seen_text(npc.last_seen_minutes, World.clock.minutes)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#5a3a1e"))
			y += line
	for id: String in World.met_people:
		var m: Dictionary = World.met_people[id]
		var where := Atlas.place_at(places, Vector2(m.x, m.z))
		draw_string(font, Vector2(at.x, y), "%s: %s, %s" % [m.name, Atlas.by_id(places, where).get("name", tr("at sea")), Atlas.seen_text(m.minutes, World.clock.minutes)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#5a3a1e"))
		y += line
