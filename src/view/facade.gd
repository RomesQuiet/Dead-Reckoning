extends RefCounted
## Houses assembled from parts made in code, by a grammar driven by the house's seed (developer, 2026-12-14: "code built
## parts, and through a script generate a building through the seed"; "brick building code, stored in RAM and on disk").
##
## The grammar (house level, from the name): a STYLE (plain, classical, timber, townhouse, arid), how wide a bay is, and
## per floor which kind of window. Each face of each floor is split into bays; the front is symmetric round the door.
## The PARTS are code that makes geometry in the face's own frame (u across, v up, w out of the wall): wall panels cut
## round the holes, reveals through the wall, windows (plain, arched, double, tall with a little iron balcony, small),
## frames, glazing bars, glass, shutters, stone sills, lintels and keystones, arches, pilasters, quoins, timber posts,
## rails and braces, a rusticated ground floor, floor bands, cornices with dentils, beam ends. One mesh per floor
## (player.gd hides the floors above you indoors); surfaces: wall, stone, wood, paint (shutters), glass, iron. Kept in
## memory and on disk with the save (building_cache.gd). Looks only: the walls you bump into are boxes
## (island_builder._wall_box); the door stays house_style.gd's (its frame and the door that swings).

const Cache := preload("res://src/view/building_cache.gd")
const STYLES := ["plain", "plain", "classical", "timber", "townhouse"]
const BEVEL := 0.06  ## metres cut off the front edges of every trim block (_box)
const MOULD := 6  ## steps in the curved profile of a band or cornice (_band)
const SURFACES := ["wall", "stone", "wood", "paint", "glass", "iron", "canvas", "stripe", "room"]

var style := "plain"
var bay_w := 2.4
var shutters := true
var quoins := true
var shop := false  ## a shop: display windows and an awning on the ground floor front, a sign by the door
var arcade := false  ## a ground floor front of big arched openings
var rows: Array = []  ## per floor: window kind
var panes: Array = []  ## [position, outward normal, width, height] of every glass (it glows at night)
var _door := Vector2(1.6, 2.4)
var relief := ""  ## "brick", "stone", "boards" or "plaster": build only what stands out of the walls (relief_arrays)
var _ground_y := 0.0  ## the house's height in the world (brick courses line up with the wall photo's)
var _seed := 0
var win_w := 1.0
var win_h := 1.0


## Everything for floor `floor` of house p: {surface name: mesh arrays, ..., "panes": [...]}. From the cache when this
## house was worked out before.
static func arrays(p: Dictionary, wall_t: float, floor_h: float, door: Vector2, floor: int) -> Dictionary:
	var key := "%s|%s|%s|%d|%d" % [p.get("name", ""), str(p.size), p.get("roof_style", ""), int(p.get("floors", 1)), floor]
	if p.has("holes"):  # (shot through: its own walls, kept only while the hole is there)
		key += str(p.holes)
		if _shot_walls.has(key):
			return _shot_walls[key]
	var kept: Variant = Cache.fetch(key)
	if kept is Dictionary:
		return kept
	var f := new()
	f._grammar(p)
	f._door = door
	f._build(p, wall_t, floor_h, floor)
	var out := {"panes": f.panes}
	for s: String in SURFACES:
		out[s] = f._commit(s)
	if p.has("holes"):
		if _shot_walls.size() > 40:
			_shot_walls = {}
		_shot_walls[key] = out
	else:
		Cache.keep(key, out)
	return out


static var _shot_walls := {}  ## (worker threads fill it too: a dictionary is only ever added to, or replaced)


## What a ball tears out of a wall: a few stones' breadth, never a neat circle. holes = [[face, u, v, r]] (breakage.gd).
static func torn(p: Dictionary, face: int, low := -INF, high := INF) -> Array:
	var out: Array = []
	for h: Array in p.get("holes", []):
		if int(h[0]) != face:
			continue
		var r := float(h[3])
		var c := Vector2(h[1], h[2])
		var k := float(posmod(hash([h[1], h[2]]), 100)) / 100.0
		for b: Rect2 in [Rect2(c.x - r * 0.8, c.y - r * 0.62, r * 1.6, r * 1.24), Rect2(c.x - r * (0.6 - 0.3 * k), c.y + r * 0.5, r * 0.9, r * 0.45),
				Rect2(c.x - r * 1.1, c.y - r * (0.1 + 0.3 * k), r * 0.5, r * 0.6), Rect2(c.x - r * 0.3 * k, c.y - r * 0.95, r * 0.8, r * 0.5), Rect2(c.x + r * 0.6, c.y - r * 0.4 * k, r * 0.45, r * 0.55)]:
			var low_ := maxf(b.position.y, low)
			var high_ := minf(b.end.y, high)
			if high_ - low_ > 0.03:
				out.append(Rect2(b.position.x, low_, b.size.x, high_ - low_))
	return out


## Real masonry for floor `floor` (2026-12-17, developer: "do the walls too, real bricks and stone"): every stone a
## block standing out of the wall with chamfered edges, or brick courses lined up with the wall photo's own joints.
## Not cached on disk: masonry_view.gd builds it on a worker thread, only for the houses near you.
static func relief_arrays(p: Dictionary, wall_t: float, floor_h: float, door: Vector2, floor: int, kind: String, ground_y: float) -> Dictionary:
	var f := new()
	f._grammar(p)
	f._door = door
	f.relief = kind
	f._ground_y = ground_y
	f._seed = hash(String(p.get("name", "")))
	f._build(p, wall_t, floor_h, floor)
	return {"relief": f._commit("relief"), "stone": f._commit("stone")}


## The style the grammar picks for this house (house_style.gd asks, to fit its own pieces).
static func style_of(p: Dictionary) -> String:
	var f := new()
	f._grammar(p)
	return f.style


## Does the ground floor sell something (its front is taken)?
static func is_shop(p: Dictionary) -> bool:
	var f := new()
	f._grammar(p)
	return f.shop or f.arcade


