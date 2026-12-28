extends Control
## The buttons on the chart: zoom, you, the whole sea, measure, layers, legend, the side page; and the two cards
## they open. A plate at the top says when the chart is still being drawn.

const Marks := preload("res://src/view/map/chart_marks.gd")

var map: Control
var _measure: Button
var _layers: Button
var _legend: Button
var _layer_card: PanelContainer
var _legend_card: PanelContainer
var _checks: Array[CheckBox] = []
var _busy: Control  ## "the chart is still being drawn", with how much of it is done
var _busy_of := 0  ## the most that was waiting since it began
var _busy_left := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := HBoxContainer.new()
	bar.position = Vector2(10, 10)
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	_button(bar, tr("Zoom") + " +", "Zoom in (E, wheel)", func() -> void: map.zoom_by(0.5))
	_button(bar, tr("Zoom") + " −", "Zoom out (Q, wheel)", func() -> void: map.zoom_by(2.0))
	_button(bar, tr("Find me"), "Centre on you (Space)", func() -> void: map.view.focus(map.here()))
	_button(bar, tr("Whole sea"), "The whole sea", func() -> void: map.view.focus(Vector2.ZERO, map.view.max_mpp()))
	_measure = _button(bar, tr("Measure"), "Measure a distance (R)", func() -> void: map.set_measuring(not map.measuring))
	_layers = _button(bar, tr("Layers"), "What the chart shows (L)", func() -> void:
		_legend_card.visible = false
		map.show_layers(not map.layers_open))
	_legend = _button(bar, tr("Legend"), "What the symbols mean", func() -> void:
		map.show_layers(false)
		_legend_card.visible = not _legend_card.visible
		refresh())
	_button(bar, tr("Side page"), "Show or hide the side page (H)", func() -> void: map.show_panel(not map.panel_shown))
	_layer_card = _card()
	var grid := GridContainer.new()
	grid.columns = 2  # (one long column of thirteen ran down half the chart)
	grid.add_theme_constant_override("h_separation", 14)
	_layer_card.add_child(grid)
	for l: Array in map.LAYER_LIST:
		var box := CheckBox.new()
		box.text = tr(l[1])
		box.focus_mode = Control.FOCUS_NONE
		box.add_theme_font_size_override("font_size", 21)
		box.toggled.connect(func(_on: bool) -> void: map.toggle_layer(l[0]))
		grid.add_child(box)
		_checks.append(box)
	_legend_card = _card()
	var key := Control.new()
	key.custom_minimum_size = Vector2(300, 340)
	key.draw.connect(_draw_legend.bind(key))
	_legend_card.add_child(key)
	_busy = Control.new()
	_busy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy.position = Vector2(10, 66)
	_busy.size = Vector2(300, 46)
	_busy.draw.connect(_draw_busy)
	add_child(_busy)


func _draw_busy() -> void:
	var r := Rect2(Vector2.ZERO, _busy.size)
	_busy.draw_rect(r, Color(0.09, 0.05, 0.03, 0.92))
	_busy.draw_rect(r, Marks.BRASS, false, 1.5)
	_busy.draw_string(get_theme_default_font(), Vector2(12, 23), tr("Drawing the chart…"), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Marks.INK)
	var track := Rect2(12, 31, r.size.x - 24, 8)
	_busy.draw_rect(track, Color(0, 0, 0, 0.6))
	_busy.draw_rect(Rect2(track.position, Vector2(track.size.x * (1.0 - float(_busy_left) / maxf(_busy_of, 1.0)), track.size.y)), Marks.GOLD)


func _card() -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = "Slim"
	card.position = Vector2(10, 66)
	card.visible = false
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	return card


func _button(bar: Control, text: String, tip: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tr(tip)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(46, 46)
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(pressed)
	bar.add_child(b)
	return b


func refresh() -> void:
	if map == null or _layer_card == null:
		return
	_layer_card.visible = map.layers_open
	if map.layers_open:
		_legend_card.visible = false
	for i in _checks.size():
		_checks[i].set_pressed_no_signal(map.layer(map.LAYER_LIST[i][0]))
		_checks[i].text = ("► " if i == map._layer_sel else "    ") + tr(map.LAYER_LIST[i][1])
	_measure.modulate = Color("#8fe0ff") if map.measuring else Color.WHITE
	var left: int = map.chart.pending() if map.chart else 0
	_busy.visible = left > 0 and not map.layers_open and not _legend_card.visible
	_busy_of = maxi(_busy_of, left) if left > 0 else 0
	_busy_left = left
	_busy.queue_redraw()


func _draw_legend(on: Control) -> void:
	var font := get_theme_default_font()
	var rows: Array = [["you", "You"], ["boat", "Your boat"], ["flag", "Your waypoint"], ["quest", "Quest"], ["dock", "Dock: boats for sale"],
		["shipyard", "Shipyard"], ["fort", "Marine fortress or HQ"], ["base", "Marine base"], ["landmark", "Landmark"], ["ship", "Ship in sight"], ["person", "Someone you met"]]
	for i in rows.size():
		var at := Vector2(18, 18 + i * 30)
		match rows[i][0]:
			"you": Marks.arrow(on, at, Vector2.UP, 9.0, Marks.RED)
			"boat": Marks.hull(on, at, Vector2.RIGHT, 10.0, Color("#b98a52"))
			"flag": Marks.flag(on, at + Vector2(-5, 9), Marks.GOLD)
			"quest": Marks.quest(on, at)
			"dock": Marks.anchor(on, at, 1.0)
			"shipyard": Marks.shipyard(on, at, 1.0)
			"fort": Marks.fort(on, at, 10.0, 1.0)
			"base": Marks.base(on, at, 1.0)
			"landmark": Marks.landmark(on, at, 1.0)
			"ship": Marks.hull(on, at, Vector2.RIGHT, 8.0, Color("#e9dcae"))
			"person":
				on.draw_circle(at, 4.5, Marks.DARK)
				on.draw_circle(at, 3.0, Marks.PEOPLE)
		on.draw_string(font, at + Vector2(28, 7), tr(rows[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Marks.INK)
