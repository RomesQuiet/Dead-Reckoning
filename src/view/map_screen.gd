extends Control
signal closed
## The chart: the Map page of the game menu (src/view/menu/pause_menu.gd; rebuilt 2026-12-27, one with the menu since
## 2026-12-31: no side page). Parts: map/chart_world.gd (ground tiles, water, towns, in world metres), this file (input,
## travel), map/chart_marks.gd (icons, names, the card under the pointer), map/map_search.gd (the search bar) and
## map/chart_tools.gd (the line of keys). Camera: sim/map_view.gd (ADR-006). Places: sim/atlas.gd, Errands.known.
## The right button HELD on a place you know travels there (HOLD seconds, a ring fills); a tap plants a flag.
## Only what reached the player is drawn: islands you have not set foot on are mist, and prices are those you saw.

const Atlas := preload("res://src/sim/atlas.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Market := preload("res://src/sim/market.gd")
const MapView := preload("res://src/sim/map_view.gd")
const ChartWorld := preload("res://src/view/map/chart_world.gd")
const Search := preload("res://src/view/map/map_search.gd")
const Tools := preload("res://src/view/map/chart_tools.gd")
const Marks := preload("res://src/view/map/chart_marks.gd")
const Sea := preload("res://src/view/map/chart_sea.gdshader")
const UiTheme := preload("res://src/view/ui_theme.gd")
const Sfx := preload("res://src/view/sfx.gd")
const WHEEL_STEP := 0.8  ## one wheel notch = this much closer (or 1 / this farther)
const ZOOM_RATE := 1.8  ## octaves per second with a key or the stick held
const OPEN_MPP := 5.0  ## the chart opens on you at this zoom
const TOP := 74.0  ## under the menu's row of pages (pause_menu.gd TOP)
const HOLD := 1.5  ## seconds the right button is held on a place to travel there
const TAP := 0.25  ## shorter than this is a tap: a flag
const GO := 0.55  ## the chart rushes at the place before you are there
const ENEMY_RANGE := 30.0
const CRUISE := 14.0  ## m/s a ship makes at full speed (atlas.gd): sailing time = route cost / this
const LAYER_LIST := [["sites", "Landmarks"], ["shops", "Shops and trades"], ["towns", "Streets and houses"], ["quests", "Quests"], ["people", "People you met"],
	["marks", "Your flags"], ["ships", "Ships in sight"], ["route", "Route"], ["relief", "Relief"], ["contours", "Height lines"],
	["rulers", "Who rules"], ["names", "Names"], ["wind", "Wind"], ["grid", "Grid"]]

var places: Array = []
var _selected := 0
var view := MapView.new()  ## the chart's camera
var _c: Control  ## the chart itself (clips what spills past its frame)
var chart: Node2D  ## map/chart_world.gd
var marks_layer: Control  ## map/chart_marks.gd: everything drawn in screen pixels
var search: Control  ## map/map_search.gd
var tools: Control
var _sea_mat := ShaderMaterial.new()
var held := {}  ## the place under the held right button (an entry of known.gd)
var held_for := 0.0
var going := {}  ## the place you are on your way to: the chart rushes at it
var going_for := 0.0
var shown := {}  ## what the search bar points at: it is ringed
var _press := Vector2(-1, -1)  ## where the right button went down
var _press_for := 0.0
var _pressed := false
var _known: Array = []  ## Errands.known.all(), asked when the chart opens and when it changes
var _dragging := false
var _moved := 0.0  ## how far the pointer went while held: a click if next to nothing
var measuring := false
var measure: PackedVector2Array = []  ## the ruler's points (world x/z)
var _pad := false  ## steering with a gamepad: a crosshair in the middle picks
var _route := PackedVector2Array()  ## the sea route to your waypoint (or the place you picked), wind and all
var _route_text := ""
var _route_dirty := true
var _pick_target: Variant = null  ## a visited place picked in the list: its route shows when you have no waypoint
var _order: Array = []  ## place numbers as listed: places you know first, nearest first
var _hover := -1  ## island under the pointer
var _pointer := Vector2(-1.0, -1.0)  ## in the chart's pixels
var _spots: Array = []  ## what is on the chart now that can be pointed at: {at, r, title, sub, world, island}
var _built_seed := -2
var _check_left := 0.0
var _town := 0  ## the settlement of the picked island you would travel to
var _note := ""  ## why travel failed
var _drawn := Vector3.ZERO  ## the camera last drawn (x, y = centre, z = m/px)
var _again := 0.0
var _dirty := true
var _was_3d := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # (mouse events reach _unhandled_input: wheel zoom, drag)
	theme = get_tree().root.theme
	_c = Control.new()
	_c.name = "Chart"
	_c.clip_contents = true
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_c)
	var sea := ColorRect.new()
	sea.name = "Sea"
	_sea_mat.shader = Sea
	sea.material = _sea_mat
	sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sea.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.add_child(sea)
	chart = ChartWorld.new()
	chart.name = "World"
	_c.add_child(chart)
	marks_layer = Marks.new()
	marks_layer.map = self
	marks_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.add_child(marks_layer)
	tools = Tools.new()
	tools.map = self
	add_child(tools)
	search = Search.new()
	search.map = self
	search.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(search)
	add_to_group("map_screen")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func here() -> Vector2:
	var p := _player()
	return Vector2(p.global_position.x, p.global_position.z) if p else Vector2.ZERO


