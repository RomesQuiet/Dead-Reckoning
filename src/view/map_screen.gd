extends Control
signal closed  ## the game menu's Map tab comes back to the menu when this fires
## Map + fast travel (M2.1c). M / controller Back opens it (the world pauses). Shows every island (named once
## you've been there, grey before), you, your boat, and the people you've met where you last saw them.
## Up/down picks a place (the chart flies there), Enter travels there (places you've been only), Esc / M closes.
## The chart's camera is src/sim/map_view.gd (ADR-006): wheel / Q / E / right stick zoom, drag / WASD / left stick pan, Space centres on you.
## Rules: src/sim/atlas.gd. Visited places live in World.visited (saved).

const Customs := preload("res://src/sim/customs.gd")
const Atlas := preload("res://src/sim/atlas.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const MapView := preload("res://src/sim/map_view.gd")
const Relief := preload("res://src/sim/relief.gd")
const Cache := preload("res://src/view/terrain_cache.gd")
const ROW := 22.0  ## height of a line in the list of places
const WHEEL_STEP := 0.8  ## one wheel notch = this much closer (or 1 / this farther)
const ZOOM_RATE := 1.8  ## octaves per second with a key or the stick held
const OPEN_MPP := 25.0  ## the chart opens on you at this zoom
const TownPlan := preload("res://src/sim/town_plan.gd")
## The chart: a parchment-framed sea chart with a parchment page for the lists (ship's-log look, ui_theme.gd).
const SEA := Color("#2f6a8a")
const LAND := Color("#7fa05a")
const UNKNOWN := Color(0.85, 0.8, 0.65, 0.55)
const PARCH := Color("#f4e8cf")
const BRASS := Color("#b07f36")
const INK := Color("#f4e8cf")
const RUST := Color("#f3cf85")
const LEATHER := Color("#160d0a")
const UiTheme := preload("res://src/view/ui_theme.gd")
var _chart_frame: StyleBox  ## the carved frame round the chart, and the silk page beside it
var _list_page: StyleBox
const ENEMY_RANGE := 30.0

var places: Array = []
var _selected := 0
var view := MapView.new()  ## the chart's camera
var _c: Control  ## the chart itself (clips what spills past its frame)
var _dragging := false
var layers_open := false  ## the layers menu (L)
var _layer_sel := 0
var _asks: Array = []  ## this frame's label requests (placed by priority, none on top of another)
var _route := PackedVector2Array()  ## the sea route to your waypoint (or the place you picked), wind and all
var _route_text := ""
var _route_dirty := true
var _pick_target: Variant = null  ## a visited place picked in the list: its route shows when you have no waypoint
var _relief := {}  ## {island name: {n, cell, origin, tex}}: hill shading, made on a worker thread
var _task := -1  ## the worker making one island's coast and shading
var _job := {}
var _order: Array = []  ## place numbers as listed: places you know first, nearest first
var _top := 0  ## first listed row on show
var _rows := ROWS_MIN
const ROWS_MIN := 6
var _hover := -1  ## island under the pointer
var _hits: Array = []  ## [Rect2, Callable] on the page: rows and buttons (rebuilt each draw)
var _moved := 0.0  ## how far the pointer went while held: a click if next to nothing
const LAYER_LIST := [["sites", "Marine places"], ["quests", "Quests"], ["people", "People you met"], ["marks", "Your flags"], ["ships", "Ships in sight"],
	["route", "Route"], ["relief", "Relief"], ["wind", "Wind"], ["grid", "Grid"]]
const CRUISE := 14.0  ## m/s a ship makes at full speed (atlas.gd): sailing time = route cost / this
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
		_finish_job()
		_selected = 0
		_make_order()
		_towns = {}
		_coasts = {}
		_relief = {}
		_route_dirty = true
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
		_build_relief()
		if _route_dirty:
			_refresh_route()
		queue_redraw()
		_c.queue_redraw()
		return
	_check_left -= delta
	if _check_left > 0.0 or get_tree().paused:
		return
	_check_left = 0.5
	_build_relief()  # islands you know are charted ahead of time, so the map opens complete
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
	if layers_open:
		if event.is_action_pressed("map_layers") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("map"):
			layers_open = false
		elif not event is InputEventJoypadMotion and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
			_layer_sel = posmod(_layer_sel + (1 if event.is_action_pressed("ui_down") else -1), LAYER_LIST.size())
		elif event.is_action_pressed("ui_accept"):
			toggle_layer(LAYER_LIST[_layer_sel][0])
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") or event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("map_layers"):
		layers_open = true
	elif event.is_action_pressed("map_mark") and not event.is_echo():
		_flag(event)
	elif event.is_action_pressed("map_next_mark") and not event.is_echo():
		_next_flag()
	elif not event is InputEventJoypadMotion and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):  # (the left stick pans: only keys and the D-pad pick)
		var row := posmod(_order.find(_selected) + (1 if event.is_action_pressed("ui_down") else -1), _order.size())
		select(_order[row], true)
	elif event.is_action_pressed("ui_accept"):
		_note = travel(places[_selected].id)
	elif event.is_action_pressed("map_center"):
		_center_on_player(-1.0)
	elif event is InputEventMouseButton and (event.is_action_pressed("map_wheel_in") or event.is_action_pressed("map_wheel_out")):
		var at := _chart_point(event.position)
		if _over_chart(at):
			view.zoom_at(at, WHEEL_STEP if event.is_action_pressed("map_wheel_in") else 1.0 / WHEEL_STEP)
		else:  # over the page: the list scrolls
			_top = clampi(_top + (-3 if event.is_action_pressed("map_wheel_in") else 3), 0, maxi(_order.size() - _rows, 0))
	elif event is InputEventMouseButton and event.is_action("map_drag"):
		var button := event as InputEventMouseButton
		var at := _chart_point(button.position)
		if event.is_pressed():
			_moved = 0.0
			_dragging = _over_chart(at)
			if not _dragging:
				_click_page(get_global_transform().affine_inverse() * button.position)
			elif button.double_click and island_at(at) >= 0:
				select(island_at(at), true)
		else:
			if _dragging and _moved < 6.0 and island_at(at) >= 0:  # a click, not a drag
				select(island_at(at), false)
			_dragging = false
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var at := _chart_point(motion.position)
		_hover = island_at(at) if _over_chart(at) else -1
		if _dragging:
			_moved += motion.relative.length()
			view.drag(motion.relative)
	else:
		return
	get_viewport().set_input_as_handled()


