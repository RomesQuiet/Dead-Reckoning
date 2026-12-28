extends Control
## Everything on the chart that keeps its size whatever the zoom: names, symbols, you and your boat, flags, quests,
## people, ships, the route, the ruler, the wind, the grid, the compass rose and the scale. It also lists what can
## be pointed at (map._spots) and shows the card for the one under the pointer.

const MapView := preload("res://src/sim/map_view.gd")
const UiTheme := preload("res://src/view/ui_theme.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
const INK := Color("#f4e8cf")
const DARK := Color(0.09, 0.05, 0.03, 0.9)
const GOLD := Color("#f3cf85")
const BRASS := Color("#b07f36")
const RED := Color("#e0483c")
const PEOPLE := Color("#f0a24a")
const SITE_NAMES := {"hq": "Marine HQ", "fortress": "Marine fortress", "base": "Marine base", "shipyard": "Shipyard"}  ## ADR-005: no other kinds of building
const RANKS := ["city", "town", "village", "hamlet"]
const LETTER := 1.4  ## every name on the chart, this much bigger than the sizes below (2026-12-28: too small to read)

var map: Control
var _asks: Array = []  ## this draw's labels (placed by priority, none on top of another)
var _font: Font
var _title: Font


func _draw() -> void:
	if map == null or map.places.is_empty():
		return
	_font = map.get_theme_default_font()
	if _title == null:
		_title = UiTheme.title_font()
	_asks = []
	map._spots = []
	var view: MapView = map.view
	var r := Rect2(Vector2.ZERO, size)
	if map.layer("grid"):
		_grid(view, r)
	_islands(view, r)
	_towns(view, r)
	if map.layer("sites"):
		_sites(view, r)
	if map.layer("route"):
		_route(view)
	if map.layer("wind"):
		_wind(r)
	if map.layer("people"):
		_people(view, r)
	if map.layer("quests"):
		_quests(view, r)
	if map.layer("ships"):
		_ships(view, r)
	if map.layer("marks"):
		_flags(view, r)
	_you(view, r)
	_ruler(view)
	_flush(r)
	_compass(Vector2(r.end.x - 66.0, 78.0))
	_scale_bar(view, r)
	if map._pad:
		var c := r.get_center()
		draw_arc(c, 11.0, 0, TAU, 24, DARK, 4.0, true)
		draw_arc(c, 11.0, 0, TAU, 24, GOLD, 2.0, true)
	_tooltip(r)


# --- Names -------------------------------------------------------------------------------------------

func _ask(text: String, at: Vector2, size_px: int, color: Color, prio: float, centred := false, angle := 0.0, title := false) -> void:
	var font := _title if title else _font
	size_px = roundi(size_px * LETTER)
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	var off := Vector2(-sz.x / 2.0 if centred else 0.0, 0.0)
	var box := Rect2(off + Vector2(0, -sz.y * 0.7), Vector2(sz.x, sz.y * 0.85))
	var fit := box if angle == 0.0 else Transform2D(angle, Vector2.ZERO) * box
	fit.position += at
	_asks.append({"text": text, "at": at, "off": off, "size": size_px, "color": color, "prio": prio, "rect": fit, "angle": angle, "font": font})


func _flush(r: Rect2) -> void:
	for i: int in MapView.place_labels(_asks, r):
		var a: Dictionary = _asks[i]
		draw_set_transform(a.at, a.angle)
		draw_string_outline(a.font, a.off, a.text, HORIZONTAL_ALIGNMENT_LEFT, -1, a.size, 7, Color(DARK, a.color.a * 0.85))
		draw_string(a.font, a.off, a.text, HORIZONTAL_ALIGNMENT_LEFT, -1, a.size, a.color)
	draw_set_transform(Vector2.ZERO)


func _spot(at: Vector2, radius: float, title: String, sub := "", island := -1) -> void:
	map._spots.append({"at": at, "r": radius, "title": title, "sub": sub, "island": island})


# --- Islands and towns -------------------------------------------------------------------------------

func _islands(view: MapView, r: Rect2) -> void:
	var names := view.weight(MapView.BANDS[0] * 3.0)
	for i in map.places.size():
		var p: Dictionary = map.places[i]
		var c := view.to_screen(p.center)
		var reach: float = float(p.radius) * view.scale()
		if not r.grow(reach + 6.0).has_point(c):
			continue
		var known: bool = map.known(i)
		var big := maxf(reach, 5.0)
		if not known:  # mist: something is there, nobody has told you its shape
			for k in 4:
				draw_circle(c, big * (1.05 - k * 0.2), Color(0.86, 0.82, 0.7, 0.11), true, -1.0, true)
			if reach > 14.0:
				_ask("?", c + Vector2(0, 6), clampi(int(reach * 0.4), 16, 44), Color(INK, 0.6), 60.0, true, 0.0, true)
		elif not map.chart.has_island(_island_number(i)):  # not charted yet (or a hand-made island): a plain disc
			draw_circle(c, big, Color("#6e8450"), true, -1.0, true)
		var seen: Dictionary = World.seen.get(p.id, {})
		if known and map.layer("rulers") and String(seen.get("color", "")) != "":
			draw_arc(c, big + 2.0, 0, TAU, 72, Color(seen.color, 0.85), 3.0, true)
		if i == map._selected:
			_ring(c, big + 7.0, GOLD)
		elif i == map._hover:
			_ring(c, big + 7.0, Color(INK, 0.55))
		if not map.layer("names") or reach > size.y * 0.9:
			continue
		var text: String = str(p.name).to_upper() if known else tr("Unknown island")
		if not known and names <= 0.0:
			continue
		var at := c + Vector2(0, -big - 9.0) if reach > 9.0 else c + Vector2(0, -12.0)
		var col := Color(INK, 1.0) if known else Color(0.8, 0.72, 0.56, names * 0.9)
		_ask(text, at, clampi(13 + int(reach / 22.0), 13, 26) if known else 13, col, (88.0 if i == map._selected else 80.0) if known else 6.0, true, 0.0, known)
		if known and map.layer("rulers") and String(seen.get("ruler", "")) != "" and reach > 30.0:
			_ask(tr("ruled by %s") % seen.ruler, c + Vector2(0, -big + 8.0), 13, Color(seen.color).lightened(0.45), 42.0, true)


func _ring(c: Vector2, radius: float, col: Color) -> void:
	var n := clampi(int(radius / 5.0), 12, 90)
	for k in n:  # a dashed ring, as if penned round it
		var a := TAU * k / n
		draw_arc(c, radius, a, a + TAU / n * 0.62, 6, DARK, 4.0, true)
		draw_arc(c, radius, a, a + TAU / n * 0.62, 6, col, 2.0, true)


func _island_number(i: int) -> int:
	var gen: Node = map._gen()
	if gen:
		for k in gen.world.islands.size():
			if gen.world.islands[k].name == map.places[i].name:
				return k
	return -1


func _towns(view: MapView, r: Rect2) -> void:
	var dots := view.weight(MapView.BANDS[0])
	if dots <= 0.0 or not map.layer("names"):
		return
	var seen_world := view.world_rect()
	var street_names := view.weight(1.6)
	for i in map.places.size():
		var p: Dictionary = map.places[i]
		if not map.known(i) or not seen_world.grow(float(p.radius)).has_point(p.center):
			continue
		var isl: Dictionary = map.island_of(i)
		for town: Dictionary in isl.get("towns", []):
			var c := view.to_screen(Vector2(town.pos[0], town.pos[1]))
			var wide := float(town.radius) * view.scale()
			if not r.grow(wide).has_point(c) or town.get("name", "") == "":
				continue
			var rank := str(town.get("rank", "hamlet"))
			if view.mpp >= 16.0 or not map.layer("towns"):  # too far to see its houses: a symbol
				var big := 5.5 - 0.9 * maxi(RANKS.find(rank), 0)
				draw_circle(c, big + 1.5, Color(DARK, dots))
				draw_circle(c, big, Color(INK, dots))
				if RANKS.find(rank) < 2:
					draw_circle(c, big * 0.4, Color(RED, dots))
			_spot(c, maxf(minf(wide, 30.0), 10.0), str(town.name), "%s · %s" % [tr(rank), p.name], i)
			var labels := view.weight(MapView.BANDS[1] * 1.6)
			if labels > 0.0:
				var at := c + Vector2(0, -clampf(wide, 8.0, size.y * 0.3) - 6.0)
				_ask(str(town.name), at, 15 if view.mpp > 3.0 else 19, Color(GOLD, labels), 70.0 - 5.0 * RANKS.find(rank), true, 0.0, true)
		if street_names > 0.0 and map.layer("towns"):
			_street_names(view, r, isl, street_names)


## Each street's longest piece carries its name, written along it.
func _street_names(view: MapView, r: Rect2, isl: Dictionary, weight: float) -> void:
	var longest := {}
	var gen: Node = map._gen()
	for town: Dictionary in isl.get("towns", []):
		if not r.grow(float(town.radius) * view.scale() + 60.0).has_point(view.to_screen(Vector2(town.pos[0], town.pos[1]))):
			continue
		for st: Dictionary in gen._streets.get(town.get("streets_key", ""), []):
			var a := view.to_screen(Vector2(st.from[0], st.from[1]))
			var b := view.to_screen(Vector2(st.to[0], st.to[1]))
			var key: String = str(st.get("street", ""))
			if key != "" and (r.has_point(a) or r.has_point(b)) and a.distance_to(b) > longest.get(key, [a, b, 0.0])[2]:
				longest[key] = [a, b, a.distance_to(b)]
	for street: String in longest:
		var e: Array = longest[street]
		var angle: float = (e[1] - e[0]).angle()
		if absf(angle) > PI / 2.0:
			angle += PI  # never upside down
		_ask(street, (e[0] + e[1]) / 2.0 + Vector2(0, 4).rotated(angle), 13, Color(INK, weight), 20.0, true, angle)


# --- Places of interest ------------------------------------------------------------------------------

## Marine places: the HQ and the fortresses are on every chart (the whole sea knows them); bases, shipyards, docks and
## notice boards only on islands you have been to.
func _sites(view: MapView, r: Rect2) -> void:
	var w := view.weight(MapView.BANDS[0])
	if w <= 0.0:
		return
	var gen: Node = map._gen()
	if gen == null:
		return
	var me: Node3D = map._player()
	if view.mpp < 22.0 and me and me.get("found_places") != null:  # landmarks you have found
		for f: Array in me.found_places:
			var at := view.to_screen(Vector2(f[1], f[2]))
			if r.has_point(at):
				landmark(self, at, w)
				_spot(at, 9.0, tr(str(f[0])), tr("Landmark"))
				_ask(tr(str(f[0])), at + Vector2(9, 4), 12, Color(INK, w), 34.0)
	for i in map.places.size():
		var isl: Dictionary = map.island_of(i)
		if isl.is_empty():
			continue
		var seen: bool = map.known(i)
		if seen and view.mpp < 24.0 and isl.has("dock"):  # every dock sells boats
			for d: Array in [isl.dock] + isl.get("wharves", []):
				var at := view.to_screen(Vector2(d[0], d[1]))
				if r.has_point(at):
					anchor(self, at, w)
					_spot(at, 10.0, tr("Dock"), tr("Boats for sale · %s") % isl.name, i)
					if view.mpp < 9.0:
						_ask(tr("Dock"), at + Vector2(10, 5), 12, Color(INK, w), 40.0)
		for s: Dictionary in isl.get("sites", []):
			if not seen and not s.kind in ["hq", "fortress"]:
				continue
			var at := view.to_screen(Vector2(s.pos[0], s.pos[1]))
			if not r.has_point(at):
				continue
			match str(s.kind):
				"shipyard": shipyard(self, at, w)
				"base": base(self, at, w)
				_: fort(self, at, 11.0 if s.kind == "hq" else 8.5, w)
			_spot(at, 12.0, tr(SITE_NAMES[s.kind]), isl.name if seen else tr("Unknown island"), i)
			if view.mpp < 30.0:
				_ask(tr(SITE_NAMES[s.kind]), at + Vector2(12, 4), 13, Color(INK, w), 85.0 if s.kind == "hq" else 58.0)


## The symbols (also drawn by the legend, chart_tools.gd).
static func fort(on: CanvasItem, at: Vector2, size_px: float, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 10:  # a star fort
		pts.append(at + Vector2.from_angle(TAU * k / 10.0 - PI / 2.0) * (size_px if k % 2 == 0 else size_px * 0.55))
	on.draw_colored_polygon(pts, Color(RED, w))
	pts.append(pts[0])
	on.draw_polyline(pts, Color(DARK, w), 1.6, true)


static func base(on: CanvasItem, at: Vector2, w: float) -> void:
	on.draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), Color(0.9, 0.9, 0.95, w))
	on.draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), Color(DARK, w), false, 1.6)
	on.draw_line(at + Vector2(-6, -6), at + Vector2(6, 6), Color(0.22, 0.36, 0.6, w), 2.0)
	on.draw_line(at + Vector2(6, -6), at + Vector2(-6, 6), Color(0.22, 0.36, 0.6, w), 2.0)