## The house's own choices, from its name (the same name always builds the same house).
func _grammar(p: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([String(p.get("of", p.get("name", ""))), "facade"])  # (a wing is dressed like the house it belongs to)
	style = "arid" if p.get("roof_style", "pitched") == "flat" else STYLES[rng.randi() % STYLES.size()]
	bay_w = rng.randf_range(1.9, 3.6)
	win_w = rng.randf_range(0.75, 1.3)  # this house's own windows
	win_h = rng.randf_range(0.8, 1.25)
	shutters = style in ["plain", "timber"] and rng.randf() < 0.8
	quoins = style in ["plain", "classical", "townhouse"] and rng.randf() < 0.75
	var kind_of: String = String(p.get("kind", "house"))
	shop = rng.randf() < {"townhouse": 0.5, "hall": 0.5, "house": 0.2}.get(kind_of, 0.0) and not p.get("nodoor", false)
	arcade = not shop and style in ["classical", "arid"] and rng.randf() < 0.4
	var floors := maxi(int(p.get("floors", 1)), 1)
	var upper: Array = {"plain": ["plain", "plain", "double"], "classical": ["arched", "plain"], "timber": ["small", "plain", "double"],
		"townhouse": ["tall", "tall", "double"], "arid": ["small", "arched"]}[style]
	var ground: Array = {"plain": ["plain", "double"], "classical": ["arched"], "timber": ["plain", "small"], "townhouse": ["arched", "double"], "arid": ["small", "arched"]}[style]
	var top_kind: String = upper[rng.randi() % upper.size()]
	for f in floors:
		var kinds: Array = ground if f == 0 else upper
		var k: String = kinds[rng.randi() % kinds.size()]
		if f == floors - 1 and f > 0 and rng.randf() < 0.35:
			k = "small"  # an attic floor: low windows
		elif f > 0 and rng.randf() < 0.6:
			k = top_kind  # upper floors mostly alike
		rows.append(k)


## Bays across a face `width` wide: their centres (u), symmetric about the middle; an odd count when there is a door.
func _bays(width: float, odd: bool) -> Array:
	var n := maxi(int(round(width / bay_w)), 1)
	if odd and n % 2 == 0:
		n += 1 if width / (n + 1) > 1.9 else -1
	n = maxi(n, 1)
	var w := width / n
	var out := []
	for i in n:
		out.append(-width / 2.0 + w * (i + 0.5))
	return out


# ------------------------------------------------------------------------------------------------- the house


func _build(p: Dictionary, t: float, floor_h: float, only: int) -> void:
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var half := size / 2.0
	var floors := maxi(int(p.get("floors", 1)), 1)
	var f := only
	var base := floor_h * f
	var high := (size.y if floors <= 1 else floor_h) if f == 0 else (floor_h if f < floors - 1 else size.y - base)
	var balcony := floors > 1 and posmod(hash([String(p.get("name", "House")), "balcony"]), 3) == 0  # (house_style's)
	var faces := [  # centre, outward normal, across, width, has the door
		[Vector3(0, 0, half.z), Vector3(0, 0, 1), Vector3(1, 0, 0), size.x, true],
		[Vector3(0, 0, -half.z), Vector3(0, 0, -1), Vector3(-1, 0, 0), size.x, false],
		[Vector3(half.x, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), size.z, false],
		[Vector3(-half.x, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), size.z, false],
	]
	for face: Array in faces:
		var fr := Frame.new(face[0], face[1], face[2], float(face[3]))
		var front: bool = face[4] and not p.get("nodoor", false)  # (a wing has no door: house_style's is on the main house)
		var bays := _bays(fr.width, front)
		var parts: Array = []  # [kind, Rect2 hole]
		for i in bays.size():
			var u: float = bays[i]
			var kind: String = rows[f]
			if front and f == 0 and absf(u) < 0.01:
				parts.append(["door", Rect2(-_door.x / 2.0, base, _door.x, _door.y)])
				continue
			if front and f == 1 and balcony and absf(u) < 0.01:
				kind = "tall"  # the door onto house_style's balcony
			if not front and fr.width < 4.5 and bays.size() == 1 and f == 0 and style != "timber":
				kind = "small"
			var room := fr.width / bays.size()
			if front and f == 0 and shop:
				kind = "shopfront"
			elif front and f == 0 and arcade:
				kind = "arcade"
			var hole := _hole(kind, u, base, high, room)
			if hole.size.x + 0.5 > room or hole.end.y > base + high - 0.25:
				continue  # (no room: a blank bay)
			parts.append([kind, hole])
		var holes: Array = parts.map(func(x: Array) -> Rect2: return x[1])
		var shot := torn(p, faces.find(face), base, base + high) if p.has("holes") else []
		if not shot.is_empty():  # (a window in the way of a ball is gone, its place stays open)
			parts = parts.filter(func(x: Array) -> bool: return x[0] == "door" or not shot.any(func(s: Rect2) -> bool: return s.intersects(x[1])))
			holes = holes + shot
		if relief != "":
			_masonry(fr, base, high, holes, faces.find(face))
			continue
		_panels(fr, base, high, holes, t)
		if not shot.is_empty():
			_torn_edge(fr, shot, holes, t)
		for x: Array in parts:
			_reveal(fr, x[1], t)
			if x[0] != "door":
				_window(fr, String(x[0]), x[1])
		_dress_face(fr, bays, base, high, f, floors, front, parts)
		if front and f == 0 and shop:
			_sign(fr)
	if relief != "":
		return
	if f > 0:
		_band(half, base - 0.1, 0.2, 0.07)  # a stone band at every floor
	if f == floors - 1:
		_cornice(half, size.y)
	if f == 0:
		_band(half, 0.0, 0.5, 0.05, 0.0 if p.get("nodoor", false) else _door.x / 2.0 + 0.02)  # the plinth, open where the door is (it ran across every doorway)


## The hole a window kind needs in a bay at u.
func _hole(kind: String, u: float, base: float, high: float, room := 2.4) -> Rect2:
	var r := _plain_hole(kind, u, base, high, room)
	if kind in ["shopfront", "arcade"]:
		return r
	var w := minf(r.size.x * win_w, maxf(room - 0.4, 0.5))
	var h := minf(r.size.y * win_h, high - (r.position.y - base) - 0.35)
	return Rect2(u - w / 2.0, r.position.y, w, h)


func _plain_hole(kind: String, u: float, base: float, high: float, room: float) -> Rect2:
	match kind:
		"tall":
			return Rect2(u - 0.5, base + 0.3, 1.0, minf(2.2, high - 0.6))
		"double":
			return Rect2(u - 0.65, base + 0.95, 1.3, 1.15)
		"arched":
			return Rect2(u - 0.5, base + 0.85, 1.0, 1.3)
		"small":
			return Rect2(u - 0.35, base + 1.25, 0.7, 0.7)
		"shopfront":  # a wide display window, nearly the whole bay
			return Rect2(u - (room - 0.5) / 2.0, base + 0.55, room - 0.5, minf(1.9, high - 1.2))
		"arcade":  # a big opening, arched over
			return Rect2(u - (room - 0.6) / 2.0, base + 0.3, room - 0.6, minf(2.1, high - 0.6 - (room - 0.6) / 2.0))
	return Rect2(u - 0.46, base + 1.0, 0.92, 1.1)  # plain


## Wall panels round the holes (outside and inside), cut on a grid of the holes' edges.
func _panels(fr: Frame, base: float, high: float, holes: Array, t: float) -> void:
	var w := fr.width / 2.0
	var xs := [-w, w]
	var ys := [base, base + high]
	for r: Rect2 in holes:
		xs.append_array([clampf(r.position.x, -w, w), clampf(r.end.x, -w, w)])
		ys.append_array([clampf(r.position.y, base, base + high), clampf(r.end.y, base, base + high)])
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var y0: float = ys[j]
			var y1: float = ys[j + 1]
			if x1 - x0 < 0.001 or y1 - y0 < 0.001:
				continue
			var mid := Vector2((x0 + x1) / 2.0, (y0 + y1) / 2.0)
			var open := false
			for r: Rect2 in holes:
				if r.has_point(mid):
					open = true
					break
			if open:
				continue
			_quad("wall", fr.p(x0, y0, 0), fr.p(x1, y0, 0), fr.p(x1, y1, 0), fr.p(x0, y1, 0), fr.n)
			_quad("room", fr.p(x1, y0, -t), fr.p(x0, y0, -t), fr.p(x0, y1, -t), fr.p(x1, y1, -t), -fr.n)  # (rooms are plastered, whatever the outside is)


## The broken thickness of the wall round what was shot out of it.
func _torn_edge(fr: Frame, shot: Array, holes: Array, t: float) -> void:
	var w := fr.width / 2.0
	var xs: Array = [-w, w]
	var ys: Array = []
	for r: Rect2 in holes:
		xs.append_array([clampf(r.position.x, -w, w), clampf(r.end.x, -w, w)])
		ys.append_array([r.position.y, r.end.y])
	xs.sort()
	ys.sort()
	var open := func(x: float, y: float) -> bool: return holes.any(func(r: Rect2) -> bool: return r.has_point(Vector2(x, y)))
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var y0: float = ys[j]
			var y1: float = ys[j + 1]
			var mid := Vector2((x0 + x1) / 2.0, (y0 + y1) / 2.0)
			if x1 - x0 < 0.001 or y1 - y0 < 0.001 or not shot.any(func(r: Rect2) -> bool: return r.has_point(mid)):
				continue
			if not open.call(mid.x, y0 - 0.004):
				_quad("stone", fr.p(x0, y0, 0), fr.p(x0, y0, -t), fr.p(x1, y0, -t), fr.p(x1, y0, 0), Vector3.UP)
			if not open.call(mid.x, y1 + 0.004):
				_quad("stone", fr.p(x1, y1, 0), fr.p(x1, y1, -t), fr.p(x0, y1, -t), fr.p(x0, y1, 0), Vector3.DOWN)
			if x0 > -w and not open.call(x0 - 0.004, mid.y):
				_quad("stone", fr.p(x0, y1, 0), fr.p(x0, y1, -t), fr.p(x0, y0, -t), fr.p(x0, y0, 0), fr.a)
			if x1 < w and not open.call(x1 + 0.004, mid.y):
				_quad("stone", fr.p(x1, y0, 0), fr.p(x1, y0, -t), fr.p(x1, y1, -t), fr.p(x1, y1, 0), -fr.a)


const BRICK_COURSE := 2.25 / 30.0  ## island_builder TEX "Brick": span 2.25 m, 30 courses in the photo
const BRICK_PHASE := 0.0  ## where the photo's mortar lines fall (world y; tools/surfaces.py rolls it to the edge)
const BRICK_OUT := 0.016
const STONE_OUT := 0.04
const JOINT := 0.014


## The wall's free stretches of one row (v0..v1) between the holes (a margin round each, for its frame).
func _free(w: float, v0: float, v1: float, holes: Array) -> Array:
	var cuts: Array = []
	for r: Rect2 in holes:
		if r.position.y - 0.03 < v1 and r.end.y + 0.03 > v0:
			cuts.append(Vector2(r.position.x - 0.03, r.end.x + 0.03))
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out: Array = []
	var u := -w
	for c: Vector2 in cuts:
		if c.x > u:
			out.append(Vector2(u, minf(c.x, w)))
		u = maxf(u, c.y)
	if u < w:
		out.append(Vector2(u, w))
	return out


func _masonry(fr: Frame, base: float, high: float, holes: Array, face: int) -> void:
	var lift := 0.5 if base < 0.01 else 0.1  # above the plinth (or the floor band): its moulding swells out from the wall
	base += lift
	high -= lift + 0.1  # and under the next band
	if relief == "boards":
		_boards(fr, base, high, holes)
		return
	if relief == "plaster":
		_plaster(fr, base, high, holes, face)
		return
	var w := fr.width / 2.0
	if relief == "brick":  # courses, their joints where the photo has its mortar lines (the vertical joints: the photo's)
		var k := ceili((_ground_y + base - BRICK_PHASE) / BRICK_COURSE)
		while true:
			var y0 := BRICK_PHASE + k * BRICK_COURSE - _ground_y + JOINT * 0.35
			var y1 := y0 + BRICK_COURSE - JOINT * 0.7
			k += 1
			if y1 > base + high:
				break
			for iv: Vector2 in _free(w, y0, y1, holes):
				if iv.y - iv.x > 0.05:
					_box(fr, "relief", iv.x, iv.y, y0, y1, 0.0, BRICK_OUT)
		return
	# stone: courses 0.26-0.46 m high, stones 0.4-1.0 m long, each its own depth (the house's own dice)
	var v := base
	var row := 0
	while v < base + high - 0.1:
		var v1 := minf(v + 0.26 + 0.2 * _dice(face, row, -1), base + high)
		if base + high - v1 < 0.18:
			v1 = base + high
		for iv: Vector2 in _free(w, v, v1, holes):
			var u := iv.x
			var i := 0
			while u < iv.y - 0.05:
				var u1 := minf(u + 0.4 + 0.6 * _dice(face, row, i), iv.y)
				if iv.y - u1 < 0.22:
					u1 = iv.y
				var out := STONE_OUT * (0.6 + 0.8 * _dice(face, row, i + 500))
				_rock(fr, u + JOINT * 0.5, u1 - JOINT * 0.5, v + JOINT * 0.5, v1 - JOINT * 0.5, out, _dice(face, row, i + 700) * 100.0)
				u = u1
				i += 1
		v = v1
		row += 1


## A rough-hewn stone: its face a grid of points knocked in and out, its edges worn back to the wall.
func _rock(fr: Frame, u0: float, u1: float, v0: float, v1: float, out: float, turn: float) -> void:
	var nx := clampi(ceili((u1 - u0) / 0.11), 3, 9)
	var ny := clampi(ceili((v1 - v0) / 0.11), 3, 5)
	var pts := PackedVector3Array()
	for j in ny + 1:
		for i in nx + 1:
			var edge := i == 0 or i == nx or j == 0 or j == ny
			var knock := sin(turn + i * 12.9898 + j * 78.233) * 0.6 + sin(turn * 1.7 + i * 2.3 + j * 3.7) * 0.4
			var u := lerpf(u0, u1, float(i) / nx)
			var v := lerpf(v0, v1, float(j) / ny)
			pts.append(fr.p(u, v, 0.0 if edge else out * (0.8 + 0.4 * knock)))
	var nor := PackedVector3Array()
	for j in ny + 1:
		for i in nx + 1:
			var du := pts[j * (nx + 1) + mini(i + 1, nx)] - pts[j * (nx + 1) + maxi(i - 1, 0)]
			var dv := pts[mini(j + 1, ny) * (nx + 1) + i] - pts[maxi(j - 1, 0) * (nx + 1) + i]
			var n := du.cross(dv).normalized()
			nor.append(n if n.dot(fr.n) > 0.0 else -n)
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			for t: Array in [[a, a + 1, a + nx + 2], [a, a + nx + 2, a + nx + 1]]:
				var flip := (pts[t[1]] - pts[t[0]]).cross(pts[t[2]] - pts[t[0]]).dot(fr.n) > 0.0
				for k: int in ([t[0], t[2], t[1]] if flip else t):
					_vr.append(pts[k])
					_nr.append(nor[k])


const BOARD := 1.95 / 13.0  ## island_builder TEX "Siding": span 1.95 m, 13 boards in the photo, a joint at its top edge
const BOARD_OUT := 0.024
const SKIN := 0.022  ## plaster thickness


## Weatherboards (2026-12-17, developer: "do the plaster and wood walls too"): each board a plank lapped over the
## one below, thick at its lower edge, where the photo's own boards are.
func _boards(fr: Frame, base: float, high: float, holes: Array) -> void:
	var w := fr.width / 2.0
	var k := ceili((_ground_y + base) / BOARD)
	while true:
		var y0 := k * BOARD - _ground_y + 0.002
		var y1 := y0 + BOARD
		k += 1
		if y1 > base + high:
			break
		for iv: Vector2 in _free(w, y0, y1, holes):
			if iv.y - iv.x < 0.05:
				continue
			var u0 := iv.x
			var u1 := iv.y
			var top := 0.003
			_quad("relief", fr.p(u0, y0, BOARD_OUT), fr.p(u1, y0, BOARD_OUT), fr.p(u1, y1, top), fr.p(u0, y1, top), (fr.n * (y1 - y0) + Vector3.UP * (BOARD_OUT - top)).normalized())
			_quad("relief", fr.p(u0, y0, 0.0), fr.p(u1, y0, 0.0), fr.p(u1, y0, BOARD_OUT), fr.p(u0, y0, BOARD_OUT), Vector3.DOWN)
			_quad("relief", fr.p(u0, y0, 0.0), fr.p(u0, y0, BOARD_OUT), fr.p(u0, y1, top), fr.p(u0, y1, 0.0), -fr.a)
			_quad("relief", fr.p(u1, y0, 0.0), fr.p(u1, y0, BOARD_OUT), fr.p(u1, y1, top), fr.p(u1, y1, 0.0), fr.a)


## Plaster: the wall's skin, 2 cm thick, cut round the windows, with a few places where it has fallen away and the
## rubble stones under it show (each patch two or three overlapping pieces, so its edge is broken, not a rectangle).
func _plaster(fr: Frame, base: float, high: float, holes: Array, face: int) -> void:
	var w := fr.width / 2.0
	var row := int(base * 10.0)
	var patches: Array = []
	for n in int(_dice(face, row, 900) * 3.0):
		var pw := 0.5 + 0.9 * _dice(face, row, 910 + n)
		var ph := 0.35 + 0.6 * _dice(face, row, 920 + n)
		if pw > fr.width - 0.8 or ph > high - 0.6:
			continue
		var r := Rect2(-w + 0.3 + (fr.width - 0.6 - pw) * _dice(face, row, 930 + n), base + 0.15 + (high - 0.55 - ph) * _dice(face, row, 940 + n) * _dice(face, row, 950 + n), pw, ph)
		var bits := [r, Rect2(r.position.x + pw * (0.2 + 0.4 * _dice(face, row, 960 + n)), r.end.y - 0.04, pw * 0.45, ph * 0.4),
			Rect2(r.position.x - 0.12, r.position.y + ph * 0.2, 0.2, ph * 0.5)]
		var ok := true
		for b: Rect2 in bits:
			if b.position.x < -w + 0.05 or b.end.x > w - 0.05 or b.end.y > base + high - 0.1:
				ok = false
			for hole: Rect2 in holes:
				if b.grow(0.15).intersects(hole):
					ok = false
		if ok:
			patches.append_array(bits)
	var xs := [-w, w]
	var ys := [base, base + high]
	for r: Rect2 in holes + patches:
		xs.append_array([clampf(r.position.x, -w, w), clampf(r.end.x, -w, w)])
		ys.append_array([clampf(r.position.y, base, base + high), clampf(r.end.y, base, base + high)])
	xs.sort()
	ys.sort()
	var cells := {}  # [i, j] -> 0 skin, 1 hole, 2 bare
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var mid := Vector2((xs[i] + xs[i + 1]) / 2.0, (ys[j] + ys[j + 1]) / 2.0)
			var s := 0
			for r: Rect2 in holes:
				if r.has_point(mid):
					s = 1
			if s == 0:
				for r: Rect2 in patches:
					if r.has_point(mid):
						s = 2
			cells[Vector2i(i, j)] = s
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var y0: float = ys[j]
			var y1: float = ys[j + 1]
			if x1 - x0 < 0.001 or y1 - y0 < 0.001:
				continue
			var s: int = cells[Vector2i(i, j)]
			if s == 2:  # bare rubble: small stones below the skin's face
				_quad("stone", fr.p(x0, y0, 0.002), fr.p(x1, y0, 0.002), fr.p(x1, y1, 0.002), fr.p(x0, y1, 0.002), fr.n)  # the mortar between them
				var v := y0
				var rr := 0
				while v < y1 - 0.03:
					var v1 := minf(v + 0.12 + 0.08 * _dice(face, i * 37 + rr, j), y1)
					var u := x0
					var ii := 0
					while u < x1 - 0.03:
						var u1 := minf(u + 0.16 + 0.2 * _dice(face, i * 37 + rr, j * 50 + ii), x1)
						_box(fr, "stone", u + 0.006, u1 - 0.006, v + 0.006, v1 - 0.006, 0.0, 0.006 + 0.01 * _dice(face, rr, ii + 7))
						u = u1
						ii += 1
					v = v1
					rr += 1
				continue
			if s == 1:
				continue
			_quad("relief", fr.p(x0, y0, SKIN), fr.p(x1, y0, SKIN), fr.p(x1, y1, SKIN), fr.p(x0, y1, SKIN), fr.n)
			# the skin's broken or cut edge wherever it stops: at a patch, a hole or the end of the wall
			var left: int = cells.get(Vector2i(i - 1, j), 3)
			var right: int = cells.get(Vector2i(i + 1, j), 3)
			var under: int = cells.get(Vector2i(i, j - 1), 3)
			var over: int = cells.get(Vector2i(i, j + 1), 3)
			if left != 0:
				_quad("relief", fr.p(x0, y0, 0.0), fr.p(x0, y0, SKIN), fr.p(x0, y1, SKIN), fr.p(x0, y1, 0.0), -fr.a)
			if right != 0:
				_quad("relief", fr.p(x1, y0, 0.0), fr.p(x1, y0, SKIN), fr.p(x1, y1, SKIN), fr.p(x1, y1, 0.0), fr.a)
			if under != 0:
				_quad("relief", fr.p(x0, y0, 0.0), fr.p(x1, y0, 0.0), fr.p(x1, y0, SKIN), fr.p(x0, y0, SKIN), Vector3.DOWN)
			if over != 0:
				_quad("relief", fr.p(x0, y1, 0.0), fr.p(x1, y1, 0.0), fr.p(x1, y1, SKIN), fr.p(x0, y1, SKIN), Vector3.UP)


func _dice(face: int, row: int, i: int) -> float:
	return float(posmod(hash([_seed, face, row, i]), 10007)) / 10007.0


## A hole's four sides through the wall.
func _reveal(fr: Frame, r: Rect2, t: float) -> void:
	var u0 := r.position.x
	var u1 := r.end.x
	var v0 := r.position.y
	var v1 := r.end.y
	_quad("wall", fr.p(u0, v0, 0), fr.p(u0, v0, -t), fr.p(u1, v0, -t), fr.p(u1, v0, 0), Vector3.UP)
	_quad("wall", fr.p(u1, v1, 0), fr.p(u1, v1, -t), fr.p(u0, v1, -t), fr.p(u0, v1, 0), Vector3.DOWN)
	_quad("wall", fr.p(u0, v1, 0), fr.p(u0, v1, -t), fr.p(u0, v0, -t), fr.p(u0, v0, 0), fr.a)
	_quad("wall", fr.p(u1, v0, 0), fr.p(u1, v0, -t), fr.p(u1, v1, -t), fr.p(u1, v1, 0), -fr.a)


# ------------------------------------------------------------------------------------------------- the parts


## A window in its hole: frame, glass set back, glazing bars, sill, and what its kind and the style add.
func _window(fr: Frame, kind: String, r: Rect2) -> void:
	var u0 := r.position.x
	var u1 := r.end.x
	var v0 := r.position.y
	var v1 := r.end.y
	var mid := (u0 + u1) / 2.0
	var g := -0.17  # the glass, set back in the wall
	_box(fr, "glass", u0, u1, v0, v1, g - 0.02, g)
	panes.append([fr.p(mid, (v0 + v1) / 2.0, g - 0.03), fr.n, r.size.x, r.size.y])
	var fw := 0.06  # the frame inside the hole
	_box(fr, "wood", u0, u1, v0, v0 + fw, g, g + 0.05)
	_box(fr, "wood", u0, u1, v1 - fw, v1, g, g + 0.05)
	_box(fr, "wood", u0, u0 + fw, v0, v1, g, g + 0.05)
	_box(fr, "wood", u1 - fw, u1, v0, v1, g, g + 0.05)
	if kind == "double":  # a stone mullion splits it
		_box(fr, "stone", mid - 0.07, mid + 0.07, v0, v1, -0.3, 0.02)
		_box(fr, "wood", (u0 + mid) / 2.0 - 0.02, (u0 + mid) / 2.0 + 0.02, v0, v1, g, g + 0.04)
		_box(fr, "wood", (u1 + mid) / 2.0 - 0.02, (u1 + mid) / 2.0 + 0.02, v0, v1, g, g + 0.04)
	else:  # glazing bars: a cross (small panes)
		_box(fr, "wood", mid - 0.02, mid + 0.02, v0, v1, g, g + 0.04)
		var rows_n := 2 if r.size.y < 1.5 else 3
		for k in range(1, rows_n):
			var y := lerpf(v0, v1, float(k) / rows_n)
			_box(fr, "wood", u0, u1, y - 0.02, y + 0.02, g, g + 0.04)
	# sill
	if style == "timber":
		_box(fr, "wood", u0 - 0.08, u1 + 0.08, v0 - 0.08, v0, 0.0, 0.12)
	else:
		_box(fr, "stone", u0 - 0.1, u1 + 0.1, v0 - 0.09, v0, 0.0, 0.15)
	# head
	if kind == "arched":
		_arch(fr, mid, v1, r.size.x / 2.0 + 0.04, r.size.x / 2.0 + 0.24, 0.0, 0.07)
		_box(fr, "stone", mid - 0.09, mid + 0.09, v1 + r.size.x / 2.0 + 0.02, v1 + r.size.x / 2.0 + 0.28, 0.0, 0.1)  # keystone
	elif style == "classical" or style == "townhouse":
		_box(fr, "stone", u0 - 0.12, u1 + 0.12, v1, v1 + 0.16, 0.0, 0.07)  # lintel
		if style == "classical":
			_box(fr, "stone", mid - 0.08, mid + 0.08, v1, v1 + 0.24, 0.0, 0.1)
			_box(fr, "stone", u0 - 0.2, u1 + 0.2, v1 + 0.24, v1 + 0.32, 0.0, 0.14)  # a little cornice over it
	elif style == "arid":
		_box(fr, "wood", u0 - 0.15, u1 + 0.15, v1, v1 + 0.12, 0.0, 0.1)  # a wooden lintel
	else:
		_box(fr, "wood", u0 - 0.05, u1 + 0.05, v1, v1 + 0.08, 0.0, 0.05)
	if kind == "shopfront":  # a painted frame, a stall board under the glass, a striped awning over it
		_box(fr, "paint", u0 - 0.12, u0, v0 - 0.4, v1 + 0.15, 0.0, 0.08)
		_box(fr, "paint", u1, u1 + 0.12, v0 - 0.4, v1 + 0.15, 0.0, 0.08)
		_box(fr, "paint", u0 - 0.12, u1 + 0.12, v1, v1 + 0.3, 0.0, 0.08)  # the fascia (where a name is painted)
		_box(fr, "wood", u0 - 0.05, u1 + 0.05, v0 - 0.12, v0 - 0.02, 0.0, 0.45)  # the stall board
		_awning(fr, u0 - 0.2, u1 + 0.2, v1 + 0.45, 1.3)
	if kind == "arcade":
		_arch(fr, mid, v1, r.size.x / 2.0, r.size.x / 2.0 + 0.22, 0.0, 0.06)
		_box(fr, "stone", u0 - 0.18, u0, v0 - 0.3, v1, 0.0, 0.08)  # its piers
		_box(fr, "stone", u1, u1 + 0.18, v0 - 0.3, v1, 0.0, 0.08)
	if kind == "tall":  # a small iron balcony
		_box(fr, "stone", u0 - 0.15, u1 + 0.15, v0 - 0.1, v0, 0.0, 0.4)
		_box(fr, "iron", u0 - 0.12, u1 + 0.12, v0 + 0.85, v0 + 0.9, 0.34, 0.38)
		var bars := int(r.size.x / 0.14)
		for k in bars + 1:
			var x := lerpf(u0 - 0.1, u1 + 0.1, float(k) / bars)
			_box(fr, "iron", x - 0.012, x + 0.012, v0, v0 + 0.88, 0.34, 0.37)
	var last := fr.width / 2.0 - (0.6 if quoins else 0.06)  # (no shutter where the corner stones are, or round the corner)
	if shutters and not kind in ["double", "tall", "shopfront", "arcade"] and u0 - r.size.x / 2.0 - 0.07 > -last and u1 + r.size.x / 2.0 + 0.07 < last:  # shutters thrown back against the wall
		var sw := r.size.x / 2.0 + 0.04
		_box(fr, "paint", u0 - sw - 0.03, u0 - 0.03, v0, v1, 0.0, 0.04)
		_box(fr, "paint", u1 + 0.03, u1 + sw + 0.03, v0, v1, 0.0, 0.04)
		for x: float in [u0 - sw / 2.0 - 0.03, u1 + sw / 2.0 + 0.03]:  # their boards' battens
			_box(fr, "paint", x - sw / 2.0, x + sw / 2.0, v0 + 0.2, v0 + 0.26, 0.04, 0.055)
			_box(fr, "paint", x - sw / 2.0, x + sw / 2.0, v1 - 0.26, v1 - 0.2, 0.04, 0.055)


## The style's dress for one face of one floor: pilasters, timber, quoins, rustication, beam ends.
func _dress_face(fr: Frame, bays: Array, base: float, high: float, f: int, floors: int, front: bool, parts: Array) -> void:
	var w := fr.width / 2.0
	var edges := []  # between the bays
	for i in range(1, bays.size()):
		edges.append((float(bays[i - 1]) + float(bays[i])) / 2.0)
	match style:
		"classical":
			for x: float in edges:  # pilasters between the bays, with a base and a capital
				if f == 0 and front and absf(x) < _door.x / 2.0 + 0.2:
					continue
				_box(fr, "stone", x - 0.16, x + 0.16, base, base + high, 0.0, 0.08)
				_box(fr, "stone", x - 0.22, x + 0.22, base, base + 0.3, 0.0, 0.12)
				_box(fr, "stone", x - 0.22, x + 0.22, base + high - 0.22, base + high, 0.0, 0.12)
			if f == 0:  # a rusticated ground floor: stone courses
				var y := base + 0.5
				while y < base + high - 0.3:
					_strip(fr, "stone", y, y + 0.04, 0.0, 0.03, parts)
					y += 0.42
		"timber":
			if f > 0 or floors == 1:  # timber framing on the upper floors (or the only one)
				var posts := [-w + 0.08, w - 0.08] + edges
				for x: float in posts:
					_box(fr, "wood", x - 0.09, x + 0.09, base, base + high, 0.0, 0.05)
				_box(fr, "wood", -w, w, base + high - 0.18, base + high, 0.0, 0.05)  # the top rail
				_strip(fr, "wood", base + 0.85, base + 0.95, 0.0, 0.05, parts)  # under the windows
				var all := [-w] + edges + [w]
				for i in all.size() - 1:  # a brace in each bay without a window
					var a: float = all[i]
					var b: float = all[i + 1]
					var busy := false
					for x: Array in parts:
						var r: Rect2 = x[1]
						if r.position.x < b and r.end.x > a:
							busy = true
					if not busy:
						_beam(fr, a + 0.15, base + 0.95, b - 0.15, base + high - 0.2, 0.14)
						_beam(fr, a + 0.15, base + high - 0.2, b - 0.15, base + 0.95, 0.14)
		"townhouse":
			if f == 0:
				var ys := [base, base + high]  # a stone ground floor, cut round the door and the windows
				for x: Array in parts:
					ys.append_array([clampf(x[1].position.y, base, base + high), clampf(x[1].end.y, base, base + high)])
				ys.sort()
				for i in ys.size() - 1:
					if ys[i + 1] - ys[i] > 0.005:
						_strip(fr, "stone", ys[i], ys[i + 1], 0.0, 0.025, parts)
		"arid":
			if f == floors - 1:  # beam ends (vigas) poking out under the roof
				var x := -w + 0.5
				while x < w - 0.3:
					_box(fr, "wood", x - 0.09, x + 0.09, base + high - 0.55, base + high - 0.37, 0.0, 0.45)
					x += 0.9
	if quoins:  # corner stones up both edges, long and short
		var y := base
		var k := 0
		while y < base + high - 0.05:
			var len := 0.55 if k % 2 == 0 else 0.32
			var top := minf(y + 0.3, base + high)
			_box(fr, "stone", -w, -w + len, y, top, 0.0, 0.05)
			_box(fr, "stone", w - len, w, y, top, 0.0, 0.05)
			y = top + 0.04
			k += 1


## A strip of dressing right along a face from height v0 to v1, left out where a door or a window is (2026-12-26: stone
## courses, rails and whole stone ground floors ran across the doors of half the houses).
func _strip(fr: Frame, s: String, v0: float, v1: float, w0: float, w1: float, parts: Array) -> void:
	var at := -fr.width / 2.0
	var cuts: Array = []
	for x: Array in parts:
		var r: Rect2 = x[1]
		if r.position.y < v1 - 0.002 and r.end.y > v0 + 0.002:
			var more := 0.17 if x[0] == "door" else 0.0  # (its frame)
			cuts.append([r.position.x - more, r.end.x + more])
	cuts.sort()
	for c: Array in cuts:
		if c[0] - at > 0.02:
			_box(fr, s, at, c[0], v0, v1, w0, w1)
		at = maxf(at, c[1])
	if fr.width / 2.0 - at > 0.02:
		_box(fr, s, at, fr.width / 2.0, v0, v1, w0, w1)


## The cornice under the eaves: steps, and dentils on the grander styles.
func _cornice(half: Vector3, top: float) -> void:
	match style:
		"classical", "townhouse":
			_band(half, top - 0.5, 0.12, 0.08)
			_band(half, top - 0.3, 0.3, 0.22)
			for fr: Frame in _frames(half):  # dentils: a row of small blocks
				var x := -fr.width / 2.0 + 0.15
				while x < fr.width / 2.0 - 0.1:
					_box(fr, "stone", x, x + 0.1, top - 0.38, top - 0.3, 0.0, 0.16)
					x += 0.22
		"timber":
			_band(half, top - 0.2, 0.2, 0.06)
		"arid":
			pass
		_:
			_band(half, top - 0.35, 0.18, 0.1)
			_band(half, top - 0.17, 0.17, 0.2)


func _frames(half: Vector3) -> Array:
	return [Frame.new(Vector3(0, 0, half.z), Vector3(0, 0, 1), Vector3(1, 0, 0), half.x * 2.0),
		Frame.new(Vector3(0, 0, -half.z), Vector3(0, 0, -1), Vector3(-1, 0, 0), half.x * 2.0),
		Frame.new(Vector3(half.x, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), half.z * 2.0),
		Frame.new(Vector3(-half.x, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), half.z * 2.0)]


# ------------------------------------------------------------------------------------------------- geometry


## A face's own frame: p(u, v, w) = centre + across * u + up * v + out * w.
class Frame:
	var c: Vector3
	var n: Vector3
	var a: Vector3
	var width: float

	func _init(centre: Vector3, out: Vector3, across: Vector3, w: float) -> void:
		c = centre
		n = out
		a = across
		width = w

	func p(u: float, v: float, w: float) -> Vector3:
		return c + a * u + Vector3(0, v, 0) + n * w


## A block standing out of the face (its back, in the wall, is not drawn).
func _box(fr: Frame, s: String, u0: float, u1: float, v0: float, v1: float, w0: float, w1: float) -> void:
	# (2026-12-17, developer: "way more realistic, many more triangles, less blocky") the front edges are chamfered:
	# a narrow slanted face catches the light along every sill, lintel, quoin and beam, as cut stone and planed wood do.
	var c: float = minf(minf(BEVEL, (u1 - u0) * 0.25), minf((v1 - v0) * 0.25, (w1 - w0) * 0.5))
	var f := w1 - c
	_quad(s, fr.p(u0 + c, v0 + c, w1), fr.p(u1 - c, v0 + c, w1), fr.p(u1 - c, v1 - c, w1), fr.p(u0 + c, v1 - c, w1), fr.n)
	_quad(s, fr.p(u0, v1, w0), fr.p(u0, v1, f), fr.p(u1, v1, f), fr.p(u1, v1, w0), Vector3.UP)
	_quad(s, fr.p(u1, v0, w0), fr.p(u1, v0, f), fr.p(u0, v0, f), fr.p(u0, v0, w0), Vector3.DOWN)
	_quad(s, fr.p(u0, v0, w0), fr.p(u0, v0, f), fr.p(u0, v1, f), fr.p(u0, v1, w0), -fr.a)
	_quad(s, fr.p(u1, v1, w0), fr.p(u1, v1, f), fr.p(u1, v0, f), fr.p(u1, v0, w0), fr.a)
	if c > 0.002:
		_quad(s, fr.p(u0, v1, f), fr.p(u0 + c, v1 - c, w1), fr.p(u1 - c, v1 - c, w1), fr.p(u1, v1, f), (Vector3.UP + fr.n).normalized())
		_quad(s, fr.p(u1, v0, f), fr.p(u1 - c, v0 + c, w1), fr.p(u0 + c, v0 + c, w1), fr.p(u0, v0, f), (Vector3.DOWN + fr.n).normalized())
		_quad(s, fr.p(u0, v0, f), fr.p(u0 + c, v0 + c, w1), fr.p(u0 + c, v1 - c, w1), fr.p(u0, v1, f), (fr.n - fr.a).normalized())
		_quad(s, fr.p(u1, v1, f), fr.p(u1 - c, v1 - c, w1), fr.p(u1 - c, v0 + c, w1), fr.p(u1, v0, f), (fr.n + fr.a).normalized())


## A half-ring of stone over a window (an arch): centre (u, v), radii r0..r1, standing out w0..w1; the wall fills it.
func _arch(fr: Frame, u: float, v: float, r0: float, r1: float, w0: float, w1: float) -> void:
	const SEG := 18  # (2026-12-17: 12 flat steps; now wedge stones in pairs, every other one standing proud)
	var centre := fr.p(u, v, w1)
	for k in SEG:
		var a0 := PI * float(k) / SEG
		var a1 := PI * float(k + 1) / SEG
		var wk := w1 + (0.025 if (k / 2) % 2 == 0 else 0.0)
		var i0 := fr.p(u + cos(a0) * r0, v + sin(a0) * r0, wk)
		var i1 := fr.p(u + cos(a1) * r0, v + sin(a1) * r0, wk)
		var o0 := fr.p(u + cos(a0) * r1, v + sin(a0) * r1, wk)
		var o1 := fr.p(u + cos(a1) * r1, v + sin(a1) * r1, wk)
		_quad("stone", i0, o0, o1, i1, fr.n)
		if wk > w1:  # the proud stone's two joint faces
			_quad("stone", fr.p(u + cos(a0) * r0, v + sin(a0) * r0, w1), fr.p(u + cos(a0) * r1, v + sin(a0) * r1, w1), o0, i0, -fr.a * sin(a0) + Vector3.UP * cos(a0))
			_quad("stone", i1, o1, fr.p(u + cos(a1) * r1, v + sin(a1) * r1, w1), fr.p(u + cos(a1) * r0, v + sin(a1) * r0, w1), fr.a * sin(a1) - Vector3.UP * cos(a1))
		var b0 := fr.p(u + cos(a0) * r1, v + sin(a0) * r1, w0)
		var b1 := fr.p(u + cos(a1) * r1, v + sin(a1) * r1, w0)
		_quad("stone", o0, b0, b1, o1, ((o0 + o1) * 0.5 - centre).normalized())  # its outer edge
		_tri("wall", fr.p(u, v, 0.005), fr.p(u + cos(a0) * r0, v + sin(a0) * r0, 0.005), fr.p(u + cos(a1) * r0, v + sin(a1) * r0, 0.005), fr.n)


## A timber beam lying in the face from (u0, v0) to (u1, v1), `width` across.
func _beam(fr: Frame, u0: float, v0: float, u1: float, v1: float, width: float) -> void:
	var d := Vector2(u1 - u0, v1 - v0).normalized()
	var s := Vector2(-d.y, d.x) * width / 2.0
	_quad("wood", fr.p(u0 - s.x, v0 - s.y, 0.05), fr.p(u1 - s.x, v1 - s.y, 0.05), fr.p(u1 + s.x, v1 + s.y, 0.05), fr.p(u0 + s.x, v0 + s.y, 0.05), fr.n)


## A band right round the house at height y: `tall`, sticking out `out`.
func _band(half: Vector3, y: float, tall: float, out: float, gap := 0.0) -> void:
	# (2026-12-17) a moulded profile, not a slab: it swells out in a curve (an ogee) from the wall to its full depth,
	# then a flat top drips off. MOULD steps round all four sides.
	var prev := Vector2(0.0, 0.0)  # (height above y, out from the wall)
	for k in MOULD + 1:
		var t := float(k) / float(MOULD)
		var cur := Vector2(t * tall, out * (0.5 - 0.5 * cos(t * PI)) * (0.85 + 0.15 * t))
		if k > 0:
			_ring(half, y + prev.x, prev.y, y + cur.x, cur.y, gap)
		prev = cur
	_ring(half, y + tall, out, y + tall, 0.0, gap)  # the top, back to the wall


## One step of a band: a loop round the house from height y0 standing out o0 to y1 standing out o1.
func _ring(half: Vector3, y0: float, o0: float, y1: float, o1: float, gap := 0.0) -> void:
	var a := [Vector3(-half.x - o0, y0, -half.z - o0), Vector3(half.x + o0, y0, -half.z - o0), Vector3(half.x + o0, y0, half.z + o0), Vector3(-half.x - o0, y0, half.z + o0)]
	var b := [Vector3(-half.x - o1, y1, -half.z - o1), Vector3(half.x + o1, y1, -half.z - o1), Vector3(half.x + o1, y1, half.z + o1), Vector3(-half.x - o1, y1, half.z + o1)]
	for k in 4:
		var side: Vector3 = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][k]  # (this edge's outward side)
		var nrm := (side * maxf(y1 - y0, 0.001) - Vector3.UP * (o1 - o0)).normalized() if y1 > y0 else Vector3.UP  # (swelling out as it rises: its face looks down and out)
		if k == 2 and gap > 0.0:  # (the front, on either side of the door)
			for s: float in [1.0, -1.0]:
				var g0 := Vector3(s * gap, y0, half.z + o0)
				var g1 := Vector3(s * gap, y1, half.z + o1)
				var c0 := Vector3(s * (half.x + o0), y0, half.z + o0)
				var c1 := Vector3(s * (half.x + o1), y1, half.z + o1)
				if s > 0.0:
					_quad("stone", c0, g0, g1, c1, nrm)
				else:
					_quad("stone", g0, c0, c1, g1, nrm)
				_quad("stone", g0, g0 - Vector3(0, 0, o0), g1 - Vector3(0, 0, o1), g1, Vector3(-s, 0, 0))  # its end, beside the door
			continue
		_quad("stone", a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k], nrm)