## The island at a point of the chart (-1 = open water).
func island_at(at: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in places.size():
		var d := _to_screen(places[i].center).distance_to(at)
		if d <= maxf(float(places[i].radius) * view.scale(), 10.0) + 4.0 and d < best_d:
			best = i
			best_d = d
	return best


## Picks a place (from the list, the keys or a click on the chart); `fly` takes the chart there.
func select(i: int, fly: bool) -> void:
	_selected = i
	_note = ""
	if fly:
		_fly_to(places[i])
	_pick_target = places[i].arrive if places[i].id in World.visited else null
	_route_dirty = true
	var row := _order.find(i)
	if row >= 0:
		_top = clampi(_top, maxi(row - _rows + 1, 0), row)


## A flag on the picked place, as your waypoint (the route is drawn to it).
func set_course() -> void:
	var player := _player()
	if player and _selected < places.size():
		var p: Dictionary = places[_selected]
		player.add_mark(p.arrive if p.id in World.visited else p.center)
		_route_dirty = true


func _click_page(at: Vector2) -> void:
	for hit: Array in _hits:
		if (hit[0] as Rect2).has_point(at):
			(hit[1] as Callable).call()
			return


## Places you know first, then the rest, each nearest first.
func _make_order() -> void:
	var player := _player()
	var here := Vector2(player.global_position.x, player.global_position.z) if player else Vector2.ZERO
	_order = range(places.size())
	_order.sort_custom(func(a: int, b: int) -> bool:
		var ka: bool = places[a].id in World.visited
		var kb: bool = places[b].id in World.visited
		if ka != kb:
			return ka
		return here.distance_squared_to(places[a].center) < here.distance_squared_to(places[b].center))


## Is a map layer on? (Settings.map_off lists the ones you turned off.)
func layer(id: String) -> bool:
	return not id in String(Settings.values.map_off).split(",")


func toggle_layer(id: String) -> void:
	var off: Array = Array(String(Settings.values.map_off).split(",")).filter(func(x: String) -> bool: return x != "")
	if id in off:
		off.erase(id)
	else:
		off.append(id)
	Settings.set_value("map_off", ",".join(off))
	_route_dirty = true


## A flag (right click / F / X): on an old flag takes it away, anywhere else plants one (and makes it your waypoint).
func _flag(event: InputEvent) -> void:
	var player := _player()
	if player == null:
		return
	var at := _chart_point(event.position) if event is InputEventMouseButton else _chart_point(get_viewport().get_mouse_position())
	if not _over_chart(at):
		at = view.size / 2.0
	for i in player.marks.size():
		if view.to_screen(Vector2(player.marks[i][0], player.marks[i][1])).distance_to(at) < 14.0:
			player.remove_mark(i)
			_route_dirty = true
			return
	player.add_mark(view.to_world(at))
	_route_dirty = true


func _next_flag() -> void:
	var player := _player()
	if player == null or player.marks.is_empty():
		return
	player.waypoint = (player.waypoint + 1) % player.marks.size()
	var m: Array = player.marks[player.waypoint]
	view.focus(Vector2(m[0], m[1]))
	_route_dirty = true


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
	_make_order()
	_top = 0
	_hover = -1
	_dragging = false
	if not _order.is_empty():
		_selected = _order[0]  # where you are, or the nearest place you know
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
	if _gen() and _gen().terrain:
		_gen().terrain.cover_arrival()
	get_tree().get_first_node_in_group("player").gain_xp("voyage")
	SaveGame.say(tr("Travelled to %s (%d h %02d min at sea).") % [place.name, int(minutes / 60.0), int(minutes) % 60])
	return ""


## Ground height where you arrive: generated islands from the terrain (and make sure it's built), starter islands are flat at 0.
func _ground_y(point: Vector2) -> float:
	var gen := _gen()
	if gen and gen.terrain and gen.terrain.terrain.island_at(point.x, point.y) != -1:
		gen.terrain.stand_on(point)  # solid ground before you land on it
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
	var side := maxf(minf(size.y - 40, size.x - 460.0), 200.0)  # a narrow window: the page keeps its room
	return Rect2(Vector2(20, 20), Vector2(side, size.y - 40))


## World (x, z) -> the chart's own pixels (the camera: view = src/sim/map_view.gd).
func _to_screen(p: Vector2) -> Vector2:
	return view.to_screen(p)


## The page: backdrop, paper frame, sea, the list page. The chart's contents are drawn by _draw_chart.
func _draw() -> void:
	var r := _map_rect()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.02, 0.7))
	if _chart_frame == null:
		_chart_frame = UiTheme.Gilt.make({"frame": "slim", "scale": 0.42, "fill": Color("#120a08"), "inset": 6.0})
		_list_page = UiTheme.Gilt.make({"frame": "slim", "scale": 0.42, "fill": UiTheme.WINE, "silk": 0.14, "shade": 0.6, "inset": 6.0})
	_chart_frame.paint(get_canvas_item(), r.grow(15))
	_list_page.paint(get_canvas_item(), Rect2(r.end.x + 16, r.position.y - 15, size.x - r.end.x - 26, r.size.y + 30))
	_draw_lists(get_theme_default_font(), Vector2(r.end.x + 44, 56))