static func anchor(on: CanvasItem, at: Vector2, w: float) -> void:
	on.draw_circle(at, 8.0, Color(DARK, w * 0.9))
	var c := Color(INK, w)
	on.draw_arc(at + Vector2(0, -4), 1.8, 0, TAU, 10, c, 1.4, true)
	on.draw_line(at + Vector2(0, -2.5), at + Vector2(0, 5), c, 1.6, true)
	on.draw_line(at + Vector2(-2.8, -0.8), at + Vector2(2.8, -0.8), c, 1.4, true)
	on.draw_arc(at + Vector2(0, 0.6), 4.6, 0.25, PI - 0.25, 12, c, 1.5, true)


static func shipyard(on: CanvasItem, at: Vector2, w: float) -> void:
	on.draw_circle(at, 8.0, Color(GOLD, w))
	on.draw_arc(at, 8.0, 0, TAU, 20, Color(DARK, w), 1.6, true)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(-5, 1), at + Vector2(5, 1), at + Vector2(3, 5), at + Vector2(-3, 5)]), Color(DARK, w))
	on.draw_line(at + Vector2(0, -5.5), at + Vector2(0, 1), Color(DARK, w), 1.5)
	on.draw_colored_polygon(PackedVector2Array([at + Vector2(1, -5), at + Vector2(5, -1), at + Vector2(1, -1)]), Color(DARK, w))


