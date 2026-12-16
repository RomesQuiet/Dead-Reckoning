extends RefCounted
## The game's one look for every menu, panel and HUD (set on the root window in settings.gd, so all UI gets it).
## Readable text, clear focus for keyboard/controller. Tune colours here.

## Design (developer: "not that old dark-blue look", 2026-12-04): a ship's log. Parchment pages with ink text and brass
## edges for everything you read (menus, dialogue, bag, quests); dark leather strips for what sits on the 3D world (HUD text,
## bars, corner tag). Pirata One (titles, buttons) + Crimson Pro (text), both SIL OFL, in assets/fonts.
const PARCH := Color("#e8dbbb")
const PARCH_DARK := Color("#d6c59a")
const INK := Color("#2b1d12")
const LEATHER := Color("#2a1c12")
const BRASS := Color("#b8893b")
const BRASS_LIGHT := Color("#f0d68a")
const RUST := Color("#8a3b1e")
const TEXT := Color("#f1e6c8")  ## light text on leather
const DIM := Color("#d6c7a6")  ## (2026-12-16: #b9a98a was too faint on leather)


static func _box(fill: Color, edge: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 8
	return s


## (2026-12-13, developer: "refine the UI in art style") Pages and strips are made of generated material now, not flat
## colour: aged parchment (grain, fibres, foxing spots, edges darkened by hands and lamp smoke, a brass frame and a thin
## ink rule inside it) and stitched leather. Made once (a few ms), nine-sliced so frames stay crisp.
const EDGE := 26  ## px of the frame + darkened border (the nine-slice margin)
static var _tex_cache := {}


static func _noise(seed_: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n


## A seamless square of material: `base` coloured by grain, with fibres running sideways and a few spots.
static func _material(key: String, size: int, base: Color, grain: float, fibres: float, spots: float, spot_color: Color) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var g := _noise(hash(key), 0.02, 4).get_seamless_image(size, size)
	var f := _noise(hash(key) + 1, 0.06, 2)
	var s := _noise(hash(key) + 2, 0.012, 3).get_seamless_image(size, size)
	for y in size:
		for x in size:
			var c := base * (1.0 - grain * 0.5 + grain * g.get_pixel(x, y).r)
			var fib := f.get_noise_2d(x * 0.25, y * 4.0)  # long thin fibres, side to side
			c = c.darkened(maxf(fib, 0.0) * fibres)
			var spot := smoothstep(0.66, 0.9, s.get_pixel(x, y).r)  # a few soft stains, not a pattern
			c = c.lerp(spot_color, spot * spots)
			c.a = 1.0
			img.set_pixel(x, y, c)
	return img


## The frame of a nine-sliced box: darken toward the edge (burn), then a band of `frame` colour `band` px in from the
## edge, then a thin `rule` line further in. Distances are to the NEAREST edge, so edges tile along their length.
static func _frame(img: Image, edge: int, burn_color: Color, burn: float, frame: Color, band: Vector2, rule: Color, rule_at: float, stitch: bool) -> void:
	var size := img.get_width()
	for y in size:
		for x in size:
			var d := float(mini(mini(x, y), mini(size - 1 - x, size - 1 - y)))
			var c := img.get_pixel(x, y)
			c = c.lerp(burn_color, (1.0 - smoothstep(0.0, edge - 2.0, d)) * burn)
			if d >= band.x and d < band.y:
				var shine := 1.0 - absf(d - (band.x + band.y) * 0.5) / ((band.y - band.x) * 0.5 + 0.01)
				c = frame.darkened(0.25).lerp(frame.lightened(0.3), shine * 0.8)
			elif absf(d - rule_at) < 0.75:
				var along := x if absf(float(y) - d) < 0.5 or absf(float(size - 1 - y) - d) < 0.5 else y  # position along this edge
				if not stitch or (along % 8) < 5:  # leather: a stitched seam; parchment: a ruled line
					c = c.lerp(rule, rule.a)
			c.a = 1.0
			img.set_pixel(x, y, c)


static func _styled(key: String, img: Image, edge: int, pad: int) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(img)
	s.set_texture_margin_all(edge)
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH  # (tiling showed a grid: the centre of a nine-slice is not seamless)
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.set_content_margin_all(pad)
	_tex_cache[key] = s
	return s


## An aged parchment page with a brass frame.
static func parchment(pad: int = 22) -> StyleBoxTexture:
	if _tex_cache.has("parch"):
		var c: StyleBoxTexture = _tex_cache["parch"].duplicate()
		c.set_content_margin_all(pad)
		return c
	var img := _material("parch", 320, PARCH, 0.12, 0.05, 0.16, Color("#b08850"))
	_frame(img, EDGE, Color("#8a6a3e"), 0.55, BRASS, Vector2(0, 4), Color(INK, 0.45), 9.0, false)
	return _styled("parch", img, EDGE, pad)


## A stitched leather strip (HUD, buttons). `tint` recolours it (hover, pressed).
static func leather(alpha: float = 1.0, edge: Color = BRASS) -> StyleBoxTexture:
	var key := "leather_%s" % edge.to_html()
	if not _tex_cache.has(key):
		var img := _material("leather", 128, Color("#3a2718"), 0.35, 0.12, 0.25, Color("#1e130b"))
		_frame(img, 11, Color("#120b06"), 0.6, edge, Vector2(0, 2), Color(Color("#d9b77a"), 0.55), 5.0, true)
		_styled(key, img, 11, 12)
	var s: StyleBoxTexture = _tex_cache[key].duplicate()
	s.modulate_color = Color(1, 1, 1, alpha)
	return s


static func _font(path: String, weight: int = 0) -> Font:
	var f := load(path) as Font
	if weight == 0 or f == null:
		return f
	var v := FontVariation.new()
	v.base_font = f
	v.variation_opentype = {"wght": weight}
	return v


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = _font("res://assets/fonts/CrimsonPro.ttf", 500)
	t.default_font_size = 21
	var title_font := _font("res://assets/fonts/PirataOne-Regular.ttf")
	# Pages.
	var page := parchment(22)
	t.set_stylebox("panel", "PanelContainer", page)
	t.set_stylebox("panel", "Panel", page)
	t.set_stylebox("panel", "AcceptDialog", page)
	t.set_stylebox("embedded_border", "Window", page)
	t.set_color("font_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_color("title_color", "Window", INK)
	t.set_color("default_color", "RichTextLabel", INK)  # the talk box scrolls (2026-12-13)
	# Scroll bars (2026-12-13, developer: "more scroll bars in everything"): a dark leather track and a brass grip,
	# wide enough to see and to grab with the mouse.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track := _box(Color(LEATHER, 0.45), Color(BRASS, 0.5), 1, 6, 0)
		track.shadow_size = 0
		var grip := _box(BRASS, Color("#7a5a2a"), 1, 6, 0)
		grip.shadow_size = 0
		var grip_hot := _box(BRASS_LIGHT, BRASS, 1, 6, 0)
		grip_hot.shadow_size = 0
		if bar == "VScrollBar":
			track.content_margin_left = 6
			track.content_margin_right = 6
		else:
			track.content_margin_top = 6
			track.content_margin_bottom = 6
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("scroll_focus", bar, track)
		t.set_stylebox("grabber", bar, grip)
		t.set_stylebox("grabber_highlight", bar, grip_hot)
		t.set_stylebox("grabber_pressed", bar, grip_hot)
	var line := StyleBoxLine.new()
	line.color = BRASS
	line.thickness = 2
	t.set_stylebox("separator", "HSeparator", line)
	# Titles (menu headings).
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", title_font)
	t.set_font_size("font_size", "Title", 40)
	t.set_color("font_color", "Title", RUST)
	# Buttons: leather with a brass edge, parchment text.
	t.set_font("font", "Button", title_font)
	t.set_font_size("font_size", "Button", 24)
	t.set_stylebox("normal", "Button", leather(1.0, Color("#7a5a2a")))
	t.set_stylebox("hover", "Button", leather(1.0, BRASS_LIGHT))
	var pressed := leather(1.0, BRASS_LIGHT)
	pressed.modulate_color = Color(1.0, 0.62, 0.5)  # the rust of a pressed button
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", leather(0.55, Color("#7a5a2a")))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), BRASS_LIGHT, 3, 3, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BRASS_LIGHT)
	t.set_color("font_focus_color", "Button", BRASS_LIGHT)
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_stylebox("normal", "LineEdit", _box(PARCH_DARK, Color("#7a5a2a"), 1, 2, 8))
	t.set_stylebox("focus", "LineEdit", _box(PARCH_DARK, BRASS, 2, 2, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", RUST)
	t.set_stylebox("background", "ProgressBar", _box(LEATHER, BRASS, 2, 3, 0))
	# Game menu tabs: ink on parchment, a brass underline; the open page is rust with a thick underline.
	for variation: String in ["TabButton", "TabActive"]:
		t.set_type_variation(variation, "Button")
		t.set_font_size("font_size", variation, 28)
		var under := StyleBoxFlat.new()
		under.bg_color = Color(0, 0, 0, 0)
		under.border_color = RUST if variation == "TabActive" else Color(0, 0, 0, 0)
		under.border_width_bottom = 4
		under.set_content_margin_all(8)
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var box: StyleBoxFlat = under.duplicate()
			if state == "hover" and variation == "TabButton":
				box.border_color = BRASS
			t.set_stylebox(state, variation, box)
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(color_name, variation, RUST if variation == "TabActive" else INK)
	# On the 3D world: leather strips, light text.
	t.set_type_variation("HudPanel", "Label")
	t.set_stylebox("normal", "HudPanel", leather(0.86))
	t.set_font_size("font_size", "HudPanel", 19)
	t.set_color("font_color", "HudPanel", TEXT)
	t.set_color("font_outline_color", "HudPanel", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "HudPanel", 2)
	t.set_type_variation("BarText", "Label")
	t.set_font_size("font_size", "BarText", 15)
	t.set_color("font_color", "BarText", Color.WHITE)
	t.set_color("font_outline_color", "BarText", Color(0, 0, 0, 0.9))
	t.set_constant("outline_size", "BarText", 4)
	t.set_type_variation("Tag", "Label")  # small muted line inside a page
	t.set_color("font_color", "Tag", Color("#6b5538"))
	t.set_font_size("font_size", "Tag", 18)
	t.set_type_variation("CornerTag", "Label")  # version tag over the world
	t.set_color("font_color", "CornerTag", TEXT)
	t.set_color("font_outline_color", "CornerTag", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "CornerTag", 4)
	t.set_font_size("font_size", "CornerTag", 15)
	return t


## A baroque scroll (a spiral that tightens) growing from `p` sideways (`dir` +1 right, -1 left), curling up (`up`) or down.
## The one ornament of the HUD (bar ends, banner ends, talk box corners): minimalist baroque.
static func curl(ci: CanvasItem, p: Vector2, dir: float, r: float, color: Color = BRASS, width: float = 2.0, up: bool = true) -> void:
	var c := p + Vector2(dir * r, 0)
	var pts := PackedVector2Array()
	for i in 22:
		var a := PI + i * 0.3
		var v := Vector2(cos(a), sin(a) * (1.0 if up else -1.0)) * r * (1.0 - i / 30.0)
		pts.append(c + Vector2(v.x * dir, v.y))
	ci.draw_polyline(pts, color, width, true)
	ci.draw_circle(pts[-1], width * 0.9, color)


## A small diamond stud.
static func diamond(ci: CanvasItem, c: Vector2, r: float, fill: Color = BRASS_LIGHT, edge: Color = INK) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	ci.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	ci.draw_polyline(pts, edge, 1.5)


## "Dead Reckoning  alpha 0.5.0" from project.godot (shown in menus and the HUD corner).
static func version() -> String:
	return "%s  ·  %s" % [ProjectSettings.get_setting("application/config/name", ""), ProjectSettings.get_setting("application/config/version", "")]


## A small version tag in the bottom-right corner of `parent` (alpha builds say what they are).
static func tag(parent: Node) -> Label:
	var l := Label.new()
	l.name = "VersionTag"
	l.theme_type_variation = "CornerTag"
	l.theme = parent.get_tree().root.theme  # CanvasLayers pass no theme down
	l.text = version() + "  ·  " + parent.tr("ALPHA: things will change")
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