func known(i: int) -> bool:
	return places[i].id in World.visited


## The island record of a place (empty for the hand-made test world's).
func island_of(i: int) -> Dictionary:
	var gen := _gen()
	if gen:
		for isl: Dictionary in gen.world.islands:
			if isl.name == places[i].name:
				return isl
	return {}


func _refresh_places() -> void:
	var gen := _gen()
	var seed: int = gen.built_seed if gen else -1
	if seed == _built_seed:
		return
	places = Atlas.places(gen.world.islands if gen else [], gen == null or not gen.generate_start)
	_built_seed = seed
	chart.reset(gen, seed)
	_selected = 0
	_route_dirty = true
	_make_order()


## Indices (into the world's islands) of the ones you have been to.
func known_islands() -> Array:
	var out: Array = []
	var gen := _gen()
	if gen == null:
		return out
	var names := {}
	for p: Dictionary in places:
		if p.id in World.visited:
			names[p.name] = true
	for i in gen.world.islands.size():
		if names.has(gen.world.islands[i].name):
			out.append(i)
	return out


func options() -> Dictionary:
	return {"relief": layer("relief"), "contours": layer("contours"), "towns": layer("towns")}


func _process(delta: float) -> void:
	_refresh_places()
	if visible:
		_fit_chart()
		if not get_viewport().gui_get_focus_owner() is LineEdit:  # (typing a name must not move the chart)
			var pan := Input.get_vector("map_pan_left", "map_pan_right", "map_pan_up", "map_pan_down")
			if pan != Vector2.ZERO:
				view.pan(pan, delta)
			var zoom := Input.get_axis("map_zoom_out", "map_zoom_in")
			if zoom != 0.0:
				view.zoom_at(view.size / 2.0, pow(0.5, zoom * ZOOM_RATE * delta))
		view.step(delta)
		_holding(delta)
		if _pad:
			_pick_under(view.size / 2.0)
		chart.step(known_islands(), view, options())
		_sea_mat.set_shader_parameter("size", view.size)
		_sea_mat.set_shader_parameter("center", view.center)
		_sea_mat.set_shader_parameter("mpp", view.mpp)
		if _route_dirty:
			_refresh_route()
			_dirty = true
		_again -= delta
		var now := Vector3(view.center.x, view.center.y, view.mpp)
		if _dirty or now != _drawn or _again <= 0.0:  # (the world stands still: redraw when the view or a choice changes)
			_drawn = now
			_again = 0.25
			_dirty = false
			marks_layer.queue_redraw()
			tools.refresh()
		return
	_check_left -= delta
	if _check_left > 0.0 or get_tree().paused:
		return
	_check_left = 0.5
	var player := _player()
	if player == null:
		return
	var at := Atlas.place_at(places, here())
	if at != "" and not at in World.visited:
		World.visited.append(at)
		SaveGame.say(tr("Discovered: %s") % Atlas.by_id(places, at).name)
	if at != "" and player._boat == null:
		var town := town_under(at, here())
		if town >= 0 and not town_known(at, town):
			World.towns_seen.append("%s#%d" % [at, town])
			SaveGame.say(tr("%s is on your chart: you can travel here.") % _isle_of(at).towns[town].name)
	var gen := _gen()
	if at != "" and gen and gen.ledger.has(at):  # you're there: you see how it is (the map keeps it when you leave)
		var r: Dictionary = gen.ledger[at]
		var ruler: Dictionary = gen.ruler_of(r)
		World.seen[at] = {"population": r.population, "stock": Ledger.stock(r), "mood": r.mood, "unrest": r.unrest,
			"ruler": ruler.get("name", ""), "color": ruler.get("color", ""), "minutes": World.clock.minutes,
			"prices": {"food": Ledger.price(r), "timber": Market.price(r, "timber"), "iron": Market.price(r, "iron"), "cloth": Market.price(r, "cloth")}}


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not going.is_empty():
		return  # (the menu opens it: pause_menu.gd)
	if event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next") or event.is_action_pressed("game_menu"):
		return  # (the menu's own keys)
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > 0.4:
		_pad = true
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		_pad = false
	if event.is_action_pressed("map"):
		_leave()
	elif event.is_action_pressed("ui_cancel"):
		if measuring:
			set_measuring(false)
		elif not held.is_empty():
			hold_off()
		else:
			return  # (Esc closes the menu)
	elif event.is_action_pressed("map_layers"):
		search.focus()
	elif event.is_action_pressed("map_measure") and not event.is_echo():
		set_measuring(not measuring)
	elif event.is_action_pressed("map_search") and not event.is_echo():
		search.focus()
	elif event.is_action("map_mark") and not event.is_echo():
		if measuring and event is InputEventMouseButton:
			if event.is_pressed() and not measure.is_empty():
				measure.remove_at(measure.size() - 1)
		elif event.is_pressed():
			_press = _chart_point(event.position) if event is InputEventMouseButton else (view.size / 2.0 if _pad else _chart_point(get_viewport().get_mouse_position()))
			_press_for = 0.0
			_pressed = true
			var spot := _spot_at(_press)
			if not spot.is_empty() and not spot.get("known", {}).is_empty():
				hold_on(spot.known)
		else:
			if _pressed and _press_for < TAP and held_for < TAP:
				_flag(event)
			hold_off()
	elif event.is_action_pressed("map_next_mark") and not event.is_echo():
		_next_flag()
	elif not event is InputEventJoypadMotion and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):  # (the left stick pans: only keys and the D-pad pick)
		var row := posmod(_order.find(_selected) + (1 if event.is_action_pressed("ui_down") else -1), _order.size())
		select(_order[row], true)
	elif event.is_action_pressed("map_center"):
		_center_on_player(-1.0)
	elif event is InputEventMouseButton and (event.is_action_pressed("map_wheel_in") or event.is_action_pressed("map_wheel_out")):
		var at := _chart_point(event.position)
		if _over_chart(at):
			view.zoom_at(at, WHEEL_STEP if event.is_action_pressed("map_wheel_in") else 1.0 / WHEEL_STEP)
	elif event is InputEventMouseButton and event.is_action("map_drag"):
		var button := event as InputEventMouseButton
		var at := _chart_point(button.position)
		if event.is_pressed():
			_moved = 0.0
			_dragging = _over_chart(at)
			search.shut()
			shown = {}
			if _dragging and button.double_click and not measuring:
				var spot := _spot_at(at)
				if island_at(at) >= 0 and spot.is_empty():
					select(island_at(at), true)
				else:
					view.zoom_at(at, 0.4)
		else:
			if _dragging and _moved < 6.0:  # a click, not a drag
				_click(at)
			_dragging = false
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var at := _chart_point(motion.position)
		_pointer = at
		_hover = island_at(at) if _over_chart(at) else -1
		_dirty = true
		if _dragging:
			_moved += motion.relative.length()
			view.drag(motion.relative)
	else:
		return
	get_viewport().set_input_as_handled()