func _quad(s: String, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, facing: Vector3) -> void:
	_tri(s, p0, p1, p2, facing)
	_tri(s, p0, p2, p3, facing)


## Triangles go straight into packed arrays per surface, each corner with its face's normal (2026-12-14: through
## SurfaceTool + generate_normals a house took 11 ms; the world builds thousands at load).
var _vw := PackedVector3Array()
var _nw := PackedVector3Array()
var _vs := PackedVector3Array()
var _ns := PackedVector3Array()
var _vd := PackedVector3Array()
var _nd := PackedVector3Array()
var _vp := PackedVector3Array()
var _np := PackedVector3Array()
var _vg := PackedVector3Array()
var _ng := PackedVector3Array()
var _vi := PackedVector3Array()
var _vc := PackedVector3Array()
var _nc := PackedVector3Array()
var _vt := PackedVector3Array()
var _nt := PackedVector3Array()
var _ni := PackedVector3Array()
var _vr := PackedVector3Array()
var _nr := PackedVector3Array()
var _vm := PackedVector3Array()  ## the rooms' own side of the walls
var _nm := PackedVector3Array()


func _init() -> void:
	pass


func _commit(s: String) -> Array:
	var v: PackedVector3Array
	var n: PackedVector3Array
	match s:
		"wall": v = _vw; n = _nw
		"stone": v = _vs; n = _ns
		"wood": v = _vd; n = _nd
		"paint": v = _vp; n = _np
		"glass": v = _vg; n = _ng
		"canvas": v = _vc; n = _nc
		"stripe": v = _vt; n = _nt
		"relief": v = _vr; n = _nr
		"room": v = _vm; n = _nm
		_: v = _vi; n = _ni
	if v.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	return out


