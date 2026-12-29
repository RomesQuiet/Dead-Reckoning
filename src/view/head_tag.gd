extends Node3D
## What floats over a ship or a person (developer, 2026-12-13): the level on the left, the health bar on the right
## (thin and long, like Assassin's Creed), a ship's name above. Ships call say() themselves; a person shows it for a
## while after you deal with them (show_for).

const ShipModel := preload("res://src/view/ship_model.gd")
const WIDE := 260  ## pixels of the bar's picture (about 120 on a 1080p screen)
const HIGH := 20

static var _white: ImageTexture
var label := Label3D.new()
var _level := Label3D.new()
var _box := Sprite3D.new()
var _back := Sprite3D.new()
var _fill := Sprite3D.new()
var _reach := 300.0
var _drop := 0.0  ## pixels below the anchor (a person's name is written there already)
var _left := 0.0  ## seconds a person's tag stays up


static func on(owner_node: Node3D, reach: float = 300.0, font_size: int = 32, drop: float = 0.0) -> Node3D:
	var tag: Node3D = load("res://src/view/head_tag.gd").new()
	tag.name = "Tag"
	tag._reach = reach
	tag._drop = drop
	tag.label.font_size = font_size
	owner_node.add_child(tag)
	tag.fit()
	return tag


func _ready() -> void:
	set_process(false)
	if _white == null:
		var img := Image.create(WIDE, HIGH * 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	for l: Label3D in [label, _level]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.fixed_size = true
		l.pixel_size = 0.0006
		l.visibility_range_end = _reach
		add_child(l)
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.offset = Vector2(0, 24 - _drop)
	_level.font_size = 40
	_level.outline_size = 6
	_level.offset = Vector2(-WIDE / 2.0 - 32, -_drop)
	_level.render_priority = 2
	_level.outline_render_priority = 1
	for s: Sprite3D in [_box, _back, _fill]:
		s.texture = _white
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.fixed_size = true
		s.pixel_size = 0.0006
		s.centered = false
		s.region_enabled = true
		s.region_rect = Rect2(0, 0, WIDE, HIGH)
		s.offset = Vector2(-WIDE / 2.0, -HIGH / 2.0 - _drop)
		s.visibility_range_end = _reach
		add_child(s)
	_box.region_rect = Rect2(0, 0, 56, HIGH * 2)
	_box.offset = Vector2(-WIDE / 2.0 - 60, -HIGH - _drop)
	_box.modulate = Color(0.08, 0.05, 0.03, 0.85)
	_back.modulate = Color(0.08, 0.05, 0.03, 0.85)
	_fill.render_priority = 1
	say("", 1.0)


## A ship's tag sits clear above the highest mast and the flag flown from it (world_gen._hang sizes it by hit_radius).
func fit() -> void:
	var ship := get_parent()
	if not ship.has_method("hit_radius"):
		return
	var top := ShipModel.top(ship)
	var flag := clampf(float(ship.hit_radius()) * 0.35, 1.2, 5.0)
	position = Vector3(0, (top if top > 0.0 else 7.0) + 1.5 + flag, 0)


## `share` of health left (0 = no bar), `level` (0 = none: an empty ship has no captain).
func say(text: String, share: float, level: int = 0) -> void:
	label.text = text
	share = clampf(share, 0.0, 1.0)
	_back.visible = share > 0.0
	_fill.visible = share > 0.0
	_fill.region_rect = Rect2(0, 0, maxf(WIDE * share, 1.0), HIGH)
	_fill.modulate = Color(0.85, 0.18, 0.12).lerp(Color(0.35, 0.75, 0.3), clampf((share - 0.25) * 1.6, 0.0, 1.0))
	_level.text = str(level) if level > 0 else ""
	if level > 0 and is_inside_tree():  # against yours: grey = no match for you, white = even, amber = careful, red = run
		var me := get_tree().get_first_node_in_group("player")
		var gap: int = level - (preload("res://src/sim/progression.gd").level_for(me.xp) if me and me.get("xp") != null else level)
		_level.modulate = Color("#e2503a") if gap >= 8 else Color("#f0a63c") if gap >= 3 else Color("#a9a294") if gap <= -5 else Color("#f3ead6")
	_box.visible = level > 0


## A person: up for `seconds`, and for as long as they are fighting you.
func show_for(seconds: float) -> void:
	_left = maxf(_left, seconds)
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	_left -= delta / maxf(Engine.time_scale, 1.0)
	var who := get_parent()
	if who.action == "attack_player" and not who.knocked_out:
		_left = maxf(_left, 3.0)
	visible = _left > 0.0 and not who.dead
	if not visible:
		set_process(false)
		return
	say("", float(who.health.current) / float(who.health.maximum) if not who.knocked_out else 0.0, who.level())