func _draw_chart() -> void:
	var r := Rect2(Vector2.ZERO, _c.size)
	var scale := view.scale()
	var font := get_theme_default_font()
	_asks = []
	_c.draw_rect(r, SEA)
	if layer("grid"):
		_draw_grid(font, r)
	_c.draw_arc(_to_screen(Vector2.ZERO), MapView.SEA_R * 0.996 * scale, 0, TAU, 128, Color(0.1, 0.1, 0.15), 6.0)  # the storm wall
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
		if coast.size() >= 3 and reach > 3.0:  # the real coastline, with its hills, rivers and lakes
			var pts := PackedVector2Array()
			for v in coast:
				pts.append(_to_screen(v))
			_c.draw_colored_polygon(pts, fill)
			if layer("relief"):
				_draw_relief(p.name, reach)
			_draw_water(p.name)
		else:
			_c.draw_circle(c, maxf(reach, 3.0), fill)
		if i == _selected:
			_c.draw_arc(c, maxf(reach, 3.0) + 4.0, 0, TAU, 32, Color.YELLOW, 2.0)
		elif i == _hover:
			_c.draw_arc(c, maxf(reach, 3.0) + 4.0, 0, TAU, 32, Color(1, 1, 1, 0.8), 2.0)
		if known or names > 0.0:
			var at := c + Vector2(6, -6)
			if reach > 40.0:  # big on screen: the name sits in the island, not off to one side
				at = c + Vector2(-p.name.length() * 3.4, 4.0)
			_ask(font, p.name if known else "?", at, 14, Color(1, 1, 1, 1.0 if known else names), 80.0 if known else 5.0)
	_draw_towns(font, r, scale)
	if layer("sites"):
		_draw_sites(font, r, scale)
	if layer("route"):
		_draw_route(font, scale)
	if layer("wind"):
		_draw_wind(r)
	if layer("people"):
		for npc: Node in get_tree().get_nodes_in_group("npc"):  # people you've met, where you last saw them
			if npc.met() and npc.last_seen_minutes >= 0.0:
				var s := _to_screen(Vector2(npc.last_seen_pos.x, npc.last_seen_pos.z))
				if r.has_point(s):
					_c.draw_circle(s, 3.0, Color.ORANGE)
					_ask(font, npc.display_name, s + Vector2(5, 12), 12, Color.ORANGE, 40.0)
		for id: String in World.met_people:  # islanders you met whose body has gone: where you last saw them
			var m: Dictionary = World.met_people[id]
			var s := _to_screen(Vector2(m.x, m.z))
			if r.has_point(s):
				_c.draw_circle(s, 3.0, Color.ORANGE)
				_ask(font, m.name, s + Vector2(5, 12), 12, Color.ORANGE, 40.0)
	if layer("quests"):
		for m: Dictionary in Quests.markers():  # where someone told you to go
			var s := _to_screen(Vector2(m.pos.x, m.pos.z))
			if r.has_point(s):
				_c.draw_line(s + Vector2(-6, -6), s + Vector2(6, 6), Color.YELLOW, 3.0)
				_c.draw_line(s + Vector2(-6, 6), s + Vector2(6, -6), Color.YELLOW, 3.0)
				_ask(font, m.name, s + Vector2(8, -6), 13, Color.YELLOW, 90.0)
	if layer("ships"):
		_draw_ships(r)
	var player := _player()
	if layer("marks") and player:
		_draw_flags(font, r, player)
	var boat := get_tree().get_first_node_in_group("boat") as Node3D
	if boat:
		_c.draw_circle(_to_screen(Vector2(boat.global_position.x, boat.global_position.z)), 4.0, Color("#8b5a2b"))
	if player:
		_edge_marker(r, _to_screen(Vector2(player.global_position.x, player.global_position.z)), font)
	if _hover >= 0 and _hover < places.size():
		var h: Dictionary = places[_hover]
		_ask(font, h.name if h.id in World.visited else tr("Unknown island"), _to_screen(h.center) + Vector2(10, 18), 15, Color.WHITE, 99.0)
	_flush_labels(font, r)
	_draw_scale_bar(font, r)
	if layers_open:
		_draw_layers(font, r)