static func landmark(on: CanvasItem, at: Vector2, w: float) -> void:
	var tri := PackedVector2Array([at + Vector2(0, -7), at + Vector2(6, 4), at + Vector2(-6, 4)])
	on.draw_colored_polygon(tri, Color(0.82, 0.68, 0.42, w))
	tri.append(tri[0])
	on.draw_polyline(tri, Color(DARK, w), 1.4, true)


static func quest(on: CanvasItem, at: Vector2) -> void:
	for k in 2:
		var col := DARK if k == 0 else Color("#ffd94a")
		var wide := 6.0 if k == 0 else 3.0
		on.draw_line(at + Vector2(-6, -6), at + Vector2(6, 6), col, wide, true)
		on.draw_line(at + Vector2(-6, 6), at + Vector2(6, -6), col, wide, true)


static func flag(on: CanvasItem, at: Vector2, col: Color) -> void:
	on.draw_circle(at, 2.5, DARK)
	on.draw_line(at, at + Vector2(0, -20), DARK, 2.5, true)
	var cloth := PackedVector2Array([at + Vector2(1, -20), at + Vector2(15, -15), at + Vector2(1, -10)])
	on.draw_colored_polygon(cloth, col)
	cloth.append(cloth[0])
	on.draw_polyline(cloth, DARK, 1.2, true)


