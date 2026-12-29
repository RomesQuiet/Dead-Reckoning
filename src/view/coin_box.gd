extends PanelContainer
## Whenever coins come or go, for whatever reason (pay, loot, a toll, a reward), a small box says how much and what
## you have now (developer, 2026-12-29). It watches the purse, so no deal anywhere can be missed.

const Ui := preload("res://src/view/ui_theme.gd")
const SECONDS := 3.5

var _text := Label.new()
var _had := -1
var _sum := 0  ## what came and went while the box is up
var _left := 0.0
var _who: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # (deals are made while the world is paused)
	add_theme_stylebox_override("panel", Ui.slim(0.95, Vector2(24, 12)))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_text)
	anchor_left = 1.0  # under your coins, top right
	anchor_right = 1.0
	offset_left = -24.0
	offset_right = -24.0
	offset_top = 112.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	z_index = 2
	visible = false


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("player")
	if p == null:
		return
	if p != _who:  # a new world or a loaded one: that purse is not a deal
		_who = p
		_had = -1
	var now := int(p.coins)
	if _had >= 0 and now != _had and not get_tree().get_first_node_in_group("loading"):
		_sum = (_sum if _left > 0.0 else 0) + now - _had
		_text.text = (tr("Received: %d coins") if _sum >= 0 else tr("Paid: %d coins")) % absi(_sum) + "\n" + tr("Purse: %d") % now
		_left = SECONDS
		visible = true
		reset_size()
	_had = now
	if _left > 0.0:
		_left -= delta / maxf(Engine.time_scale, 1.0)
		if _left <= 0.0:
			visible = false
