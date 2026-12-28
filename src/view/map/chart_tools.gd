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
var _busy: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := HBoxContainer.new()
	bar.position = Vector2(10, 10)
	bar.add_theme_constant_override("separation", 4)
	add_child(bar)
	_button(bar, "+", "Zoom in (E, wheel)", func() -> void: map.zoom_by(0.5))
	_button(bar, "−", "Zoom out (Q, wheel)", func() -> void: map.zoom_by(2.0))
	_button(bar, tr("Me"), "Centre on you (Space)", func() -> void: map.view.focus(map.here()))
	_button(bar, tr("Sea"), "The whole sea", func() -> void: map.view.focus(Vector2.ZERO, map.view.max_mpp()))
	_measure = _button(bar, tr("Measure"), "Measure a distance (R)", func() -> void: map.set_measuring(not map.measuring))
	_layers = _button(bar, tr("Layers"), "What the chart shows (L)", func() -> void:
		_legend_card.visible = false
		map.show_layers(not map.layers_open))
	_legend = _button(bar, tr("Legend"), "What the symbols mean", func() -> void:
		map.show_layers(false)
		_legend_card.visible = not _legend_card.visible
		refresh())
	_button(bar, "⟷", "Show or hide the side page (H)", func() -> void: map.show_panel(not map.panel_shown))
	_layer_card = _card()
	var grid := GridContainer.new()
	grid.columns = 1
	_layer_card.add_child(grid)
	for l: Array in map.LAYER_LIST:
		var box := CheckBox.new()
		box.text = tr(l[1])
		box.focus_mode = Control.FOCUS_NONE
		box.add_theme_font_size_override("font_size", 16)
		box.toggled.connect(func(_on: bool) -> void: map.toggle_layer(l[0]))
		grid.add_child(box)
		_checks.append(box)
	_legend_card = _card()
	var key := Control.new()
	key.custom_minimum_size = Vector2(230, 262)
	key.draw.connect(_draw_legend.bind(key))
	_legend_card.add_child(key)
	_busy = Label.new()
	_busy.theme_type_variation = "Plate"
	_busy.add_theme_font_size_override("font_size", 14)
	_busy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy.position = Vector2(12, 56)
	add_child(_busy)


func _card() -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = "Slim"
	card.position = Vector2(10, 56)
	card.visible = false
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	return card


func _button(bar: Control, text: String, tip: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tr(tip)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 38)
	b.add_theme_font_size_override("font_size", 17)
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
	_busy.text = tr("Drawing the chart… %d") % left


func _draw_legend(on: Control) -> void:
	var font := get_theme_default_font()
	var rows: Array = [["you", "You"], ["boat", "Your boat"], ["flag", "Your waypoint"], ["quest", "Quest"], ["dock", "Dock: boats for sale"],
		["shipyard", "Shipyard"], ["fort", "Marine fortress or HQ"], ["base", "Marine base"], ["landmark", "Landmark"], ["ship", "Ship in sight"], ["person", "Someone you met"]]
	for i in rows.size():
		var at := Vector2(16, 14 + i * 23)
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
		on.draw_string(font, at + Vector2(24, 6), tr(rows[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Marks.INK)