## A label asks for a place; _flush_labels gives them out by priority and drops what would overlap.
func _ask(font: Font, text: String, at: Vector2, size: int, color: Color, prio: float) -> void:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	_asks.append({"text": text, "at": at, "size": size, "color": color, "prio": prio, "rect": Rect2(at - Vector2(0, sz.y * 0.8), sz)})


func _flush_labels(font: Font, r: Rect2) -> void:
	for i: int in MapView.place_labels(_asks, r):
		var a: Dictionary = _asks[i]
		_c.draw_string(font, a.at, a.text, HORIZONTAL_ALIGNMENT_LEFT, -1, a.size, a.color)


## Grid lines every round number of metres (at least ~80 px apart), labelled in the margins.
func _draw_grid(font: Font, r: Rect2) -> void:
	var step := MapView.nice_step(view.mpp * 80.0)
	var w := view.world_rect()
	var line := Color(1, 1, 1, 0.16)
	var x := ceilf(w.position.x / step) * step
	while x < w.end.x:
		var sx := _to_screen(Vector2(x, 0)).x
		_c.draw_line(Vector2(sx, 0), Vector2(sx, r.size.y), line, 1.0)
		_c.draw_string(font, Vector2(sx + 3, 12), MapView.length_text(absf(x)) + (" E" if x > 0.0 else (" W" if x < 0.0 else "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.5))
		x += step
	var z := ceilf(w.position.y / step) * step
	while z < w.end.y:
		var sy := _to_screen(Vector2(0, z)).y
		_c.draw_line(Vector2(0, sy), Vector2(r.size.x, sy), line, 1.0)
		_c.draw_string(font, Vector2(3, sy - 3), MapView.length_text(absf(z)) + (" S" if z > 0.0 else (" N" if z < 0.0 else "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.5))
		z += step


func _draw_scale_bar(font: Font, r: Rect2) -> void:
	var len_m := MapView.nice_step(view.mpp * 110.0)
	var px := len_m / view.mpp
	var y := r.size.y - 44.0  # (clear of the version tag in the corner)
	var x := 12.0
	_c.draw_line(Vector2(x, y), Vector2(x + px, y), Color.WHITE, 3.0)
	_c.draw_line(Vector2(x, y - 5), Vector2(x, y + 5), Color.WHITE, 2.0)
	_c.draw_line(Vector2(x + px, y - 5), Vector2(x + px, y + 5), Color.WHITE, 2.0)
	_c.draw_string(font, Vector2(x, y - 8), MapView.length_text(len_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	_c.draw_string(font, Vector2(x, y + 18), tr("%s m per pixel") % ("%.1f" % view.mpp if view.mpp < 10.0 else str(int(view.mpp))), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.7))


## The wind: a lattice of arrows, longer the stronger it blows (it blows the same everywhere in the world).
func _draw_wind(r: Rect2) -> void:
	var wind: Vector2 = World.wind
	if wind.length() < 0.01:
		return
	var dir := wind.normalized()
	var len_px := 14.0 + 22.0 * minf(wind.length(), 1.0)
	var col := Color(1, 1, 1, 0.55)
	var gx := 110.0
	var y := gx / 2.0
	while y < r.size.y:
		var x := gx / 2.0 + (gx / 2.0 if int(y / gx) % 2 == 1 else 0.0)
		while x < r.size.x:
			var a := Vector2(x, y) - dir * len_px / 2.0
			var b := Vector2(x, y) + dir * len_px / 2.0
			_c.draw_line(a, b, col, 2.0)
			var side := dir.orthogonal() * 4.0
			_c.draw_colored_polygon(PackedVector2Array([b + dir * 5.0, b - dir * 3.0 + side, b - dir * 3.0 - side]), col)
			x += gx
		y += gx


func _draw_ships(r: Rect2) -> void:
	for group: String in ["order_ship", "traffic_ship"]:  # only ships that are in sight exist as nodes: the information rule
		for n: Node in get_tree().get_nodes_in_group(group):
			var at := _to_screen(Vector2(n.global_position.x, n.global_position.z))
			if not r.has_point(at):
				continue
			var fwd := Vector2(-n.global_basis.z.x, -n.global_basis.z.z).normalized()
			var side := fwd.orthogonal() * 3.5
			_c.draw_colored_polygon(PackedVector2Array([at + fwd * 7.0, at - fwd * 4.0 + side, at - fwd * 4.0 - side]), Color("#f0e3b0"))


## Your flags: a pole and a pennant; the waypoint is gold.
func _draw_flags(font: Font, r: Rect2, player: Node) -> void:
	for i in player.marks.size():
		var at := _to_screen(Vector2(player.marks[i][0], player.marks[i][1]))
		if not r.grow(20.0).has_point(at):
			continue
		var col := Color("#f2c14e") if i == player.waypoint else Color("#e8e0d0")
		_c.draw_line(at, at + Vector2(0, -18), Color("#2b1d12"), 2.0)
		_c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -18), at + Vector2(13, -13), at + Vector2(0, -8)]), col)
		_ask(font, tr("Flag %d") % (i + 1), at + Vector2(6, 6), 12, col, 92.0 if i == player.waypoint else 70.0)


const SITE_NAMES := {"hq": "Marine HQ", "fortress": "Marine fortress", "base": "Marine base", "shipyard": "Shipyard"}  ## ADR-005: no other kinds of building (the 8 base shapes are all just bases)


## Marine places: the HQ and the fortresses are on every chart (the whole sea knows them); bases and shipyards
## only on islands you have been to.
func _draw_sites(font: Font, r: Rect2, scale: float) -> void:
	var w := view.weight(MapView.BANDS[0])
	if w <= 0.0:
		return
	var gen := _gen()
	if gen == null:
		return
	var me := get_tree().get_first_node_in_group("player")
	if view.mpp < 22.0 and me and me.get("found_places") != null:  # landmarks you have found
		for f: Array in me.found_places:
			var spot := _to_screen(Vector2(f[1], f[2]))
			if r.has_point(spot):
				_c.draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -5), spot + Vector2(4.5, 3), spot + Vector2(-4.5, 3)]), Color(0.36, 0.24, 0.12, w))
				_ask(font, tr(str(f[0])), spot + Vector2(7, 4), 11, Color(1, 1, 1, w), 34.0)
	for isl: Dictionary in gen.world.islands:
		var seen := _visited_island(isl.name)
		if seen and view.mpp < 30.0 and isl.has("dock"):  # every dock sells boats
			for d: Array in [isl.dock] + isl.get("wharves", []):
				var spot := _to_screen(Vector2(d[0], d[1]))
				if r.has_point(spot):
					_c.draw_circle(spot, 3.5, Color(0.55, 0.35, 0.16, w))
					_ask(font, "Dock", spot + Vector2(6, 4), 11, Color(1, 1, 1, w), 40.0)
		for s: Dictionary in isl.get("sites", []):
			if not seen and not s.kind in ["hq", "fortress"]:
				continue
			var at := _to_screen(Vector2(s.pos[0], s.pos[1]))
			if not r.has_point(at):
				continue
			var col := Color("#d6443c") if s.kind in ["hq", "fortress"] else (Color("#c9a24a") if s.kind == "shipyard" else Color("#e8e8f0"))
			col.a = w
			var size_px := 7.0 if s.kind == "hq" else 5.0
			if s.kind == "shipyard":
				_c.draw_circle(at, size_px - 1.0, col)
			else:
				_c.draw_rect(Rect2(at - Vector2(size_px, size_px), Vector2(size_px, size_px) * 2.0), col)
				_c.draw_rect(Rect2(at - Vector2(size_px, size_px), Vector2(size_px, size_px) * 2.0), Color(0.1, 0.05, 0.05, w), false, 1.5)
			if view.mpp < 30.0:
				_ask(font, tr(SITE_NAMES[s.kind]), at + Vector2(8, 4), 12, Color(1, 1, 1, w), 85.0 if s.kind == "hq" else 58.0)


