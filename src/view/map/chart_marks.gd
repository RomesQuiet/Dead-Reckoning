extends Control
## Everything on the chart that keeps its size whatever the zoom: names, symbols, you and your boat, flags, quests,
## people, ships, the route, the ruler, the wind, the grid, the compass rose and the scale. It also lists what can
## be pointed at (map._spots) and shows the card for the one under the pointer.

const MapView := preload("res://src/sim/map_view.gd")
const UiTheme := preload("res://src/view/ui_theme.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
const INK := Color("#f1e9da")
const DARK := Color(0.07, 0.055, 0.043, 0.9)
const GOLD := Color("#e6c88c")
const BRASS := Color("#9c8156")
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
	_places(view, r)
	if map.layer("route"):
		_route(view)
	if map.layer("wind"):
		_wind(r)
	if map.layer("quests"):
		_quests(view, r)
	if map.layer("ships"):
		_ships(view, r)
	if map.layer("marks"):
		_flags(view, r)
	_you(view, r)
	_ruler(view)
	_flush(r)
	_ringed(view)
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


func _spot(at: Vector2, radius: float, title: String, sub := "", island := -1, known := {}) -> void:
	map._spots.append({"at": at, "r": radius, "title": title, "sub": sub, "island": island, "known": known})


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


# --- Places ------------------------------------------------------------------------------------------

## kind -> [drawn from this many metres a pixel, which layer it belongs to, size, how much its name matters]
const KINDS := {"island": [0.0, "", 0.0, 0.0], "town": [26.0, "", 0.0, 0.0], "person": [14.0, "people", 8.5, 36.0], "ship": [400.0, "", 12.0, 78.0],
	"hq": [400.0, "sites", 14.0, 85.0], "fortress": [200.0, "sites", 12.0, 60.0], "base": [60.0, "sites", 11.0, 55.0], "home": [60.0, "", 12.0, 76.0],
	"shipyard": [34.0, "sites", 11.0, 54.0], "dock": [24.0, "sites", 10.0, 40.0], "landmark": [30.0, "sites", 10.5, 48.0], "square": [5.0, "sites", 9.0, 30.0],
	"board": [5.0, "shops", 9.0, 30.0], "shop": [5.0, "shops", 9.5, 38.0], "house": [2.6, "shops", 8.0, 20.0], "grave": [4.0, "sites", 8.0, 18.0]}


## Everything you know, an icon each (Errands.known): bright = you can travel there (hold the right button on it). Big
## things first; an icon that would lie on another one waits until you come closer. The Marines' HQ and fortresses are on
## every chart, pale while you have not been there.
func _places(view: MapView, r: Rect2) -> void:
	var w := view.weight(MapView.BANDS[0])
	var list: Array = map.known_places().duplicate()
	var been: Array = list.filter(func(e: Dictionary) -> bool: return e.kind in ["hq", "fortress"]).map(func(e: Dictionary) -> Vector2: return e.pos)
	for i in map.places.size():
		for s: Dictionary in map.island_of(i).get("sites", []):
			var pos := Vector2(s.pos[0], s.pos[1])
			if s.kind in ["hq", "fortress"] and been.all(func(b: Vector2) -> bool: return b.distance_to(pos) > 60.0):
				list.append({"id": "", "kind": s.kind, "name": tr(SITE_NAMES[s.kind]), "sub": tr("you have not been there"), "pos": pos, "island": i})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return KINDS.get(a.kind, KINDS.house)[3] > KINDS.get(b.kind, KINDS.house)[3])
	var taken: Array = []
	var chosen: String = str(map.shown.get("id", "-"))
	for e: Dictionary in list:
		var k: Array = KINDS.get(e.kind, KINDS.house)
		if float(k[2]) <= 0.0:
			if e.kind == "town":  # (its name and houses are drawn by _towns: it can be pointed at)
				var c := view.to_screen(e.pos)
				if r.has_point(c) and view.mpp < 60.0:
					_spot(c, 16.0, e.name, e.sub, -1, e)
			elif e.kind == "island" and view.mpp > 24.0:
				var c := view.to_screen(e.pos)
				if r.has_point(c):
					_spot(c, 18.0, e.name, e.sub, int(e.get("island", -1)), e)
			continue
		if view.mpp > float(k[0]) and str(e.id) != chosen or k[1] != "" and not map.layer(k[1]):
			continue
		var at := view.to_screen(e.pos)
		if not r.has_point(at):
			continue
		var big: float = k[2]
		if str(e.id) != chosen and taken.any(func(t: Vector3) -> bool: return Vector2(t.x, t.y).distance_to(at) < (t.z + big) * 0.8):
			continue
		taken.append(Vector3(at.x, at.y, big))
		var hot: bool = map._pointer.distance_to(at) < big + 4.0 or str(e.id) == chosen
		icon(self, e.kind, at, big * (1.18 if hot else 1.0), (1.0 if str(e.id) != "" else 0.45) * maxf(w, 0.6), hot)
		_spot(at, big + 5.0, e.name, e.sub, int(e.get("island", -1)), e)
		if view.mpp < float(k[0]) * 0.45 or e.kind in ["ship", "home", "hq"]:
			_ask(e.name, at + Vector2(big + 5.0, 5), 12, Color(INK, w), k[3])


