extends Node2D
## One island on the chart, drawn in metres from its middle (chart_world.gd moves and scales it): the ground tiles,
## then rivers and lakes, then (close enough) streets, walls, docks and houses with their roofs.

const Shade := preload("res://src/view/map/chart_land.gdshader")
const TownPlan := preload("res://src/sim/town_plan.gd")
const WATER := Color("#4f8c96")
const BANK := Color("#22160c")
const STREET := Color("#e3d2a8")
const STREET_EDGE := Color("#6a5330")
const WALL := Color("#4b443b")
const STONE := Color("#a89d8c")
const WOOD := Color("#8a6a45")

var _island: Dictionary
var _props: Array = []  ## this island's built things
var _tiles: Array = []  ## [texture, rect, region]
var _signature := 0
var _mat := ShaderMaterial.new()
var _water := Node2D.new()
var _town := Node2D.new()
var _water_mpp := -1.0


func setup(gen: Node, i: int) -> void:
	_island = gen.world.islands[i]
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_mat.shader = Shade
	material = _mat
	var biome: Dictionary = gen.terrain._biomes[i] if i < gen.terrain._biomes.size() else {}
	if not biome.is_empty():
		for k: String in ["sand", "low", "high", "rock", "top"]:
			_mat.set_shader_parameter(k, biome.colors[k])
		_mat.set_shader_parameter("woods", (biome.colors.high as Color).darkened(0.38))
		_mat.set_shader_parameter("rock_above", float(biome.rock_above))
		_mat.set_shader_parameter("top_above", float(biome.top_above))
	_mat.set_shader_parameter("peak", 1.5 + float(_island.get("peak", 100.0)))
	var c := Vector2(_island.pos[0], _island.pos[1])
	var reach := float(_island.radius) * 1.3
	for p: Dictionary in gen.world.props:
		if not p.type in ["house", "path", "wall", "tower", "landmark", "dock", "bridge", "stall", "shipyard"]:
			continue
		var at: Array = p.get("pos", p.get("from", []))
		if at.size() == 2 and Vector2(at[0], at[1]).distance_squared_to(c) < reach * reach:
			_props.append(p)
	for town: Dictionary in _island.get("towns", []):
		if float(town.get("square_r", 0.0)) > 0.0:
			_props.append({"type": "square", "pos": town.pos, "radius": town.square_r})
	_water.draw.connect(_draw_water)
	add_child(_water)
	_town.visible = false
	_town.draw.connect(_draw_town)
	add_child(_town)


func show_tiles(tiles: Array) -> void:
	var sig := 0
	for t: Array in tiles:
		sig = hash([sig, t[0].get_instance_id(), t[1], t[2]])
	if sig == _signature:
		return
	_signature = sig
	_tiles = tiles
	queue_redraw()


## The zoom (metres a pixel) and the layers switched on.
func look(mpp: float, options: Dictionary) -> void:
	_mat.set_shader_parameter("shade_on", 1.0 if options.relief else 0.0)
	_mat.set_shader_parameter("contour_on", 1.0 if options.contours else 0.0)
	var on: bool = options.towns and mpp < 16.0
	if _town.visible != on:
		_town.visible = on
	if on:
		_town.modulate.a = clampf(inverse_lerp(16.0, 10.0, mpp), 0.0, 1.0)
	if _water_mpp < 0.0 or mpp < _water_mpp * 0.7 or mpp > _water_mpp * 1.4:  # (thin rivers are widened to stay visible)
		_water_mpp = mpp
		_water.queue_redraw()


func _draw() -> void:
	for t: Array in _tiles:
		draw_texture_rect_region(t[0], t[1], t[2])


func _local(a: Array) -> Vector2:
	return Vector2(float(a[0]) - float(_island.pos[0]), float(a[1]) - float(_island.pos[1]))


func _draw_water() -> void:
	var thin := _water_mpp * 1.3  # never narrower than this many metres (1.3 px)
	for pass_: int in 2:  # first every bank, then every water, so joins run together
		var col := BANK if pass_ == 0 else WATER
		var more := _water_mpp * 2.0 if pass_ == 0 else 0.0
		for river: Dictionary in _island.get("rivers", []):
			var pts: Array = river.pts
			for k in pts.size() - 1:
				var a := _local(pts[k])
				var b := _local(pts[k + 1])
				var w := maxf((float(pts[k][3]) + float(pts[k + 1][3])) * 0.5, thin) + more
				_water.draw_line(a, b, col, w, true)
				_water.draw_circle(b, w * 0.5, col)
		for lake: Dictionary in _island.get("lakes", []):
			_water.draw_circle(_local(lake.pos), float(lake.r) + more * 0.5, col, true, -1.0, true)


