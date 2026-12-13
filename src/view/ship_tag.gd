extends Node3D
## What floats over a ship (developer, 2026-12-13): her name above the mastheads and a health bar under it.
## A child of the ship: ShipTag.on(ship, reach), then say(text, share of hull left).

const ShipModel := preload("res://src/view/ship_model.gd")
const WIDE := 96  ## bar size in pixels of its picture
const HIGH := 10

static var _white: ImageTexture
var label := Label3D.new()
var _back := Sprite3D.new()
var _fill := Sprite3D.new()
var _reach := 300.0


static func on(ship: Node3D, reach: float = 300.0, font_size: int = 30) -> Node3D:
	var tag: Node3D = load("res://src/view/ship_tag.gd").new()
	tag.name = "Tag"
	tag._reach = reach
	tag.label.font_size = font_size
	ship.add_child(tag)
	tag.fit()
	return tag


func _ready() -> void:
	if _white == null:
		var img := Image.create(WIDE, HIGH, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.offset = Vector2(0, 14)  # the words stand on the bar
	label.visibility_range_end = _reach
	add_child(label)
	for s: Sprite3D in [_back, _fill]:
		s.texture = _white
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.fixed_size = true
		s.pixel_size = 0.0006
		s.centered = false
		s.offset = Vector2(-WIDE / 2.0, -HIGH / 2.0)
		s.visibility_range_end = _reach
		s.double_sided = false
		add_child(s)
	_back.modulate = Color(0.08, 0.05, 0.03, 0.85)
	_back.render_priority = 0
	_fill.render_priority = 1
	_fill.region_enabled = true
	say("", 1.0)


## Sits clear above the highest mast and the flag flown from it (world_gen._hang sizes the flag by hit_radius).
func fit() -> void:
	var top := ShipModel.top(get_parent())
	var flag := clampf(float(get_parent().hit_radius()) * 0.35, 1.2, 5.0)
	position = Vector3(0, (top if top > 0.0 else 7.0) + 1.5 + flag, 0)


func say(text: String, share: float) -> void:
	label.text = text
	share = clampf(share, 0.0, 1.0)
	_back.visible = share > 0.0
	_fill.visible = share > 0.0
	_fill.region_rect = Rect2(0, 0, maxf(WIDE * share, 1.0), HIGH)
	_fill.modulate = Color(0.85, 0.18, 0.12).lerp(Color(0.35, 0.75, 0.3), clampf((share - 0.25) * 1.6, 0.0, 1.0))