func _visited_island(island_name: String) -> bool:
	for p: Dictionary in places:
		if p.name == island_name:
			return p.id in World.visited
	return false


## The route to your waypoint (or the place you picked): a gold line with arrows, and how far and how long.
func _draw_route(font: Font, scale: float) -> void:
	if _route.size() < 2:
		return
	var pts := PackedVector2Array()
	for v in _route:
		pts.append(_to_screen(v))
	_c.draw_polyline(pts, Color(0.1, 0.07, 0.03, 0.8), 5.0)
	_c.draw_polyline(pts, Color("#f2c14e"), 3.0)
	var along := 0.0
	for k in range(1, pts.size()):
		var seg := pts[k] - pts[k - 1]
		var len_px := seg.length()
		if len_px < 1.0:
			continue
		var dir := seg / len_px
		var t := 70.0 - fmod(along, 70.0)
		while t < len_px:
			var c := pts[k - 1] + dir * t
			var side := dir.orthogonal() * 5.0
			_c.draw_colored_polygon(PackedVector2Array([c + dir * 6.0, c - dir * 4.0 + side, c - dir * 4.0 - side]), Color("#f2c14e"))
			t += 70.0
		along += len_px
	_ask(font, _route_text, pts[pts.size() - 1] + Vector2(10, -12), 14, Color("#f2c14e"), 95.0)