## The place under the held button fills its ring; the one you are off to sends rings out; what the search shows is ringed.
func _ringed(view: MapView) -> void:
	if not map.shown.is_empty() and map.going.is_empty():
		var c := view.to_screen(map.shown.pos)
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
		draw_arc(c, 20.0 + 4.0 * beat, 0.0, TAU, 48, Color(GOLD, 0.9 - 0.5 * beat), 2.0, true)
		map._dirty = true
	if not map.held.is_empty() and map.held_for > 0.08:
		var c := view.to_screen(map.held.pos)
		var full: float = clampf(map.held_for / map.HOLD, 0.0, 1.0)
		draw_circle(c, 27.0, Color(DARK, 0.55))
		icon(self, str(map.held.kind), c, 14.0 + 3.0 * full, 1.0, true)
		draw_arc(c, 27.0, 0.0, TAU, 48, Color(INK, 0.25), 4.0, true)
		draw_arc(c, 27.0, -PI / 2.0, -PI / 2.0 + TAU * full, 48, GOLD, 5.0, true)
		draw_arc(c, 27.0 + 26.0 * (1.0 - full), 0.0, TAU, 48, Color(GOLD, 0.5 * full), 1.5, true)
		var words := tr("Travel to %s") % map.held.name
		var wide := _title.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string_outline(_title, c + Vector2(-wide / 2.0, -46), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 7, DARK)
		draw_string(_title, c + Vector2(-wide / 2.0, -46), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
	if not map.going.is_empty():
		var c := view.to_screen(map.going.pos)
		var t: float = clampf(map.going_for / map.GO, 0.0, 1.0)
		for k in 3:
			var u := clampf(t * 1.6 - k * 0.2, 0.0, 1.0)
			draw_arc(c, 27.0 + 520.0 * u * u, 0.0, TAU, 72, Color(GOLD, 0.8 * (1.0 - u)), 3.0, true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.03, t * t))