## A hull seen from above, bow along `fwd`.
static func hull(on: CanvasItem, at: Vector2, fwd: Vector2, size_px: float, col: Color) -> void:
	var side := fwd.orthogonal() * size_px * 0.42
	var pts := PackedVector2Array([at + fwd * size_px, at + fwd * size_px * 0.2 + side, at - fwd * size_px * 0.7 + side * 0.7,
		at - fwd * size_px * 0.7 - side * 0.7, at + fwd * size_px * 0.2 - side])
	on.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	on.draw_polyline(pts, DARK, 1.5, true)


static func arrow(on: CanvasItem, at: Vector2, fwd: Vector2, size_px: float, col: Color) -> void:
	var side := fwd.orthogonal() * size_px * 0.6
	var pts := PackedVector2Array([at + fwd * size_px, at - fwd * size_px * 0.7 + side, at - fwd * size_px * 0.25, at - fwd * size_px * 0.7 - side])
	on.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	on.draw_polyline(pts, DARK, 2.0, true)


# --- What moves --------------------------------------------------------------------------------------

func _people(view: MapView, r: Rect2) -> void:
	for who: Array in map.panel.met():  # [name, minutes, x, z]: where you last saw them
		var at := view.to_screen(Vector2(who[2], who[3]))
		if r.has_point(at) and view.mpp < 40.0:
			draw_circle(at, 4.5, DARK)
			draw_circle(at, 3.0, PEOPLE)
			_spot(at, 8.0, who[0], preload("res://src/sim/atlas.gd").seen_text(who[1], World.clock.minutes))
			if view.mpp < 8.0:
				_ask(who[0], at + Vector2(7, 4), 12, PEOPLE, 36.0)


