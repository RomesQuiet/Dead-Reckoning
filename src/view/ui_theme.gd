extends RefCounted
## The game's one look for every menu, panel and HUD (set on the root window in settings.gd, so all UI gets it).
## Dark sea-blue panels with a brass edge, readable text, clear focus for keyboard/controller. Tune colours here.

const INK := Color("#0f1a24e6")  ## panel fill (a little see-through)
const BRASS := Color("#c9a25a")
const TEXT := Color("#efe6d2")
const DIM := Color("#9fb0bf")


static func _box(fill: Color, edge: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 6
	return s


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.set_stylebox("panel", "PanelContainer", _box(INK, BRASS, 2, 8, 18))
	t.set_stylebox("panel", "Panel", _box(INK, BRASS, 2, 8, 18))
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 4)
	t.set_stylebox("normal", "Button", _box(Color("#1b2c3be6"), Color("#3c5468"), 1, 6, 10))
	t.set_stylebox("hover", "Button", _box(Color("#24394cf0"), BRASS, 1, 6, 10))
	t.set_stylebox("pressed", "Button", _box(Color("#2f4a60"), BRASS, 2, 6, 10))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), BRASS, 2, 6, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BRASS.lightened(0.3))
	t.set_color("font_focus_color", "Button", BRASS.lightened(0.3))
	t.set_stylebox("normal", "LineEdit", _box(Color("#0b141ce6"), Color("#3c5468"), 1, 4, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color("#0b141ce6"), BRASS, 1, 4, 8))
	t.set_stylebox("background", "ProgressBar", _box(Color("#0b141cd0"), Color("#3c5468"), 1, 4, 0))
	# HUD text block: its own panel (labels elsewhere stay plain).
	t.set_type_variation("HudPanel", "Label")
	t.set_stylebox("normal", "HudPanel", _box(Color("#0f1a24b0"), Color("#c9a25a80"), 1, 6, 10))
	t.set_font_size("font_size", "HudPanel", 16)
	t.set_type_variation("Tag", "Label")
	t.set_color("font_color", "Tag", DIM)
	t.set_font_size("font_size", "Tag", 14)
	return t


## "Dead Reckoning  alpha 0.5.0" from project.godot (shown in menus and the HUD corner).
static func version() -> String:
	return "%s  ·  %s" % [ProjectSettings.get_setting("application/config/name", ""), ProjectSettings.get_setting("application/config/version", "")]


## A small version tag in the bottom-right corner of `parent` (alpha builds say what they are).
static func tag(parent: Node) -> Label:
	var l := Label.new()
	l.name = "VersionTag"
	l.theme_type_variation = "Tag"
	l.text = version() + "  ·  " + parent.tr("ALPHA: things will change")
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
