extends Control
signal closed  ## the game menu's Map tab comes back to the menu when this fires
## Map + fast travel (M2.1c). M / controller Back opens it (the world pauses). Shows every island (named once
## you've been there, grey before), you, your boat, and the people you've met where you last saw them.
## Up/down picks a place (the chart flies there), Enter travels there (places you've been only), Esc / M closes.
## The chart's camera is src/sim/map_view.gd (ADR-006): wheel / Q / E / right stick zoom, drag / WASD / left stick pan, Space centres on you.
## Rules: src/sim/atlas.gd. Visited places live in World.visited (saved).

const Atlas := preload("res://src/sim/atlas.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const MapView := preload("res://src/sim/map_view.gd")
const WHEEL_STEP := 0.8  ## one wheel notch = this much closer (or 1 / this farther)
const ZOOM_RATE := 1.8  ## octaves per second with a key or the stick held
const OPEN_MPP := 25.0  ## the chart opens on you at this zoom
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
var view := MapView.new()  ## the chart's camera
var _c: Control  ## the chart itself (clips what spills past its frame)
var _dragging := false
var _built_seed := -2
var _check_left := 0.0
var _note := ""  ## why travel failed, shown in the list
var _towns := {}  ## {island name: {streets: [path props], walls: [wall props], houses: [house props]}}, per world
var _coasts := {}  ## {island name: PackedVector2Array of its coastline (world x/z)}: measured once, for islands you've been to


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # (mouse events reach _unhandled_input: wheel zoom, drag)
	_c = Control.new()
	_c.name = "Chart"
	_c.clip_contents = true
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_chart)
	add_child(_c)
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
		_fit_chart()
		var pan := Input.get_vector("map_pan_left", "map_pan_right", "map_pan_up", "map_pan_down")
		if pan != Vector2.ZERO:
			view.pan(pan, delta)
		var zoom := Input.get_axis("map_zoom_out", "map_zoom_in")
		if zoom != 0.0:
			view.zoom_at(view.size / 2.0, pow(0.5, zoom * ZOOM_RATE * delta))
		view.step(delta)
		queue_redraw()
		_c.queue_redraw()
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
	elif not event is InputEventJoypadMotion and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):  # (the left stick pans: only keys and the D-pad pick)
		_selected = posmod(_selected + (1 if event.is_action_pressed("ui_down") else -1), places.size())
		_note = ""
		_fly_to(places[_selected])
	elif event.is_action_pressed("ui_accept"):
		_note = travel(places[_selected].id)
	elif event.is_action_pressed("map_center"):
		_center_on_player(-1.0)
	elif event is InputEventMouseButton and (event.is_action_pressed("map_wheel_in") or event.is_action_pressed("map_wheel_out")):
		var at := _chart_point(event.position)
		if _over_chart(at):
			view.zoom_at(at, WHEEL_STEP if event.is_action_pressed("map_wheel_in") else 1.0 / WHEEL_STEP)
	elif event is InputEventMouseButton and event.is_action("map_drag"):
		_dragging = event.is_pressed() and _over_chart(_chart_point((event as InputEventMouseButton).position))
	elif event is InputEventMouseMotion and _dragging:
		view.drag((event as InputEventMouseMotion).relative)
	else:
		return
	get_viewport().set_input_as_handled()


## Screen (viewport) point -> the chart's own pixels.
func _chart_point(p: Vector2) -> Vector2:
	return _c.get_global_transform().affine_inverse() * p


func _over_chart(local: Vector2) -> bool:
	return Rect2(Vector2.ZERO, _c.size).has_point(local)


func _fit_chart() -> void:
	var r := _map_rect()
	_c.position = r.position
	_c.size = r.size
	view.size = r.size


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


## The camera on you (at `m` metres per pixel; -1 keeps the zoom).
func _center_on_player(m: float) -> void:
	var player := _player()
	view.focus(Vector2(player.global_position.x, player.global_position.z) if player else Vector2.ZERO, m)


## A place picked in the list: fly there, close enough to see the whole island (never farther out than now).
func _fly_to(place: Dictionary) -> void:
	view.focus(place.center, minf(view.goal_mpp, maxf(float(place.radius) * 2.6 / maxf(minf(view.size.x, view.size.y), 1.0), 6.0)))


## Looks at you from `m` metres per pixel at once (the whole sea when m is big). Probes and tests use this.
func show_zoom(m: float) -> void:
	_fit_chart()
	var player := _player()
	view.snap(Vector2(player.global_position.x, player.global_position.z) if player and m < view.max_mpp() * 0.9 else Vector2.ZERO, m)


func open() -> void:
	_refresh_places()
	_note = ""
	_fit_chart()
	var player := _player()
	view.snap(Vector2(player.global_position.x, player.global_position.z) if player else Vector2.ZERO, OPEN_MPP)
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