func _quests(view: MapView, r: Rect2) -> void:
	for m: Dictionary in Quests.markers():  # where someone told you to go
		var at := view.to_screen(Vector2(m.pos.x, m.pos.z))
		if r.has_point(at):
			quest(self, at)
			_spot(at, 10.0, str(m.name), tr("Quest"))
			_ask(str(m.name), at + Vector2(10, -6), 14, Color("#ffd94a"), 90.0)


func _ships(view: MapView, r: Rect2) -> void:
	for group: String in ["order_ship", "traffic_ship"]:  # only ships in sight exist as nodes: the information rule
		for n: Node3D in map.get_tree().get_nodes_in_group(group):
			var at := view.to_screen(Vector2(n.global_position.x, n.global_position.z))
			if r.has_point(at):
				var fwd := Vector2(-n.global_basis.z.x, -n.global_basis.z.z).normalized()
				hull(self, at, fwd, 8.0, Color("#e9dcae"))
				_spot(at, 10.0, tr("A ship"), tr("in sight"))


func _flags(view: MapView, r: Rect2) -> void:
	var player: Node = map._player()
	if player == null:
		return
	for i in player.marks.size():
		var m: Array = player.marks[i]
		var at := view.to_screen(Vector2(m[0], m[1]))
		if not r.grow(24.0).has_point(at):
			continue
		var col := GOLD if i == player.waypoint else INK
		var text: String = map.panel.flag_name(i)
		flag(self, at, col)
		_spot(at + Vector2(3, -8), 14.0, text, tr("Waypoint") if i == player.waypoint else tr("Your flag"))
		_ask(text, at + Vector2(7, 9), 12, col, 92.0 if i == player.waypoint else 72.0)


func _you(view: MapView, r: Rect2) -> void:
	var player: Node3D = map._player()
	if player == null:
		return
	var boat := map.get_tree().get_first_node_in_group("boat") as Node3D
	if boat:
		var at := view.to_screen(Vector2(boat.global_position.x, boat.global_position.z))
		if r.has_point(at):
			var fwd := Vector2(-boat.global_basis.z.x, -boat.global_basis.z.z).normalized()
			hull(self, at, fwd, 11.0, Color("#b98a52"))
			_spot(at, 12.0, tr("Your boat"))
	var pos := view.to_screen(map.here())
	var cam := map.get_viewport().get_camera_3d()
	var look := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z).normalized() if cam else Vector2.UP
	if r.grow(-12.0).has_point(pos):
		draw_circle(pos, 15.0, Color(RED, 0.22), true, -1.0, true)
		arrow(self, pos, look, 11.0, RED)
		_spot(pos, 12.0, tr("You"), tr("the way you look"))
		_ask(tr("You"), pos + Vector2(14, 5), 15, Color("#ff8a78"), 100.0)
		return
	var c := r.get_center()  # off the chart: an arrow on its edge pointing back at you
	var dir := (pos - c).normalized()
	var reach := minf(absf((c.x - 30.0) / dir.x) if dir.x != 0.0 else INF, absf((c.y - 30.0) / dir.y) if dir.y != 0.0 else INF)
	arrow(self, c + dir * reach, dir, 13.0, RED)
	_ask(MapView.length_text(map.here().distance_to(view.center)), c + dir * (reach - 30.0), 13, Color("#ff8a78"), 99.0, true)


