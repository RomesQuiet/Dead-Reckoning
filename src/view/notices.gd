extends VBoxContainer
## The one place news appears (2026-12-29, developer: "too confusing, hierarchy"). Three kinds, three weights:
## a big event = the centre banner (hud.popup), one at a time, never over a talk;
## a hint = a marked card on the right, never during a talk or a fight;
## what just happened (a line from the game, coins) = small cards in the same column, also while you deal.
## Coins are watched at the purse, so no deal anywhere can be missed.

const Ui := preload("res://src/view/ui_theme.gd")
const WIDE := 340.0
const COIN_SECONDS := 3.5
const BANNER_SECONDS := 6.0
const TIP_SECONDS := 10.0

var message := Label.new()
var coins := Label.new()
var tip := Label.new()
var banner: Label  ## hud.popup
var _had := -1
var _sum := 0  ## what came and went while the card is up
var _coin_left := 0.0
var _banner_left := 0.0
var _tip_left := 0.0
var _who: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # (deals are made while the world is paused)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	anchor_left = 1.0  # under your coins, top right
	anchor_right = 1.0
	offset_left = -24.0
	offset_right = -24.0
	offset_top = 136.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	z_index = 2
	for l: Label in [message, coins, tip]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Ui.slim(0.93, Vector2(20, 10)))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size_flags_horizontal = Control.SIZE_SHRINK_END
		card.visible = false
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(WIDE if l != coins else 200.0, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 19)
		card.add_child(l)
		add_child(card)


static func _show(l: Label, on: bool) -> void:
	(l.get_parent() as Control).visible = on


func _process(delta: float) -> void:
	var p := get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var step := delta / maxf(Engine.time_scale, 1.0)
	var map := get_tree().get_first_node_in_group("map_screen") as CanvasItem
	visible = not get_node("/root/Pause").is_open() and not (map != null and map.visible)
	_coins(p, step)
	var save := get_node("/root/SaveGame")
	if save.message != message.text:
		message.text = save.message
	_show(message, message.text != "")
	var talking := get_tree().paused
	var fighting := get_tree().get_nodes_in_group("enemy").any(func(n: Node3D) -> bool: return n.global_position.distance_to(p.global_position) < 12.0)
	_show(tip, _tip_left > 0.0 and not talking and not fighting)
	if not talking and not fighting:
		_tip_left -= step
		if _tip_left <= 0.0:
			var hint: Array = _take(save.popups, true)
			if not hint.is_empty():
				tip.text = "%s\n%s" % [String(hint[0]).to_upper(), hint[1]]
				_tip_left = TIP_SECONDS
	if banner == null or not banner.is_inside_tree():
		return
	banner.visible = _banner_left > 0.0 and visible and not talking
	if talking:
		return
	_banner_left -= step
	if _banner_left <= 0.0:
		var news: Array = _take(save.popups, false)
		banner.visible = visible and not news.is_empty()
		if not news.is_empty():
			banner.text = "%s\n%s" % [String(news[0]).to_upper(), news[1]]
			banner.reset_size()
			_banner_left = BANNER_SECONDS


## The oldest waiting hint (or the oldest piece of news), taken off the queue; [] if none.
static func _take(queue: Array, hints: bool) -> Array:
	for i in queue.size():
		if (queue[i].size() > 2) == hints:
			return queue.pop_at(i)
	return []


func _coins(p: Node, step: float) -> void:
	if p != _who:  # a new world or a loaded one: that purse is not a deal
		_who = p
		_had = -1
	var now := int(p.coins)
	if _had >= 0 and now != _had and not get_tree().get_first_node_in_group("loading"):
		_sum = (_sum if _coin_left > 0.0 else 0) + now - _had
		coins.text = (tr("Received: %d coins") if _sum >= 0 else tr("Paid: %d coins")) % absi(_sum) + "\n" + tr("Purse: %d") % now
		_coin_left = COIN_SECONDS
	_had = now
	_coin_left -= step
	_show(coins, _coin_left > 0.0)