## World (x, z) -> the chart's own pixels (the camera: view = src/sim/map_view.gd).
func _to_screen(p: Vector2) -> Vector2:
	return view.to_screen(p)


## The page: backdrop, paper frame, sea, the list page. The chart's contents are drawn by _draw_chart.
func _draw() -> void:
	var r := _map_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.02, 0.7))
	draw_rect(r.grow(10), PARCH)  # the chart's paper frame
	draw_rect(r.grow(10), BRASS, false, 3.0)
	draw_rect(Rect2(r.end.x + 14, r.position.y - 10, size.x - r.end.x - 34, r.size.y + 20), PARCH)  # the page for the lists
	draw_rect(Rect2(r.end.x + 14, r.position.y - 10, size.x - r.end.x - 34, r.size.y + 20), BRASS, false, 3.0)
	_draw_lists(get_theme_default_font(), Vector2(r.end.x + 30, 44))


func _draw_chart() -> void:
	var r := Rect2(Vector2.ZERO, _c.size)
	var scale := view.scale()
	_c.draw_rect(r, SEA)
	_c.draw_arc(_to_screen(Vector2.ZERO), MapView.SEA_R * 0.996 * scale, 0, TAU, 128, Color(0.1, 0.1, 0.15), 6.0)  # the storm wall
	var font := get_theme_default_font()
	var names := view.weight(MapView.BANDS[0] * 2.0)  # (every island's name shows up well before the towns do)
	for i in places.size():
		var p: Dictionary = places[i]
		var c := _to_screen(p.center)
		var reach: float = float(p.radius) * scale
		if not r.grow(reach + 4.0).has_point(c):
			continue
		var known: bool = p.id in World.visited
		var fill := LAND if known else UNKNOWN
		if known and World.seen.get(p.id, {}).get("color", "") != "":
			fill = Color(World.seen[p.id].color)  # who ruled it when you were last there
		var coast := _coast_of(p.name) if known else PackedVector2Array()
		if coast.size() >= 3 and reach > 3.0:  # the real coastline, with its rivers and lakes
			var pts := PackedVector2Array()
			for v in coast:
				pts.append(_to_screen(v))
			_c.draw_colored_polygon(pts, fill)
			_draw_water(p.name)
		else:
			_c.draw_circle(c, maxf(reach, 3.0), fill)
		if i == _selected:
			_c.draw_arc(c, maxf(reach, 3.0) + 4.0, 0, TAU, 32, Color.YELLOW, 2.0)
		if known or names > 0.0:
			var at := c + Vector2(6, -6)
			if reach > 40.0:  # big on screen: the name sits in the island, not off to one side
				at = c + Vector2(-p.name.length() * 3.4, 4.0)
			_c.draw_string(font, at, p.name if known else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 1.0 if known else names))
	_draw_towns(font, r, scale)
	for npc: Node in get_tree().get_nodes_in_group("npc"):  # people you've met, where you last saw them
		if npc.met() and npc.last_seen_minutes >= 0.0:
			var s := _to_screen(Vector2(npc.last_seen_pos.x, npc.last_seen_pos.z))
			if r.has_point(s):
				_c.draw_circle(s, 3.0, Color.ORANGE)
				_c.draw_string(font, s + Vector2(5, 12), npc.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.ORANGE)
	for id: String in World.met_people:  # islanders you met whose body has gone: where you last saw them
		var m: Dictionary = World.met_people[id]
		var s := _to_screen(Vector2(m.x, m.z))
		if r.has_point(s):
			_c.draw_circle(s, 3.0, Color.ORANGE)
			_c.draw_string(font, s + Vector2(5, 12), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.ORANGE)
	for m: Dictionary in Quests.markers():  # where someone told you to go
		var s := _to_screen(Vector2(m.pos.x, m.pos.z))
		if r.has_point(s):
			_c.draw_line(s + Vector2(-6, -6), s + Vector2(6, 6), Color.YELLOW, 3.0)
			_c.draw_line(s + Vector2(-6, 6), s + Vector2(6, -6), Color.YELLOW, 3.0)
			_c.draw_string(font, s + Vector2(8, -6), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.YELLOW)
	var boat := get_tree().get_first_node_in_group("boat") as Node3D
	if boat:
		_c.draw_circle(_to_screen(Vector2(boat.global_position.x, boat.global_position.z)), 4.0, Color("#8b5a2b"))
	var player := _player()
	if player:
		var pp := _to_screen(Vector2(player.global_position.x, player.global_position.z))
		_edge_marker(r, pp, font)
	_c.draw_string(font, Vector2(8, r.size.y - 8), tr("%s m per pixel") % ("%.1f" % view.mpp if view.mpp < 10.0 else str(int(view.mpp))), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))