## The route to your waypoint (or the place you picked): a gold line with arrows, and how far and how long.
func _route(view: MapView) -> void:
	var route: PackedVector2Array = map._route
	if route.size() < 2:
		return
	var pts := PackedVector2Array()
	for v in route:
		pts.append(view.to_screen(v))
	draw_polyline(pts, DARK, 6.0, true)
	draw_polyline(pts, GOLD, 2.5, true)
	var along := 0.0
	for k in range(1, pts.size()):
		var seg := pts[k] - pts[k - 1]
		var len_px := seg.length()
		if len_px < 1.0:
			continue
		var dir := seg / len_px
		var t := 80.0 - fmod(along, 80.0)
		while t < len_px:
			var c := pts[k - 1] + dir * t
			if Rect2(Vector2.ZERO, size).has_point(c):
				arrow(self, c, dir, 6.0, GOLD)
			t += 80.0
		along += len_px
	_ask(map._route_text, pts[pts.size() - 1] + Vector2(12, -24), 15, GOLD, 95.0)


## The ruler (R): the straight distance from point to point and how long it sails.
func _ruler(view: MapView) -> void:
	if not map.measuring:
		return
	var pts := PackedVector2Array()
	for v: Vector2 in map.measure:
		pts.append(view.to_screen(v))
	var world: PackedVector2Array = map.measure.duplicate()
	if not world.is_empty() and Rect2(Vector2.ZERO, size).has_point(map._pointer):
		pts.append(map._pointer)
		world.append(view.to_world(map._pointer))
	var total := 0.0
	for k in range(1, pts.size()):
		var d := world[k - 1].distance_to(world[k])
		total += d
		draw_line(pts[k - 1], pts[k], DARK, 5.0, true)
		draw_line(pts[k - 1], pts[k], Color("#8fe0ff"), 2.0, true)
		_ask(MapView.length_text(d), (pts[k - 1] + pts[k]) / 2.0, 13, Color("#8fe0ff"), 97.0, true)
	for p in pts:
		draw_circle(p, 4.5, DARK)
		draw_circle(p, 3.0, Color("#8fe0ff"))
	var minutes: float = total / map.CRUISE
	var text := tr("Click to measure") if pts.size() < 2 else tr("%s · about %d h %02d min at sea") % [MapView.length_text(total), int(minutes / 60.0), int(minutes) % 60]
	_ask(text, Vector2(size.x / 2.0, size.y - 34.0), 17, Color("#8fe0ff"), 101.0, true)


# --- The chart's furniture ---------------------------------------------------------------------------

