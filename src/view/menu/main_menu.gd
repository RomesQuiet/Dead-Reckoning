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
	var v := MenuUI.panel(_main, tr("Sea Game (working title)"))
	if FileAccess.file_exists(SaveGame.QUICK_SLOT):
		MenuUI.button(v, tr("Continue"), continue_game).grab_focus.call_deferred()
	var new_button := MenuUI.button(v, tr("New game"), new_game)
	if not FileAccess.file_exists(SaveGame.QUICK_SLOT):
		new_button.grab_focus.call_deferred()  # keyboard/controller can start without a mouse
	MenuUI.button(v, tr("Settings"), _show_settings)
	MenuUI.button(v, tr("Quit"), get_tree().quit)


func new_game() -> void:
	SaveGame.new_game()
	get_tree().change_scene_to_file(GAME)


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
