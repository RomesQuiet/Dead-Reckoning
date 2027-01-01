extends Node
## Registers every input action in code (keyboard + controller) so the whole
## control scheme lives in ONE readable file instead of the project settings.
## Registered as an autoload ("InputSetup") in project.godot.
##
## Game code must only ever ask for ACTIONS ("move_forward"), never raw keys.
## That keeps controller support and later console ports cheap.


func _enter_tree() -> void:
	# Movement
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("jump", KEY_SPACE)
	_add_key_action("sprint", KEY_SHIFT)
	_add_key_action("interact", KEY_E)
	_add_key_action("crouch", KEY_C)  # stealth (ADR-012)
	_add_button_action("crouch", JOY_BUTTON_DPAD_UP)  # (Back is the game menu)
	_add_mouse_action("attack", MOUSE_BUTTON_LEFT)
	_add_key_action("attack", KEY_F)
	_add_mouse_action("dodge", MOUSE_BUTTON_RIGHT)
	_add_mouse_action("aim", MOUSE_BUTTON_RIGHT)  # with a gun in hand the right button takes aim (Ctrl still dodges)
	_add_axis_action("aim", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_key_action("dodge", KEY_CTRL)  # (developer, 2026-12-26: parry on Q, dodge on Ctrl; in the water Ctrl dives)
	_add_key_action("choice_1", KEY_1)  # dialogue answers
	_add_key_action("choice_2", KEY_2)
	_add_key_action("choice_3", KEY_3)
	_add_key_action("choice_4", KEY_4)
	for i in range(5, 10):  # (long lists)
		_add_key_action("choice_%d" % i, KEY_0 + i)
	_add_key_action("type_message", KEY_T)  # talk freely to a character (AI)
	for i in 6:  # the weapon hotbar, like Fortnite (dialogue's 1-4 only count while the world is paused)
		_add_key_action("slot_%d" % (i + 1), KEY_1 + i)
	_add_mouse_action("weapon_next", MOUSE_BUTTON_WHEEL_DOWN)
	_add_mouse_action("weapon_prev", MOUSE_BUTTON_WHEEL_UP)
	_add_button_action("weapon_next", JOY_BUTTON_DPAD_RIGHT)
	_add_button_action("weapon_prev", JOY_BUTTON_DPAD_LEFT)
	_add_key_action("quick_save", KEY_F5)
	_add_key_action("quick_load", KEY_F9)
	_add_key_action("debug_overlay", KEY_F3)
	_add_key_action("block", KEY_Q)  # just before a blow lands = a parry; hold = a guard
	_add_key_action("special", KEY_R)
	_add_key_action("heavy", KEY_V)  # ADR-008
	_add_axis_action("heavy", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_key_action("ability_1", KEY_G)
	_add_axis_action("ability_1", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_key_action("ability_2", KEY_H)
	_add_button_action("ability_2", JOY_BUTTON_DPAD_DOWN)
	_add_key_action("lock_on", KEY_X)  # keep your eyes on one opponent (Tab is the game menu since 2026-12-31; at the helm X is the sail)
	_add_mouse_action("lock_on", MOUSE_BUTTON_MIDDLE)
	_add_button_action("lock_on", JOY_BUTTON_RIGHT_STICK)  # (it talks to people too, but not in a fight)
	_add_key_action("dive", KEY_CTRL)  # hold while swimming: swim down (Space under water: swim up)
	_add_key_action("trim_out", KEY_Z)  # sailing: ease the sail out (downwind)
	_add_key_action("trim_in", KEY_X)  # sailing: pull the sail in (towards the wind)
	_add_key_action("game_menu", KEY_TAB)  # the game menu: map, quests, bag, character, crew... (src/view/menu/pause_menu.gd)
	_add_key_action("map", KEY_M)  # straight to its map
	_add_key_action("inventory", KEY_I)  # your bag (src/view/errands.gd)
	_add_key_action("console", KEY_QUOTELEFT)  # cheat console (debug builds only)
	_add_key_action("console", KEY_F1)  # ...and F1: many keyboards (Portuguese) have no plain backtick key
	_add_key_action("tab_prev", KEY_Q)  # game menu: previous / next page (the world is paused there, so Q and E are free)
	_add_key_action("tab_next", KEY_E)
	# The map (ADR-006): the world is paused while it is open, so these share keys with the game's own.
	_add_key_action("map_pan_up", KEY_W)
	_add_key_action("map_pan_down", KEY_S)
	_add_key_action("map_pan_left", KEY_A)
	_add_key_action("map_pan_right", KEY_D)
	_add_key_action("map_zoom_in", KEY_R)  # (Q and E turn the menu's pages)
	_add_key_action("map_zoom_out", KEY_F)
	_add_key_action("map_center", KEY_SPACE)
	_add_mouse_action("map_wheel_in", MOUSE_BUTTON_WHEEL_UP)
	_add_mouse_action("map_wheel_out", MOUSE_BUTTON_WHEEL_DOWN)
	_add_mouse_action("map_drag", MOUSE_BUTTON_LEFT)
	_add_axis_action("map_pan_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis_action("map_pan_down", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis_action("map_pan_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis_action("map_pan_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis_action("map_zoom_in", JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis_action("map_zoom_out", JOY_AXIS_RIGHT_Y, 1.0)
	_add_axis_action("map_zoom_in", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_axis_action("map_zoom_out", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_button_action("map_center", JOY_BUTTON_RIGHT_STICK)
	_add_mouse_action("map_mark", MOUSE_BUTTON_RIGHT)  # a tap: a flag (or takes it away); held on a place you know: you travel there
	_add_key_action("map_mark", KEY_V)
	_add_button_action("map_mark", JOY_BUTTON_X)
	_add_key_action("map_next_mark", KEY_N)  # the next flag is your waypoint, and the chart flies to it
	_add_button_action("map_next_mark", JOY_BUTTON_Y)
	_add_key_action("map_layers", KEY_L)
	_add_button_action("map_layers", JOY_BUTTON_LEFT_STICK)
	_add_key_action("map_measure", KEY_K)  # the ruler
	_add_key_action("map_search", KEY_G)  # the search bar
	_add_key_action("crew_order", KEY_B)  # tap: the sensible order; hold: the wheel (src/view/command.gd)
	_add_key_action("time_slower", KEY_CTRL)  # at the helm: one step slower (Shift: faster)
	_add_button_action("time_slower", JOY_BUTTON_B)
	_add_key_action("quick_pause", KEY_P)  # the world stands still, no menu (src/view/hurry.gd)
	_add_key_action("pause", KEY_ESCAPE)  # the settings menu (the dialogue box catches Esc first while talking)

	# Camera look (keyboard fallback for trackpads) -- mouse is handled in player.gd
	_add_key_action("look_left", KEY_LEFT)
	_add_key_action("look_right", KEY_RIGHT)
	_add_key_action("look_up", KEY_UP)
	_add_key_action("look_down", KEY_DOWN)

	# Controller: left stick = move, right stick = look, A = jump, left stick click = sprint,
	# X = attack, B = dodge, Y = interact
	_add_axis_action("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis_action("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis_action("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis_action("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis_action("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_axis_action("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_axis_action("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis_action("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_add_button_action("jump", JOY_BUTTON_A)
	_add_button_action("sprint", JOY_BUTTON_LEFT_STICK)
	_add_button_action("interact", JOY_BUTTON_Y)
	_add_button_action("attack", JOY_BUTTON_X)
	_add_button_action("dodge", JOY_BUTTON_B)
	_add_button_action("dive", JOY_BUTTON_B)  # (no dodging in the water: B dives there)
	_add_button_action("block", JOY_BUTTON_LEFT_SHOULDER)

	_add_button_action("game_menu", JOY_BUTTON_BACK)
	_add_button_action("type_message", JOY_BUTTON_RIGHT_STICK)  # the talk button
	_add_button_action("special", JOY_BUTTON_RIGHT_SHOULDER)
	_add_button_action("trim_out", JOY_BUTTON_LEFT_SHOULDER)  # LB/RB trim while sailing (no blocking on a boat)
	_add_button_action("trim_in", JOY_BUTTON_RIGHT_SHOULDER)
	# Menus + dialogue choices: Godot's built-in ui_* actions have the D-pad but NOT (A)/(B).
	_add_button_action("ui_accept", JOY_BUTTON_A)
	_add_button_action("ui_cancel", JOY_BUTTON_B)
	_add_button_action("tab_prev", JOY_BUTTON_LEFT_SHOULDER)
	_add_button_action("tab_next", JOY_BUTTON_RIGHT_SHOULDER)
	_add_button_action("pause", JOY_BUTTON_START)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _add_key_action(action: StringName, keycode: Key) -> void:
	_ensure_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


func _add_mouse_action(action: StringName, button: MouseButton) -> void:
	_ensure_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


func _add_axis_action(action: StringName, axis: JoyAxis, value: float) -> void:
	_ensure_action(action)
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	InputMap.action_add_event(action, event)


func _add_button_action(action: StringName, button: JoyButton) -> void:
	_ensure_action(action)
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