## Grid lines every round number of metres (at least ~110 px apart), labelled in the margins.
func _grid(view: MapView, r: Rect2) -> void:
	var step := MapView.nice_step(view.mpp * 110.0)
	var w := view.world_rect()
	var line := Color(1, 0.95, 0.8, 0.16)
	var x := ceilf(w.position.x / step) * step
	while x < w.end.x:
		var sx := view.to_screen(Vector2(x, 0)).x
		draw_line(Vector2(sx, 0), Vector2(sx, r.size.y), line, 1.0)
		draw_string(_font, Vector2(sx + 3, r.size.y - 4), MapView.length_text(absf(x)) + (" E" if x > 0.0 else (" W" if x < 0.0 else "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(INK, 0.75))
		x += step
	var z := ceilf(w.position.y / step) * step
	while z < w.end.y:
		var sy := view.to_screen(Vector2(0, z)).y
		draw_line(Vector2(0, sy), Vector2(r.size.x, sy), line, 1.0)
		draw_string(_font, Vector2(3, sy - 3), MapView.length_text(absf(z)) + (" S" if z > 0.0 else (" N" if z < 0.0 else "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(INK, 0.75))
		z += step


## The wind: a lattice of arrows, longer the stronger it blows.
func _wind(r: Rect2) -> void:
	var wind: Vector2 = World.wind
	if wind.length() < 0.01:
		return
	var dir := wind.normalized()
	var len_px := 14.0 + 22.0 * minf(wind.length(), 1.0)
	var col := Color(0.85, 0.93, 1.0, 0.3)
	var gx := 130.0
	var y := gx / 2.0
	while y < r.size.y:
		var x := gx / 2.0 + (gx / 2.0 if int(y / gx) % 2 == 1 else 0.0)
		while x < r.size.x:
			var a := Vector2(x, y) - dir * len_px / 2.0
			var b := Vector2(x, y) + dir * len_px / 2.0
			draw_line(a, b, col, 1.6, true)
			var side := dir.orthogonal() * 4.0
			draw_colored_polygon(PackedVector2Array([b + dir * 5.0, b - dir * 3.0 + side, b - dir * 3.0 - side]), col)
			x += gx
		y += gx


func _compass(c: Vector2) -> void:
	draw_circle(c, 34.0, Color(DARK, 0.55), true, -1.0, true)
	draw_arc(c, 34.0, 0, TAU, 48, BRASS, 1.5, true)
	draw_arc(c, 29.0, 0, TAU, 48, Color(BRASS, 0.6), 1.0, true)
	for k in 8:  # the long points over the short ones
		var long := k % 2 == 0
		var dir := Vector2.from_angle(TAU * k / 8.0 - PI / 2.0)
		var tip := c + dir * (31.0 if long else 20.0)
		var side := dir.orthogonal() * (5.5 if long else 3.5)
		draw_colored_polygon(PackedVector2Array([tip, c + side, c]), RED if k == 0 else GOLD)
		draw_colored_polygon(PackedVector2Array([tip, c, c - side]), Color("#8c2a22") if k == 0 else BRASS)
	draw_string_outline(_title, c + Vector2(-20, -40), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, 6, DARK)
	draw_string(_title, c + Vector2(-20, -40), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, INK)


func _scale_bar(view: MapView, r: Rect2) -> void:
	var len_m := MapView.nice_step(view.mpp * 130.0)
	var px := len_m / view.mpp
	var at := Vector2(r.size.x - px - 22.0, r.size.y - 28.0)
	draw_rect(Rect2(at + Vector2(-10, -28), Vector2(px + 20, 42)), Color(DARK, 0.6))
	for k in 4:  # a chart's striped scale
		draw_rect(Rect2(at + Vector2(px / 4.0 * k, 0), Vector2(px / 4.0, 5)), INK if k % 2 == 0 else BRASS)
	draw_rect(Rect2(at, Vector2(px, 5)), DARK, false, 1.0)
	draw_string(_font, at + Vector2(0, -6), MapView.length_text(len_m), HORIZONTAL_ALIGNMENT_CENTER, px, 20, INK)


## The card for what is under the pointer (or the crosshair).
func _tooltip(r: Rect2) -> void:
	var at: Vector2 = r.get_center() if map._pad else map._pointer
	if map._dragging or not r.has_point(at) or map.layers_open:
		return
	var spot: Dictionary = map._spot_at(at)
	var title: String = spot.get("title", "")
	var sub: String = spot.get("sub", "")
	if spot.is_empty():
		var i: int = map._hover
		if i < 0 or i >= map.places.size() or float(map.places[i].radius) * map.view.scale() > r.size.y * 0.4:
			return
		title = map.places[i].name if map.known(i) else tr("Unknown island")
		sub = MapView.length_text(map.here().distance_to(map.places[i].center))
	var w := maxf(_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x, _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x) + 28.0
	var h := 66.0 if sub != "" else 40.0
	var p := at + Vector2(18, 18)
	p.x = minf(p.x, r.size.x - w - 4.0)
	p.y = minf(p.y, r.size.y - h - 4.0)
	draw_rect(Rect2(p, Vector2(w, h)), Color(0.11, 0.06, 0.04, 0.95))
	draw_rect(Rect2(p, Vector2(w, h)), BRASS, false, 1.5)
	draw_string(_font, p + Vector2(14, 28), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, GOLD)
	if sub != "":
		draw_string(_font, p + Vector2(14, 54), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