## Every icon alike: a dark coin in a thin ring, a pale sign on it. `hot` = pointed at.
static func icon(on: CanvasItem, kind: String, at: Vector2, r: float, w: float, hot := false) -> void:
	on.draw_circle(at, r + 1.5, Color(0, 0, 0, 0.35 * w))
	on.draw_circle(at, r, Color(GOLD, w) if hot else Color(DARK, w))
	on.draw_arc(at, r, 0.0, TAU, 28, Color(GOLD, w), 1.4, true)
	var c := Color(DARK, w) if hot else Color(INK, w)
	var u := r / 10.0
	var p := func(list: Array) -> PackedVector2Array: return PackedVector2Array(list.map(func(v: Vector2) -> Vector2: return at + v * u))
	match kind:
		"dock":  # an anchor
			on.draw_arc(at + Vector2(0, -4.5) * u, 1.7 * u, 0, TAU, 10, c, 1.4 * u, true)
			on.draw_polyline(p.call([Vector2(0, -2.8), Vector2(0, 6)]), c, 1.6 * u, true)
			on.draw_polyline(p.call([Vector2(-3, -1), Vector2(3, -1)]), c, 1.4 * u, true)
			on.draw_arc(at + Vector2(0, 1) * u, 5.0 * u, 0.25, PI - 0.25, 12, c, 1.6 * u, true)
		"shipyard":  # a hull on the stocks
			on.draw_colored_polygon(p.call([Vector2(-6, -1), Vector2(6, -1), Vector2(4, 3), Vector2(-4, 3)]), c)
			on.draw_polyline(p.call([Vector2(-5, 6), Vector2(-3, 3.5), Vector2(3, 3.5), Vector2(5, 6)]), c, 1.4 * u, true)
			on.draw_polyline(p.call([Vector2(0, -1), Vector2(0, -6)]), c, 1.4 * u, true)
		"ship":
			on.draw_colored_polygon(p.call([Vector2(-6, 2), Vector2(6, 2), Vector2(3.5, 6), Vector2(-3.5, 6)]), c)
			on.draw_colored_polygon(p.call([Vector2(-0.6, -6.5), Vector2(-0.6, 0.8), Vector2(-5, 0.8)]), c)
			on.draw_colored_polygon(p.call([Vector2(0.8, -5), Vector2(4.6, 0.8), Vector2(0.8, 0.8)]), c)
		"hq", "fortress", "base":  # battlements; the HQ under a flag
			on.draw_colored_polygon(p.call([Vector2(-5.5, 5.5), Vector2(-5.5, -1), Vector2(5.5, -1), Vector2(5.5, 5.5)]), c)
			for k in 3:
				on.draw_rect(Rect2(at + Vector2(-5.5 + k * 4.1, -4) * u, Vector2(2.8, 3.4) * u), c)
			if kind == "hq":
				on.draw_polyline(p.call([Vector2(0, -3), Vector2(0, -8)]), c, 1.2 * u, true)
				on.draw_colored_polygon(p.call([Vector2(0, -8), Vector2(4.5, -6.6), Vector2(0, -5.2)]), c)
		"home", "house":
			on.draw_colored_polygon(p.call([Vector2(0, -6.5), Vector2(6.5, -0.5), Vector2(-6.5, -0.5)]), c)
			on.draw_rect(Rect2(at + Vector2(-4.5, -0.5) * u, Vector2(9, 6) * u), c)
			on.draw_rect(Rect2(at + Vector2(-1.3, 2) * u, Vector2(2.6, 3.5) * u), Color(DARK, w) if not hot else Color(GOLD, w))
			if kind == "home":
				on.draw_circle(at + Vector2(0, -2.6) * u, 1.3 * u, Color(DARK, w) if not hot else Color(GOLD, w))
		"shop":  # scales
			on.draw_polyline(p.call([Vector2(0, -6), Vector2(0, 5.5)]), c, 1.4 * u, true)
			on.draw_polyline(p.call([Vector2(-5.5, -4), Vector2(5.5, -4)]), c, 1.4 * u, true)
			on.draw_polyline(p.call([Vector2(-3, 5.8), Vector2(3, 5.8)]), c, 1.6 * u, true)
			for side: float in [-5.0, 5.0]:
				on.draw_polyline(p.call([Vector2(side, -4), Vector2(side - 2.4, 0.8), Vector2(side + 2.4, 0.8), Vector2(side, -4)]), c, 0.9 * u, true)
				on.draw_arc(at + Vector2(side, 0.8) * u, 2.4 * u, 0, PI, 8, c, 1.4 * u, true)
		"board":  # a sheet on a post
			on.draw_rect(Rect2(at + Vector2(-5.5, -6) * u, Vector2(11, 7.5) * u), c)
			on.draw_polyline(p.call([Vector2(0, 1.5), Vector2(0, 7)]), c, 1.6 * u, true)
			for k in 2:
				on.draw_polyline(p.call([Vector2(-3.4, -3.8 + k * 2.6), Vector2(3.4, -3.8 + k * 2.6)]), Color(DARK, w) if not hot else Color(GOLD, w), 1.0 * u)
		"person":
			on.draw_circle(at + Vector2(0, -3) * u, 2.9 * u, c)
			on.draw_colored_polygon(p.call([Vector2(-5, 6), Vector2(-3.8, 1.8), Vector2(0, 0.6), Vector2(3.8, 1.8), Vector2(5, 6)]), c)
		"town", "square":
			on.draw_colored_polygon(p.call([Vector2(-6.5, 5), Vector2(-6.5, -0.5), Vector2(-3.7, -3.5), Vector2(-1, -0.5), Vector2(-1, 5)]), c)
			on.draw_colored_polygon(p.call([Vector2(0, 5), Vector2(0, -3), Vector2(3.2, -6.5), Vector2(6.4, -3), Vector2(6.4, 5)]), c)
		"island":
			on.draw_colored_polygon(p.call([Vector2(-7, 4), Vector2(-2.5, -3.5), Vector2(0, 0), Vector2(2.2, -2), Vector2(7, 4)]), c)
		"quest":
			on.draw_colored_polygon(p.call([Vector2(0, -6.5), Vector2(5.5, 0), Vector2(0, 6.5), Vector2(-5.5, 0)]), c)
		"flag":
			on.draw_polyline(p.call([Vector2(-3, 6), Vector2(-3, -6)]), c, 1.4 * u, true)
			on.draw_colored_polygon(p.call([Vector2(-3, -6), Vector2(5, -3.5), Vector2(-3, -1)]), c)
		"grave":
			on.draw_polyline(p.call([Vector2(0, -6), Vector2(0, 6)]), c, 2.0 * u, true)
			on.draw_polyline(p.call([Vector2(-4, -2.5), Vector2(4, -2.5)]), c, 2.0 * u, true)
		_:  # a landmark: a standing stone with a light on it
			on.draw_colored_polygon(p.call([Vector2(-4.5, 6), Vector2(-2.2, -4), Vector2(0, -6.5), Vector2(2.2, -4), Vector2(4.5, 6)]), c)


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

