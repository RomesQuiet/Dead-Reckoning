extends Control
## The line of keys at the foot of the chart, and how far the chart is drawn while it is still being made.

const Marks := preload("res://src/view/map/chart_marks.gd")
const UiTheme := preload("res://src/view/ui_theme.gd")
const MenuUI := preload("res://src/view/menu/menu_ui.gd")

var map: Control
var _busy_of := 0  ## the most that was waiting since it began
var _busy_left := 0
var _note := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh() -> void:
	var left: int = map.chart.pending() if map.chart else 0
	if left == _busy_left and _note == map._note and left == 0:
		return
	_note = map._note
	_busy_of = maxi(_busy_of, left) if left > 0 else 0
	_busy_left = left
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	var words := "%s   ·   %s   ·   %s   ·   %s   ·   %s" % [tr("Hold right button: travel"), tr("Right click: flag"), tr("Wheel: zoom"),
		"%s: %s" % [MenuUI.key_name("map_center"), tr("find me")], "%s: %s" % [MenuUI.key_name("map_measure"), tr("measure")]]
	var y := size.y - 18.0
	draw_string_outline(font, Vector2(24, y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Marks.DARK)
	draw_string(font, Vector2(24, y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(Marks.INK, 0.8))
	if _note != "":  # why you can't travel there
		draw_string_outline(font, Vector2(0, size.y - 60.0), _note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, 7, Marks.DARK)
		draw_string(font, Vector2(0, size.y - 60.0), _note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color("#ff9a78"))
	if _busy_left > 0:
		var r := Rect2(24, y - 40.0, 200, 3)
		draw_rect(r, Color(1, 1, 1, 0.15))
		draw_rect(Rect2(r.position, Vector2(r.size.x * (1.0 - float(_busy_left) / maxf(_busy_of, 1.0)), 3)), UiTheme.BRASS_LIGHT)
		draw_string(font, r.position + Vector2(0, -8), tr("Drawing the chart…"), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Marks.INK)