## Hill shading for visited islands, over the flat green (built a few rows a frame: see _build_relief).
func _draw_relief(island_name: String, reach: float) -> void:
	if reach < 12.0 or not _relief.has(island_name) or _relief[island_name].tex == null:
		return
	var e: Dictionary = _relief[island_name]
	var size_px: float = e.n * e.cell / view.mpp
	_c.draw_texture_rect(e.tex, Rect2(_to_screen(e.origin), Vector2(size_px, size_px)), false)


## Charts the islands you have been to (coastline and hill shading), nearest the chart's middle first, one at a
## time on a worker thread. The ground samples are kept with the rest of the ground (terrain_cache.gd).
func _build_relief() -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_finish_job()
	var gen := _gen()
	if gen == null or gen.terrain == null:
		return
	var best := {}
	for p: Dictionary in places:
		if p.id in World.visited and not _relief.has(p.name) and (best.is_empty() or p.center.distance_squared_to(view.center) < best.center.distance_squared_to(view.center)) and not _island(p.name).is_empty():
			best = p
	if best.is_empty():
		return
	var isl := _island(best.name)
	_job = {"name": best.name, "i": gen.world.islands.find(isl), "isl": isl, "terrain": gen.terrain.terrain}
	_task = WorkerThreadPool.add_task(_chart_work.bind(_job), false, "map chart")


func _chart_work(job: Dictionary) -> void:
	var isl: Dictionary = job.isl
	var c := Vector2(isl.pos[0], isl.pos[1])
	var coast: Variant = Cache.fetch(Cache.Kind.COAST, job.i)
	if coast == null:  # from each of 72 directions, walk in from the sea to the first land
		coast = PackedVector2Array()
		var far := float(isl.radius) * 1.25
		for k in 72:
			var dir := Vector2.from_angle(TAU * k / 72.0)
			var at := c
			for n in 48:
				var q := c + dir * far * (1.0 - n / 48.0)
				if job.terrain.height(q.x, q.y) > 0.0:
					at = q
					break
			coast.append(at)
		Cache.keep(Cache.Kind.COAST, job.i, 0, coast)
	var cell := clampf(float(isl.radius) / 70.0, 12.0, 90.0)
	var n := int(ceil(2.5 * float(isl.radius) / cell))
	var origin := c - Vector2(n, n) * cell / 2.0
	var h: Variant = Cache.fetch(Cache.Kind.RELIEF, job.i)
	if h == null or h.size() != n * n:
		h = PackedFloat32Array()
		h.resize(n * n)
		for k in n * n:
			var at: Vector2 = origin + Vector2(k % n + 0.5, k / n + 0.5) * cell
			h[k] = job.terrain.height(at.x, at.y)
		Cache.keep(Cache.Kind.RELIEF, job.i, 0, h)
	job.coast = coast
	job.chart = {"n": n, "cell": cell, "origin": origin}
	job.image = Relief.build(h, n, cell, float(isl.get("peak", 100.0)))


func _finish_job() -> void:
	if _task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_coasts[_job.name] = _job.coast
	var e: Dictionary = _job.chart
	e.tex = ImageTexture.create_from_image(_job.image)
	_relief[_job.name] = e


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _island(island_name: String) -> Dictionary:
	var gen := _gen()
	if gen:
		for isl: Dictionary in gen.world.islands:
			if isl.name == island_name:
				return isl
	return {}


func _refresh_route() -> void:
	_route_dirty = false
	_route = PackedVector2Array()
	_route_text = ""
	var gen := _gen()
	var player := _player()
	if gen == null or gen.router == null or player == null or not layer("route"):
		return
	var to: Variant = null
	var wp: Variant = player.waypoint_pos()
	if wp != null:
		to = Vector2((wp as Vector3).x, (wp as Vector3).z)
	elif _pick_target != null:
		to = _pick_target
	if to == null:
		return
	var from := Vector2(player.global_position.x, player.global_position.z)
	_route = gen.router.plan(from, to, World.weather_for(World.clock.minutes))
	var length := 0.0
	for k in range(1, _route.size()):
		length += _route[k - 1].distance_to(_route[k])
	var minutes: float = float(gen.router.timing(_route, World.weather_for(World.clock.minutes))[1]) / CRUISE
	_route_text = "%s · %d h %02d min" % [MapView.length_text(length), int(minutes / 60.0), int(minutes) % 60]