func _click(at: Vector2) -> void:
	_dirty = true
	if measuring:
		measure.append(view.to_world(at))
		return
	var spot := _spot_at(at)
	if not spot.is_empty() and spot.island >= 0:
		select(spot.island, false)
		_pick_town(view.to_world(at))
	elif island_at(at) >= 0:
		select(island_at(at), false)
		_pick_town(view.to_world(at))


## Clicked on a settlement of the picked island that you know: that is where you want to go.
func _pick_town(at: Vector2) -> void:
	var towns: Array = island_of(_selected).get("towns", [])
	for k in towns.size():
		if town_known(places[_selected].id, k) and at.distance_to(Vector2(towns[k].pos[0], towns[k].pos[1])) < maxf(float(towns[k].radius), 12.0 * view.mpp):
			_town = k


func _isle_of(id: String) -> Dictionary:
	for i in places.size():
		if places[i].id == id:
			return island_of(i)
	return {}


## The settlement of this place you stand in (-1 = none).
func town_under(id: String, at: Vector2) -> int:
	var towns: Array = _isle_of(id).get("towns", [])
	for k in towns.size():
		if at.distance_to(Vector2(towns[k].pos[0], towns[k].pos[1])) < float(towns[k].radius) + 10.0:
			return k
	return -1


## Have you set foot in it? (The one by the dock comes with the island.)
func town_known(id: String, town: int) -> bool:
	return id in World.visited and (town == 0 or "%s#%d" % [id, town] in World.towns_seen)