## You: a red dot; off the chart, an arrow on its edge pointing back at you (Space centres on you).
func _edge_marker(r: Rect2, pp: Vector2, font: Font) -> void:
	if r.grow(-10.0).has_point(pp):
		_c.draw_circle(pp, 5.0, Color.RED)
		_c.draw_string(font, pp + Vector2(7, 4), tr("You"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.RED)
		return
	var from := r.get_center()
	var dir := (pp - from).normalized()
	var tip := from + dir * (minf(r.size.x, r.size.y) / 2.0 - 14.0)
	var side := dir.orthogonal() * 7.0
	_c.draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 6.0 + side, tip - dir * 6.0 - side]), Color.RED)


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
	var scale := view.scale()
	for isl: Dictionary in gen.world.islands:
		if isl.name != island_name:
			continue
		for river: Dictionary in isl.get("rivers", []):
			var line := PackedVector2Array()
			for pt: Array in river.pts:
				line.append(_to_screen(Vector2(pt[0], pt[1])))
			_c.draw_polyline(line, blue, maxf(float(river.pts[-1][3]) * scale, 1.5))
		for lake: Dictionary in isl.get("lakes", []):
			_c.draw_circle(_to_screen(Vector2(lake.pos[0], lake.pos[1])), maxf(float(lake.r) * scale, 2.0), blue)


## Close up, the islands you've been to show their settlements (names), and closer still their streets, walls and
## houses, with the street names (you've walked them: the signs told you). Never an island you haven't seen.
func _draw_towns(font: Font, r: Rect2, scale: float) -> void:
	var dots := view.weight(MapView.BANDS[0])  # archipelago and closer: settlements appear as dots
	if dots <= 0.0:
		return
	var gen := _gen()
	if gen == null:
		return
	var seen_world := view.world_rect()
	var labels := view.weight(MapView.BANDS[1] * 1.6)  # island band: their names
	var streets := view.weight(MapView.BANDS[2])  # street band: streets, walls, houses
	var street_names := view.weight(1.0)
	for i in places.size():
		var place: Dictionary = places[i]
		if not place.id in World.visited or not _towns.has(place.name) or not seen_world.grow(float(place.radius)).has_point(place.center):
			continue
		var layer: Dictionary = _towns[place.name]
		if streets > 0.0:
			var tint := Color(1, 1, 1, streets)
			for h: Dictionary in layer.houses:
				var c := _to_screen(Vector2(h.pos[0], h.pos[1]))
				if r.grow(20).has_point(c):
					var box := TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot))
					var pts := PackedVector2Array()
					for v in box:
						pts.append(_to_screen(v))
					_c.draw_colored_polygon(pts, Color("#8a5a3a") * tint)
			var named := {}  # the longest piece of each street carries its name
			for st: Dictionary in layer.streets:
				var a := _to_screen(Vector2(st.from[0], st.from[1]))
				var b := _to_screen(Vector2(st.to[0], st.to[1]))
				if r.has_point(a) or r.has_point(b):
					_c.draw_line(a, b, PARCH * tint, maxf(float(st.width) * scale, 1.5))
					if not named.has(st.street) or a.distance_to(b) > named[st.street][1]:
						named[st.street] = [(a + b) / 2.0, a.distance_to(b)]
			for w: Dictionary in layer.walls:
				var a := _to_screen(Vector2(w.from[0], w.from[1]))
				var b := _to_screen(Vector2(w.to[0], w.to[1]))
				if r.has_point(a) or r.has_point(b):
					_c.draw_line(a, b, Color("#3a3530") * tint, maxf(float(w.thick) * scale, 2.0))
			if street_names > 0.0:
				for street: String in named:
					var at: Vector2 = named[street][0]
					_c.draw_string(font, at + Vector2(-street.length() * 2.6, 4), street, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK * Color(1, 1, 1, street_names))
		for isl: Dictionary in gen.world.islands:
			if isl.name != place.name:
				continue
			for town: Dictionary in isl.get("towns", []):
				var c := _to_screen(Vector2(town.pos[0], town.pos[1]))
				if not r.has_point(c) or town.get("name", "") == "":
					continue
				if labels <= 0.0 or streets >= 1.0 and float(town.radius) * scale > 60.0:
					_c.draw_circle(c, 3.0, Color(RUST, dots))  # (a dot until the name fits; right over a big town the streets say it)
					continue
				var label := "%s (%s)" % [town.name, tr(String(town.get("rank", "")))]
				var ink := Color.WHITE.lerp(RUST, streets)
				ink.a = labels
				_c.draw_string(font, c + Vector2(-label.length() * 3.2, -float(town.radius) * scale - 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if streets < 0.5 else 16, ink)


func _draw_lists(font: Font, at: Vector2) -> void:
	var line := 22.0
	var y := at.y
	draw_string(font, Vector2(at.x, y), tr("PLACES  (Enter: travel, wheel/Q/E: zoom, WASD/drag: move, Space: centre, M: close)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RUST)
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