func _tri(s: String, a: Vector3, b: Vector3, c: Vector3, facing: Vector3) -> void:
	var nrm := facing.normalized()
	var flip := (b - a).cross(c - a).dot(facing) > 0.0  # (Godot: clockwise from the front)
	var p1 := c if flip else b
	var p2 := b if flip else c
	match s:
		"wall":
			_vw.append(a); _vw.append(p1); _vw.append(p2); _nw.append(nrm); _nw.append(nrm); _nw.append(nrm)
		"stone":
			_vs.append(a); _vs.append(p1); _vs.append(p2); _ns.append(nrm); _ns.append(nrm); _ns.append(nrm)
		"wood":
			_vd.append(a); _vd.append(p1); _vd.append(p2); _nd.append(nrm); _nd.append(nrm); _nd.append(nrm)
		"paint":
			_vp.append(a); _vp.append(p1); _vp.append(p2); _np.append(nrm); _np.append(nrm); _np.append(nrm)
		"canvas":
			_vc.append(a); _vc.append(p1); _vc.append(p2); _nc.append(nrm); _nc.append(nrm); _nc.append(nrm)
		"stripe":
			_vt.append(a); _vt.append(p1); _vt.append(p2); _nt.append(nrm); _nt.append(nrm); _nt.append(nrm)
		"relief":
			_vr.append(a); _vr.append(p1); _vr.append(p2); _nr.append(nrm); _nr.append(nrm); _nr.append(nrm)
		"room":
			_vm.append(a); _vm.append(p1); _vm.append(p2); _nm.append(nrm); _nm.append(nrm); _nm.append(nrm)
		"glass":
			_vg.append(a); _vg.append(p1); _vg.append(p2); _ng.append(nrm); _ng.append(nrm); _ng.append(nrm)
		_:
			_vi.append(a); _vi.append(p1); _vi.append(p2); _ni.append(nrm); _ni.append(nrm); _ni.append(nrm)