## The marker under a point of the chart ({} = none), the nearest of them.
func _spot_at(at: Vector2) -> Dictionary:
	var best := {}
	var best_d := INF
	for s: Dictionary in _spots:
		var d: float = s.at.distance_to(at)
		if d <= s.r and d < best_d:
			best = s
			best_d = d
	return best


func _pick_under(at: Vector2) -> void:
	var i := island_at(at)
	if i != _hover:
		_hover = i
		_dirty = true
		if i >= 0 and i != _selected:
			select(i, false)


## The island at a point of the chart (-1 = open water).
func island_at(at: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in places.size():
		var d := view.to_screen(places[i].center).distance_to(at)
		if d <= maxf(float(places[i].radius) * view.scale(), 10.0) + 4.0 and d < best_d:
			best = i
			best_d = d
	return best


## Picks a place (from the list, the keys or a click on the chart); `fly` takes the chart there.
func select(i: int, fly: bool) -> void:
	_selected = i
	_town = 0
	_note = ""
	if fly:
		_fly_to(places[i])
	_pick_target = places[i].arrive if places[i].id in World.visited else null
	_route_dirty = true
	_dirty = true


## A flag on the picked place, as your waypoint (the route is drawn to it).
func set_course() -> void:
	var player := _player()
	if player and _selected < places.size():
		var p: Dictionary = places[_selected]
		player.add_mark(p.arrive if p.id in World.visited else p.center)
		flags_changed()


func travel_to_selected() -> void:
	if _selected < places.size():
		_note = travel(places[_selected].id, _town)


func flags_changed() -> void:
	_route_dirty = true
	_dirty = true


## Places you know first, then the rest, each nearest first.
func _make_order() -> void:
	var at := here()
	_order = range(places.size())
	_order.sort_custom(func(a: int, b: int) -> bool:
		var ka: bool = places[a].id in World.visited
		var kb: bool = places[b].id in World.visited
		if ka != kb:
			return ka
		return at.distance_squared_to(places[a].center) < at.distance_squared_to(places[b].center))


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
	_dirty = true


## Everything the player knows of, for the icons and the search bar (src/view/known.gd).
func known_places() -> Array:
	return _known


func _ask_known() -> void:
	_known = Errands.known.all()
	_dirty = true


## The chart flies to an answer of the search bar and rings it.
func point_at(e: Dictionary) -> void:
	shown = e
	_dirty = true
	view.focus(e.pos, {"island": 12.0, "town": 1.6, "fortress": 1.2, "hq": 1.6, "base": 1.2, "ship": 3.0}.get(str(e.kind), 0.7))


## The right button is down on a place you know.
func hold_on(e: Dictionary) -> void:
	held = e
	held_for = 0.0
	_note = ""
	_dirty = true


func hold_off() -> void:
	held = {}
	held_for = 0.0
	_pressed = false
	_dirty = true


func _holding(delta: float) -> void:
	if _pressed:
		_press_for += delta
	if not held.is_empty():
		held_for += delta
		_dirty = true
		if held_for >= HOLD:
			going = held
			going_for = 0.0
			hold_off()
			Sfx.ui(get_tree(), "confirmation_001")
	if not going.is_empty():
		going_for += delta
		_dirty = true
		view.focus(going.pos, maxf(view.goal_mpp * pow(0.02, delta), 0.25))
		if going_for >= GO:
			var to := going
			going = {}
			_note = Errands.known.travel(str(to.id))
			if _note == "":
				_leave()
			else:
				view.focus(to.pos, 1.5)
				Sfx.ui(get_tree(), "error_001")


## Out of the menu, back into the world.
func _leave() -> void:
	if Pause.is_open():
		Pause.close()
	elif visible:
		close()


func flag_name(i: int) -> String:
	var m: Array = _player().marks[i]
	return String(m[2]) if m.size() > 2 else tr("Flag %d") % (i + 1)


func set_measuring(on: bool) -> void:
	measuring = on
	measure = PackedVector2Array()
	_dirty = true
	tools.refresh()


func zoom_by(factor: float) -> void:
	view.zoom_at(view.size / 2.0, factor)


## A flag (right click / F / X): on an old flag takes it away, anywhere else plants one (and makes it your waypoint).
func _flag(event: InputEvent) -> void:
	var player := _player()
	if player == null:
		return
	var at := _chart_point(event.position) if event is InputEventMouseButton else _chart_point(get_viewport().get_mouse_position())
	if not _over_chart(at) or _pad:
		at = view.size / 2.0
	for i in player.marks.size():
		if view.to_screen(Vector2(player.marks[i][0], player.marks[i][1])).distance_to(at) < 14.0:
			player.remove_mark(i)
			flags_changed()
			return
	player.add_mark(view.to_world(at))
	flags_changed()


func _next_flag() -> void:
	var player := _player()
	if player == null or player.marks.is_empty():
		return
	go_to_flag((player.waypoint + 1) % player.marks.size())


func go_to_flag(i: int) -> void:
	var player := _player()
	player.waypoint = i
	var m: Array = player.marks[i]
	view.focus(Vector2(m[0], m[1]))
	flags_changed()


## Screen (viewport) point -> the chart's own pixels.
func _chart_point(p: Vector2) -> Vector2:
	return _c.get_global_transform().affine_inverse() * p


func _over_chart(local: Vector2) -> bool:
	return Rect2(Vector2.ZERO, _c.size).has_point(local)


func _fit_chart() -> void:
	var r := Rect2(0.0, TOP, size.x, size.y - TOP)
	if _c.position != r.position or _c.size != r.size:
		_dirty = true
	_c.position = r.position
	_c.size = r.size
	view.size = r.size
	tools.position = r.position
	tools.size = r.size
	search.position = r.position
	search.size = r.size


## The camera on you (at `m` metres per pixel; -1 keeps the zoom).
func _center_on_player(m: float) -> void:
	view.focus(here(), m)


## A place picked: fly there, close enough to see the whole island.
func _fly_to(place: Dictionary) -> void:
	view.focus(place.center, maxf(float(place.radius) * 2.6 / maxf(minf(view.size.x, view.size.y), 1.0), 1.0))


## A town, person or flag picked in the panel: fly to the spot.
func fly_to_spot(at: Vector2, m: float) -> void:
	view.focus(at, m)


## Looks at you from `m` metres per pixel at once (the whole sea when m is big). Probes and tests use this.
func show_zoom(m: float) -> void:
	_fit_chart()
	view.snap(here() if m < view.max_mpp() * 0.9 else Vector2.ZERO, m)


func open() -> void:
	_refresh_places()
	if not visible:
		_was_3d = get_viewport().disable_3d
	_note = ""
	visible = true
	get_tree().call_group("version_tag", "hide")  # (it sat on the chart)
	_fit_chart()
	view.snap(here(), OPEN_MPP)
	_make_order()
	_hover = -1
	_dragging = false
	held = {}
	going = {}
	shown = {}
	_pressed = false
	_ask_known()
	measuring = false
	measure = PackedVector2Array()
	_route_dirty = true
	_dirty = true
	if not _order.is_empty():
		_selected = _order[0]  # where you are, or the nearest place you know
	tools.refresh()
	get_tree().paused = true
	get_viewport().disable_3d = true  # (the chart covers the world: don't draw it)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().call_group("version_tag", "show")
	chart.stop()
	search.shut()
	get_viewport().disable_3d = _was_3d
	get_viewport().gui_release_focus()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _exit_tree() -> void:
	if visible:
		get_viewport().disable_3d = _was_3d


func is_open() -> bool:
	return visible


const WALK := 5.0  ## metres a game minute on foot, at an easy run


## Fast travel. Returns "" on success, or the reason it can't (shown on the map).
## Your boat comes with you and is tied up at the nearest dock; friends following you come too.
## Time passes as if you'd sailed there at full speed.
func travel(id: String, town := 0) -> String:
	var player := _player()
	var place := Atlas.by_id(places, id)
	if player == null or place.is_empty():
		return tr("Unknown place.")
	var enemy_near := false
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):
		enemy_near = enemy_near or e.global_position.distance_to(player.global_position) < ENEMY_RANGE
	var why := Atlas.travel_blocked(town_known(id, town), enemy_near, player.is_busy() or SaveGame.dying)
	if why != "":
		return tr(why)
	if town > 0 or Atlas.place_at(places, here()) == id and player._boat == null and not _isle_of(id).is_empty():
		return _arrive_in_town(place, town)
	return arrive_at(place, true)


