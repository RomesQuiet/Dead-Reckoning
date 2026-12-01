extends Control
## Title screen (the project's main scene): Continue (if there's a save), New game, Settings, Quit.

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const GAME := "res://src/view/main.tscn"

var _main: Control
var _settings: Control


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_main = Control.new()
	_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_main)
	var v := MenuUI.panel(_main, "Dead Reckoning")  # the title: a name, never translated
	var sub := Label.new()
	sub.text = tr("An open sea that remembers you")
	sub.theme_type_variation = "Tag"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	preload("res://src/view/ui_theme.gd").tag(_main)
	if SaveGame.latest_slot() != "":
		MenuUI.button(v, tr("Continue"), continue_game).grab_focus.call_deferred()
	var new_button := MenuUI.button(v, tr("New game"), _show_new_world)
	if SaveGame.latest_slot() == "":
		new_button.grab_focus.call_deferred()  # keyboard/controller can start without a mouse
	MenuUI.button(v, tr("Settings"), _show_settings)
	MenuUI.button(v, tr("Quit"), get_tree().quit)


func new_game() -> void:
	SaveGame.new_game()
	get_tree().change_scene_to_file(GAME)


## Before a new world is made: its own settings, chosen now and kept with it (Settings.WORLD_KEYS).
func _show_new_world() -> void:
	_main.visible = false
	_settings = Control.new()
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var v := MenuUI.panel(_settings, tr("New world"))
	var l := Label.new()
	l.text = tr("These shape how your world lives. They stay with it: change them later only if you mean to.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(520, 0)
	v.add_child(l)
	MenuUI.world_rows(v, tr, false)
	MenuUI.button(v, tr("Start"), new_game).grab_focus.call_deferred()
	MenuUI.button(v, tr("Back"), _build)


func continue_game() -> void:
	SaveGame.continue_after_load = true
	get_tree().change_scene_to_file(GAME)


func _show_settings() -> void:
	_main.visible = false
	_settings = Control.new()
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var v := MenuUI.panel(_settings, tr("Settings"))
	MenuUI.settings_rows(v, tr)
	MenuUI.button(v, tr("Back"), _build).grab_focus.call_deferred()  # rebuild = new language shows at once