## Your quests: the one you follow bright, with the ground to search round it; the others small and pale.
func _quests(view: MapView, r: Rect2) -> void:
	for q: Dictionary in Errands.log.all():
		for m: Dictionary in q.marks:
			var at := view.to_screen(Vector2(m.pos.x, m.pos.z))
			var wide := float(m.get("radius", 0.0)) * view.scale()
			if not r.grow(wide).has_point(at):
				continue
			if wide > 6.0:  # somewhere in here
				draw_circle(at, wide, Color(GOLD, 0.13 if q.tracked else 0.05), true, -1.0, true)
				var n := clampi(int(wide / 6.0), 16, 80)
				for k in n:
					draw_arc(at, wide, TAU * k / n, TAU * (k + 0.55) / n, 5, Color(GOLD, 0.9 if q.tracked else 0.35), 2.0 if q.tracked else 1.0, true)
			icon(self, "quest", at, 12.0 if q.tracked else 8.5, 1.0 if q.tracked else 0.6, bool(q.tracked))
			_spot(at, 14.0, str(m.name), tr("The quest you follow") if q.tracked else str(q.title))
			if q.tracked:
				_ask(str(m.name), at + Vector2(15, -6), 14, GOLD, 90.0)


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
		var text: String = map.flag_name(i)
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
	if map._dragging or not r.has_point(at) or not map.held.is_empty() or map.search.typing():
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
	var facts: PackedStringArray = []
	var isle: int = spot.get("island", -1) if not spot.is_empty() else map._hover
	if isle >= 0 and isle < map.places.size() and (spot.is_empty() or spot.get("known", {}).get("kind", "") == "island"):
		facts = describe(isle)
	if str(spot.get("known", {}).get("id", "")) != "":
		facts.append(tr("Hold the right button to travel here"))
	var w := maxf(_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x, _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)
	for f in facts:
		w = maxf(w, _font.get_string_size(f, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)
	w += 28.0
	var h := (66.0 if sub != "" else 40.0) + 24.0 * facts.size()
	var p := at + Vector2(18, 18)
	p.x = minf(p.x, r.size.x - w - 4.0)
	p.y = minf(p.y, r.size.y - h - 4.0)
	if _tip == null:
		_tip = UiTheme.slim(0.93)
	_tip.paint(get_canvas_item(), Rect2(p, Vector2(w, h)))
	draw_string(_font, p + Vector2(14, 28), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, GOLD)
	if sub != "":
		draw_string(_font, p + Vector2(14, 54), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	for i in facts.size():
		draw_string(_font, p + Vector2(14, (78.0 if sub != "" else 52.0) + 24.0 * i), facts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiTheme.DIM)


var _tip: StyleBox


## An island in a few lines: only what you saw or were told.
func describe(i: int) -> PackedStringArray:
	var out := PackedStringArray()
	var p: Dictionary = map.places[i]
	if not map.known(i):
		return [tr("You haven't set foot there.")]
	if p.has("biome"):
		out.append(tr(String(p.biome)) + ("" if p.get("culture_name", "") == "" else " · " + tr(String(p.culture_name))))
	if World.seen.has(p.id):  # what you SAW there, last time (nobody tells the map what changed since)
		var seen: Dictionary = World.seen[p.id]
		out.append((tr("ruled by %s") % seen.ruler if seen.ruler != "" else tr("free")) + tr(" · pop %d · food %d days · mood %d%%%s") % [seen.population, int(seen.stock), int(seen.mood * 100.0), tr(" · UNREST") if seen.unrest else ""])
		if seen.has("prices"):
			out.append(tr("meal %d · timber %d · iron %d · cloth %d") % [seen.prices.food, seen.prices.timber, seen.prices.iron, seen.prices.cloth])
		out.append(tr("(seen %s)") % preload("res://src/sim/atlas.gd").seen_text(seen.minutes, World.clock.minutes))
	var player: Node = map._player()
	if player and p.name in player.ways_known:
		const Customs := preload("res://src/sim/customs.gd")
		var ways: Dictionary = map._gen().ways_of(str(p.name))
		var left := Customs.days_to(ways, int(World.clock.minutes / 1440.0))
		out.append(tr("They greet with \"%s\" and keep %s (%s)") % [ways.greet, ways.feast.name, tr("today") if left == 0 else tr("in %d days") % left])
	return out