## Straight into a settlement: by sea to its island's dock and the rest on foot, or only on foot if you are ashore there already
## (your boat stays where she lies). Time passes for both.
func _arrive_in_town(place: Dictionary, town: int) -> String:
	var player := _player()
	var t: Dictionary = _isle_of(place.id).towns[town]
	if player._boat != null or Atlas.place_at(places, here()) != place.id:
		arrive_at(place, true)
	var from := here()
	var c := Vector2(t.pos[0], t.pos[1])
	var to := c
	var best := INF
	for s: Array in t.get("spots", []):  # (a street corner near the middle, not a well or a stall)
		var d := absf(Vector2(s[0], s[1]).distance_to(c) - 8.0)
		if d < best:
			best = d
			to = Vector2(s[0], s[1])
	var minutes := from.distance_to(to) / WALK
	var followers: Array = get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.following)
	player.global_position = Vector3(to.x, _ground_y(to) + 0.6, to.y)
	player.velocity = Vector3.ZERO
	for i in followers.size():
		followers[i].global_position = player.global_position + Vector3(1.5 + i, 0.5, 1.5)
		followers[i].velocity = Vector3.ZERO
	World.clock.minutes += minutes
	if visible:
		close()
	if _gen() and _gen().terrain:
		_gen().terrain.cover_arrival()
	SaveGame.say(tr("You walk to %s (%d min).") % [t.name, int(minutes)])
	return ""

## Puts you (and your boat, and followers) at a place. Fast travel checks first; the cheat console doesn't.
func arrive_at(place: Dictionary, pass_time: bool) -> String:
	var player := _player()
	var from := here()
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
	var minutes := Atlas.travel_minutes(from, here()) if pass_time else 0.0
	if minutes > 0.0:
		Errands.mates.sailed(minutes)
	World.clock.minutes += minutes
	if visible:
		close()
	if _gen() and _gen().terrain:
		_gen().terrain.cover_arrival()
	player.gain_xp("voyage")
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
	if to == null or here().distance_to(to) < 50.0:
		return
	_route = gen.router.plan(here(), to, World.weather_for(World.clock.minutes))
	var length := 0.0
	for k in range(1, _route.size()):
		length += _route[k - 1].distance_to(_route[k])
	var minutes: float = float(gen.router.timing(_route, World.weather_for(World.clock.minutes))[1]) / CRUISE
	_route_text = "%s · %d h %02d min" % [MapView.length_text(length), int(minutes / 60.0), int(minutes) % 60]