## A striped canvas awning from the wall at height `v` sloping out `out` metres, over u0..u1, with a valance.
func _awning(fr: Frame, u0: float, u1: float, v: float, out: float) -> void:
	var drop := out * 0.45
	var n := maxi(int((u1 - u0) / 0.35), 2)
	for k in n:
		var a := lerpf(u0, u1, float(k) / n)
		var b := lerpf(u0, u1, float(k + 1) / n)
		var s := "canvas" if k % 2 == 0 else "stripe"
		var up := (Vector3(0, out, 0) + fr.n * drop).normalized()  # (its top faces up and out)
		_quad(s, fr.p(a, v, 0.02), fr.p(b, v, 0.02), fr.p(b, v - drop, out), fr.p(a, v - drop, out), up)
		_quad(s, fr.p(a, v - drop, out), fr.p(b, v - drop, out), fr.p(b, v - drop - 0.25, out), fr.p(a, v - drop - 0.25, out), fr.n)  # valance
	for u: float in [u0 + 0.05, u1 - 0.05]:  # iron arms holding it out
		_box(fr, "iron", u - 0.015, u + 0.015, v - drop - 0.05, v - drop, 0.0, out)


## A shop's sign hanging from an iron bracket beside the door.
func _sign(fr: Frame) -> void:
	var u := _door.x / 2.0 + 0.55
	var v := _door.y + 0.55
	_box(fr, "iron", u - 0.02, u + 0.02, v, v + 0.05, 0.0, 1.0)  # the bracket arm
	_box(fr, "iron", u - 0.02, u + 0.02, v - 0.5, v + 0.05, 0.0, 0.04)  # its stay against the wall
	_box(fr, "iron", u - 0.01, u + 0.01, v - 0.12, v, 0.38, 0.4)  # chains
	_box(fr, "iron", u - 0.01, u + 0.01, v - 0.12, v, 0.88, 0.9)
	_box(fr, "paint", u - 0.03, u + 0.03, v - 0.72, v - 0.12, 0.3, 0.98)  # the board
	_box(fr, "wood", u - 0.04, u + 0.04, v - 0.75, v - 0.68, 0.28, 1.0)
