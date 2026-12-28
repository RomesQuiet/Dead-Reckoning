extends StyleBox
## A gilded baroque frame of any size (2026-12-26): the carved ornaments of assets/ui/baroque (made by tools/ui/baroque.py)
## round a field of silk damask or ebony. A theme style like any other: corners keep their size, the mouldings between them
## repeat a whole number of times, so nothing is ever stretched or cut.

const DIR := "res://assets/ui/baroque/"
const RES := 2.0  ## picture pixels per design pixel (tools/ui/baroque.py K): sharp on a 4K screen
## frame -> [corner px, repeat px] in the picture; "row" = only a left and a right end (plate, bar)
const CUTS := {"page": [352, 320], "slim": [120, 144], "plate": [150, 84, "row"], "bar": [150, 100, "row"]}

var frame := "page"  ## "" = no frame
var scale := 0.5  ## screen units per picture pixel (row frames fit their height by themselves)
var fill := Color("#3b1216")
var silk := 0.0  ## how much damask shows in the field, 0..1
var shade := 0.5  ## how dark the field goes toward its edges
var inset := 10.0  ## how far in from the edge the field starts (under the moulding)
var light := Color.WHITE  ## tints the gold (hover, pressed, disabled)
var crest := 0.0  ## height of the cartouche standing on the top edge (0 = none)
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


func with(what: Dictionary) -> StyleBox:
	var s: StyleBox = duplicate()
	for k: String in ["frame", "scale", "fill", "silk", "shade", "inset", "light", "crest"]:
		s.set(k, what.get(k, get(k)))
	return s


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(4.0).expand(rect.position - Vector2(0, crest))


func _draw(ci: RID, rect: Rect2) -> void:
	paint(ci, rect)


func paint(ci: RID, rect: Rect2) -> void:
	var k := scale
	var cut: Array = CUTS.get(frame, [0, 1])
	var row: bool = cut.size() > 2
	if row:
		k = rect.size.y / (tex(frame).get_height() / RES)
	else:
		k = minf(k, minf(rect.size.x, rect.size.y) / (2.0 * maxf(cut[0], 1.0)))
	var field := rect.grow(-minf(inset, minf(rect.size.x, rect.size.y) * 0.2)) if frame != "" else rect
	if frame == "bar":
		field = Rect2(rect.position.x + 74.0 * k, rect.position.y + 28.0 * k, rect.size.x - 148.0 * k, 56.0 * k)
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_rect(ci, field, fill)
		if silk > 0.0:
			var t := tex("damask")
			RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY.scaled(Vector2.ONE / RES))  # (tiles at its design size)
			RenderingServer.canvas_item_add_texture_rect(ci, Rect2(field.position * RES, field.size * RES), t.get_rid(), true, Color(fill.lightened(0.35), silk * fill.a))
			RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)
		if shade > 0.0:
			_edges(ci, field, minf(minf(field.size.x, field.size.y) * 0.5, 130.0))
	if frame == "":
		return
	var t := tex(frame)
	var c: float = cut[0]
	var size := t.get_size() / RES
	var d := c * k
	if row:
		_put(ci, t, Rect2(rect.position, Vector2(d, rect.size.y)), Rect2(0, 0, c, size.y))
		_put(ci, t, Rect2(rect.end.x - d, rect.position.y, d, rect.size.y), Rect2(size.x - c, 0, c, size.y))
		_run(ci, t, Rect2(rect.position.x + d, rect.position.y, rect.size.x - 2.0 * d, rect.size.y), Rect2(c, 0, cut[1], size.y), float(cut[1]) * k, false)
	else:
		var far := size - Vector2(c, c)
		for q: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
			_put(ci, t, Rect2(rect.position + (rect.size - Vector2(d, d)) * q, Vector2(d, d)), Rect2(far * q, Vector2(c, c)))
		var step: float = cut[1]
		_run(ci, t, Rect2(rect.position.x + d, rect.position.y, rect.size.x - 2.0 * d, d), Rect2(c, 0, step, c), step * k, false)
		_run(ci, t, Rect2(rect.position.x + d, rect.end.y - d, rect.size.x - 2.0 * d, d), Rect2(c, far.y, step, c), step * k, false)
		_run(ci, t, Rect2(rect.position.x, rect.position.y + d, d, rect.size.y - 2.0 * d), Rect2(0, c, c, step), step * k, true)
		_run(ci, t, Rect2(rect.end.x - d, rect.position.y + d, d, rect.size.y - 2.0 * d), Rect2(far.x, c, c, step), step * k, true)
	if crest > 0.0:
		var ct := tex("crest")
		var w := crest * ct.get_width() / ct.get_height()
		_put(ci, ct, Rect2(rect.get_center().x - w / 2.0, rect.position.y - crest * 0.72, w, crest), Rect2(Vector2.ZERO, ct.get_size() / RES))


func _put(ci: RID, t: Texture2D, to: Rect2, from: Rect2) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(ci, to, t.get_rid(), Rect2(from.position * RES, from.size * RES), light)


func _run(ci: RID, t: Texture2D, to: Rect2, from: Rect2, step: float, down: bool) -> void:
	var length := to.size.y if down else to.size.x
	if length <= 0.0:
		return
	var n := maxi(roundi(length / step), 1)
	var one := Vector2(0, length / n) if down else Vector2(length / n, 0)
	for i in n:
		_put(ci, t, Rect2(to.position + one * i, Vector2(to.size.x, one.y) if down else Vector2(one.x, to.size.y)), from)


## The field darkens toward its edges, as if lit by a candle before it.
func _edges(ci: RID, r: Rect2, w: float) -> void:
	var o := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var i := r.grow(-w)
	var n := [i.position, Vector2(i.end.x, i.position.y), i.end, Vector2(i.position.x, i.end.y)]
	var dark := Color(0.02, 0.005, 0.0, shade * fill.a)
	var none := Color(dark, 0.0)
	for a in 4:
		var b := (a + 1) % 4
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([o[a], o[b], n[b], n[a]]), PackedColorArray([dark, dark, none, none]))