## The layers menu (L): what the chart shows. Up/down, Enter switches one, L or Esc closes.
func _draw_layers(font: Font, r: Rect2) -> void:
	var w := 210.0
	var h := 40.0 + LAYER_LIST.size() * 22.0
	var box := Rect2(r.size.x - w - 10.0, 10.0, w, h)
	_c.draw_rect(box, Color(LEATHER, 0.94))
	_c.draw_rect(box, BRASS, false, 3.0)
	_c.draw_string(font, box.position + Vector2(12, 24), tr("LAYERS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, RUST)
	for i in LAYER_LIST.size():
		var y := box.position.y + 48.0 + i * 22.0
		var on := layer(LAYER_LIST[i][0])
		_c.draw_string(font, Vector2(box.position.x + 12, y), ("▶ " if i == _layer_sel else "   ") + ("[x] " if on else "[  ] ") + tr(LAYER_LIST[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#1d4f7a") if i == _layer_sel else INK)


## You: a red dot; off the chart, an arrow on its edge pointing back at you (Space centres on you).
func _edge_marker(r: Rect2, pp: Vector2, font: Font) -> void:
	if r.grow(-10.0).has_point(pp):
		_c.draw_circle(pp, 5.0, Color.RED)
		_ask(font, tr("You"), pp + Vector2(7, 4), 14, Color.RED, 100.0)
		return
	var from := r.get_center()
	var dir := (pp - from).normalized()
	var tip := from + dir * (minf(r.size.x, r.size.y) / 2.0 - 14.0)
	var side := dir.orthogonal() * 7.0
	_c.draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 6.0 + side, tip - dir * 6.0 - side]), Color.RED)


## An island's coastline (empty until it has been charted: a circle is drawn meanwhile).
func _coast_of(island_name: String) -> PackedVector2Array:
	return _coasts.get(island_name, PackedVector2Array())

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
					_ask(font, street, at + Vector2(-street.length() * 2.6, 4), 11, INK * Color(1, 1, 1, street_names), 20.0)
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
				_ask(font, label, c + Vector2(-label.length() * 3.2, -float(town.radius) * scale - 6.0), 14 if streets < 0.5 else 16, ink, 70.0 - 5.0 * ["city", "town", "village", "hamlet"].find(String(town.get("rank", "hamlet"))))


## The page beside the chart: the places (nearest first, those you know on top), the picked one in full with its
## buttons, and the people you've met.
func _draw_lists(font: Font, at: Vector2) -> void:
	_hits = []
	var width := size.x - at.x - 36.0
	var bottom := size.y - 34.0
	var player := _player()
	var here := Vector2(player.global_position.x, player.global_position.z) if player else Vector2.ZERO
	var y := at.y
	draw_string(font, Vector2(at.x, y), tr("PLACES"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, RUST)
	y += 10.0
	_rows = clampi(int((size.y * 0.40) / ROW), ROWS_MIN, 16)
	_top = clampi(_top, 0, maxi(_order.size() - _rows, 0))
	for k in range(_top, mini(_top + _rows, _order.size())):
		var i: int = _order[k]
		var p: Dictionary = places[i]
		var known: bool = p.id in World.visited
		var row := Rect2(at.x - 6.0, y, width + 12.0, ROW)
		if i == _selected:
			draw_rect(row, Color(BRASS, 0.3))
		var colour := INK if known else Color("#a58f66")
		draw_string(font, Vector2(at.x, y + 16.0), p.name if known else tr("Unknown island"), HORIZONTAL_ALIGNMENT_LEFT, width - 90.0, 16, colour)
		draw_string(font, Vector2(at.x, y + 16.0), MapView.length_text(here.distance_to(p.center)), HORIZONTAL_ALIGNMENT_RIGHT, width, 14, colour)
		_hits.append([row, select.bind(i, true)])
		y += ROW
	if _order.size() > _rows:  # a scroll bar beside the list (2026-12-13): where you are in it, how much more there is
		var track := Rect2(at.x + width + 10.0, at.y + 10.0, 8.0, _rows * ROW)
		draw_rect(track, Color(LEATHER, 0.45))
		draw_rect(track, Color(BRASS, 0.5), false, 1.0)
		var grip_h := maxf(track.size.y * float(_rows) / float(_order.size()), 14.0)
		var grip_y := track.position.y + (track.size.y - grip_h) * float(_top) / float(maxi(_order.size() - _rows, 1))
		draw_rect(Rect2(track.position.x + 1.0, grip_y, track.size.x - 2.0, grip_h), BRASS)
	draw_string(font, Vector2(at.x, y + 14.0), tr("%d of %d known · wheel to scroll") % [World.visited.size(), places.size()], HORIZONTAL_ALIGNMENT_LEFT, width, 12, Color("#cdb68c"))
	y += 24.0
	draw_line(Vector2(at.x, y), Vector2(at.x + width, y), BRASS, 2.0)
	y += 28.0

	if _selected >= places.size():
		return
	var p: Dictionary = places[_selected]
	var known: bool = p.id in World.visited
	draw_string(font, Vector2(at.x, y), p.name if known else tr("Unknown island"), HORIZONTAL_ALIGNMENT_LEFT, width, 22, RUST)
	y += 24.0
	var minutes := Atlas.travel_minutes(here, p.center)
	var lines: Array[String] = []
	if known and p.has("biome"):
		lines.append(tr(String(p.biome)) + ("" if p.get("culture_name", "") == "" else " · " + tr(String(p.culture_name))))
	if known and get_tree().get_first_node_in_group("player") and p.name in get_tree().get_first_node_in_group("player").ways_known:
		var ways: Dictionary = get_tree().get_first_node_in_group("world_gen").ways_of(str(p.name))
		var left := Customs.days_to(ways, int(World.clock.minutes / 1440.0))
		lines.append(tr("They greet with \"%s\", wear %s, and keep %s (%s)") % [ways.greet, ways.token.say, ways.feast.name, tr("today") if left == 0 else tr("in %d days") % left])
	lines.append(tr("%s away · about %d h %02d min at sea") % [MapView.length_text(here.distance_to(p.center)), int(minutes / 60.0), int(minutes) % 60])
	if known and World.seen.has(p.id):  # what you SAW there, last time (nobody tells the map what changed since)
		var seen: Dictionary = World.seen[p.id]
		lines.append((tr("ruled by %s") % seen.ruler if seen.ruler != "" else tr("free")) + tr(" · pop %d · food %d days · mood %d%%%s") % [seen.population, int(seen.stock), int(seen.mood * 100.0), tr(" · UNREST") if seen.unrest else ""])
		if seen.has("prices"):
			lines.append(tr("meal %d · timber %d · iron %d · cloth %d") % [seen.prices.food, seen.prices.timber, seen.prices.iron, seen.prices.cloth])
		lines.append(tr("(seen %s)") % Atlas.seen_text(seen.minutes, World.clock.minutes))
	elif not known:
		lines.append(tr("You haven't set foot there."))
	for line in lines:
		draw_multiline_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, 15, -1, INK)
		y += font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, 15).y + 3.0
	y += 4.0
	var x := at.x
	for b: Array in [[tr("Travel there (Enter)"), known, func() -> void: _note = travel(places[_selected].id)], [tr("Set course"), true, set_course]]:
		var wide := font.get_string_size(b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 28.0
		var rect := Rect2(x, y, wide, 30.0)
		draw_rect(rect, Color("#4a161c") if b[1] else Color("#2a1c17"))
		draw_rect(rect, BRASS, false, 2.0)
		draw_string(font, Vector2(x + 14.0, y + 20.0), b[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, PARCH)
		if b[1]:
			_hits.append([rect, b[2]])
		x += wide + 12.0
	y += 48.0
	if _note != "":
		draw_string(font, Vector2(at.x, y), _note, HORIZONTAL_ALIGNMENT_LEFT, width, 15, Color("#ff9a78"))
		y += ROW

	var people: Array = []  # [name, minutes, x, z]
	for npc: Node in get_tree().get_nodes_in_group("npc"):
		if npc.met() and npc.last_seen_minutes >= 0.0:
			people.append([npc.display_name, npc.last_seen_minutes, npc.last_seen_pos.x, npc.last_seen_pos.z])
	for id: String in World.met_people:
		var m: Dictionary = World.met_people[id]
		people.append([m.name, m.minutes, m.x, m.z])
	people.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	if not people.is_empty() and y + ROW * 2.0 < bottom - 36.0:
		draw_string(font, Vector2(at.x, y), tr("PEOPLE YOU'VE MET (last seen)"), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, RUST)
		y += ROW
		for who: Array in people:
			if y > bottom - 36.0:
				break
			var where := Atlas.place_at(places, Vector2(who[2], who[3]))
			draw_string(font, Vector2(at.x, y), "%s: %s, %s" % [who[0], Atlas.by_id(places, where).get("name", tr("at sea")), Atlas.seen_text(who[1], World.clock.minutes)],
				HORIZONTAL_ALIGNMENT_LEFT, width, 14, Color("#cdb68c"))
			y += ROW
	draw_multiline_string(font, Vector2(at.x, bottom - 14.0), tr("Click an island or a name · wheel / Q / E zoom · drag / WASD move · Space centre · F or right click flag · Tab next flag · L layers · M close"),
		HORIZONTAL_ALIGNMENT_LEFT, width, 12, -1, Color("#cdb68c"))