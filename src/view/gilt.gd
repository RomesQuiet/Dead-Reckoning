extends StyleBox
## The quiet frame (2026-12-31, developer: "way too baroque, everything is too full: same style, but transparency,
## gradients, almost everything the same colour, a few decorations"): one dark colour that thins out across the field,
## a hairline of gold that fades toward its ends, and a small sign at the corners or in the middle of the top edge.
## A theme style like any other. The few carved ornaments left (divider, pointer, rose) are pictures: tex().

const DIR := "res://assets/ui/baroque/"

var fill := Color("#120e0b")
var fade := 0.55  ## how much of the fill is left at the far end (1 = even)
var across := false  ## the gradient runs left to right (else top to bottom)
var line := Color("#d9b878", 0.5)  ## the hairline
var corners := 0.0  ## length of the brighter corner strokes (0 = none)
var stud := false  ## a small diamond in the middle of the top line
var bar := 0.0  ## a gold bar down the left edge, this wide (a chosen row)
var frame := true  ## the hairline goes all round (else only top and bottom)
static var _tex := {}


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".png")
	return _tex[name]


static func make(what: Dictionary, pad: Variant = 16.0) -> StyleBox:
	var s: StyleBox = (load("res://src/view/gilt.gd") as GDScript).new()
	for k: String in what:
		s.set(k, what[k])
	var p: Vector2 = pad if pad is Vector2 else Vector2(pad, pad)
	s.content_margin_left = p.x
	s.content_margin_right = p.x
	s.content_margin_top = p.y
	s.content_margin_bottom = p.y
	return s


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(6.0)


func _draw(ci: RID, rect: Rect2) -> void:
	paint(ci, rect)


func paint(ci: RID, r: Rect2) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var a := r.position
	var b := Vector2(r.end.x, a.y)
	var c := r.end
	var d := Vector2(a.x, c.y)
	if fill.a > 0.0:
		var far := Color(fill, fill.a * fade)
		_quad(ci, [a, b, c, d], [fill, far, far, fill] if across else [fill, fill, far, far])
	if line.a > 0.0:
		_fading(ci, a, b)
		_fading(ci, d, c)
		if frame:
			var dim := Color(line, line.a * 0.35)
			RenderingServer.canvas_item_add_rect(ci, Rect2(a, Vector2(1, r.size.y)), dim)
			RenderingServer.canvas_item_add_rect(ci, Rect2(b - Vector2(1, 0), Vector2(1, r.size.y)), dim)
	if corners > 0.0:
		var bright := Color(line, minf(line.a * 1.9, 1.0))
		for k: Array in [[a, 1, 1], [b, -1, 1], [c, -1, -1], [d, 1, -1]]:
			var x: float = k[1]
			var y: float = k[2]
			RenderingServer.canvas_item_add_rect(ci, Rect2(k[0], Vector2(corners * x, 2.0 * y)).abs(), bright)
			RenderingServer.canvas_item_add_rect(ci, Rect2(k[0], Vector2(2.0 * x, corners * y)).abs(), bright)
	if stud:
		var m := Vector2(r.get_center().x, a.y)
		_quad(ci, [m + Vector2(0, -5), m + Vector2(5, 0), m + Vector2(0, 5), m + Vector2(-5, 0)], [Color(line, 1.0), Color(line, 1.0), Color(line, 1.0), Color(line, 1.0)])
	if bar > 0.0:
		RenderingServer.canvas_item_add_rect(ci, Rect2(a, Vector2(bar, r.size.y)), Color(line, 1.0))


## A hairline, full in the middle and thin toward both ends.
func _fading(ci: RID, from: Vector2, to: Vector2) -> void:
	var mid := (from + to) / 2.0
	var down := Vector2(0, 1)
	var thin := Color(line, line.a * 0.2)
	_quad(ci, [from, mid, mid + down, from + down], [thin, line, line, thin])
	_quad(ci, [mid, to, to + down, mid + down], [line, thin, thin, line])


static func _quad(ci: RID, pts: Array, cols: Array) -> void:
	RenderingServer.canvas_item_add_primitive(ci, PackedVector2Array(pts), PackedColorArray(cols), PackedVector2Array(), RID())