func _draw_town() -> void:
	for edge: int in 2:  # streets: every edge first, then every surface
		for p: Dictionary in _props:
			if p.type == "path":
				var a := _local(p.from)
				var b := _local(p.to)
				var w := float(p.width) + (1.4 if edge == 0 else 0.0)
				var col := STREET_EDGE if edge == 0 else STREET
				_town.draw_line(a, b, col, w)
				_town.draw_circle(b, w * 0.5, col)
				_town.draw_circle(a, w * 0.5, col)
			elif p.type == "square":
				_town.draw_circle(_local(p.pos), float(p.radius) + (0.9 if edge == 0 else 0.0), STREET_EDGE if edge == 0 else STREET, true, -1.0, true)
	for p: Dictionary in _props:
		match str(p.type):
			"dock", "bridge":
				var a := _local(p.from)
				var b := _local(p.to)
				var w := float(p.get("width", 3.0))
				_town.draw_line(a, b, BANK, w + 1.0)
				_town.draw_line(a, b, WOOD if p.type == "dock" else STONE, w)
				var n := int(a.distance_to(b) / 2.5)
				var side := (b - a).normalized().orthogonal() * w * 0.5
				for k in range(1, n):
					var at := a.lerp(b, float(k) / n)
					_town.draw_line(at - side, at + side, Color(BANK, 0.45), 0.35)
			"stall":
				var box := TownPlan._corners(_local(p.pos), float(p.size[0]), float(p.size[2]), float(p.get("rot", 0.0)))
				_town.draw_colored_polygon(box, Color("#b8563a"))
			"wall":
				var w := maxf(float(p.get("thick", 1.2)), 1.2)
				_town.draw_line(_local(p.from), _local(p.to), WALL, w + 0.8)
				_town.draw_line(_local(p.from), _local(p.to), STONE, w * 0.55)
	for shadow: bool in [true, false]:  # all the shadows first: none lies on a neighbour's roof
		for p: Dictionary in _props:
			if p.type != "house":
				continue
			var at := _local(p.pos)
			var rot := float(p.get("rot", 0.0))
			var drop := Vector2(1.0, 1.0) * float(p.size[1]) * 0.45 if shadow else Vector2.ZERO
			var roof := Color(String(p.get("roof", "#8a5a3a")))
			_roof(at + drop, float(p.size[0]), float(p.size[2]), rot, roof, shadow)
			if p.has("wing"):
				var fwd := Vector2(sin(deg_to_rad(rot)), cos(deg_to_rad(rot)))
				var off: Array = p.wing.off
				_roof(at + Vector2(fwd.y, -fwd.x) * float(off[0]) + fwd * float(off[1]) + drop, float(p.wing.size[0]), float(p.wing.size[2]), rot, roof, shadow)
	for p: Dictionary in _props:
		if p.type in ["tower", "landmark"]:
			var at := _local(p.pos)
			var r := float(p.get("radius", 2.0))
			_town.draw_circle(at + Vector2(2, 2), r, Color(0.05, 0.03, 0.0, 0.3))
			_town.draw_circle(at, r, BANK, true, -1.0, true)
			_town.draw_circle(at, r * 0.82, STONE, true, -1.0, true)
			_town.draw_circle(at, r * 0.45, Color(String(p.get("roof", "#6b4423"))), true, -1.0, true)
		elif p.type == "shipyard":
			var at := _local(p.pos)
			_town.draw_rect(Rect2(at - Vector2(14, 7), Vector2(28, 14)), WOOD)
			for k in 7:
				_town.draw_line(at + Vector2(-12 + k * 4, -9), at + Vector2(-12 + k * 4, 9), BANK, 0.6)


## A pitched roof from above: two slopes, one lit and one in shade, with its ridge along the longer side.
func _roof(at: Vector2, w: float, d: float, rot: float, colour: Color, shadow: bool) -> void:
	var box := TownPlan._corners(at, w, d, rot)
	if shadow:
		_town.draw_colored_polygon(box, Color(0.05, 0.03, 0.0, 0.3))
		return
	var along_x := w >= d  # corners run: +x+z, -x+z, -x-z, +x-z
	var m0 := (box[1] + box[2]) * 0.5 if along_x else (box[0] + box[1]) * 0.5
	var m1 := (box[0] + box[3]) * 0.5 if along_x else (box[2] + box[3]) * 0.5
	var one := PackedVector2Array([box[0], box[1], m0, m1]) if along_x else PackedVector2Array([box[0], m0, m1, box[3]])
	var two := PackedVector2Array([m1, m0, box[2], box[3]]) if along_x else PackedVector2Array([m0, box[1], box[2], m1])
	var first_side := ((one[0] + one[1] + one[2] + one[3]) * 0.25 - at).dot(Vector2(-1, -1))
	_town.draw_colored_polygon(one, colour.lightened(0.16) if first_side > 0.0 else colour.darkened(0.18))
	_town.draw_colored_polygon(two, colour.darkened(0.18) if first_side > 0.0 else colour.lightened(0.16))
	_town.draw_line(m0, m1, colour.darkened(0.4), 0.45)
	box.append(box[0])
	_town.draw_polyline(box, BANK, 0.45)
