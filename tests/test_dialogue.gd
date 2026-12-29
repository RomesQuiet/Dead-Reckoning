extends "res://tests/test_base.gd"
## M1.4 dialogue v1: templates, controller/arrow choice selection, condition-driven quests.

const Dialogue := preload("res://src/sim/dialogue.gd")
const QuestRules := preload("res://src/sim/quests.gd")
const Memory := preload("res://src/sim/memory.gd")


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame


func run() -> void:
	var world: Node = root.get_node("World")
	var quests: Node = root.get_node("Quests")
	var mira: Node = main.get_node("Mira")

	# 1. Templates.
	var m := Memory.new()
	check(Dialogue.fill("Good {time_of_day}, {name}!", Dialogue.template_vars("Mira", m, 9.0, "work")) == "Good morning, Mira!", "templates fill name + time of day")
	m.remember("promised_help", "player", 20)
	check(Dialogue.template_vars("Mira", m, 19.0, "").player_feeling == "friend" and Dialogue.template_vars("Mira", m, 19.0, "").time_of_day == "evening", "feeling + evening")
	check(Dialogue.fill("Hi {nmae}", {"name": "x"}) == "Hi {nmae}", "a typo'd placeholder stays visible")

	# 2. Controller / arrows: down, down, confirm = the 3rd choice ("What's in it for me?" -> bargain).
	await remove_npcs(["Mira", "Brawler"])
	player.global_position = mira.global_position + Vector3(0, 0, 2)
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	await _press("ui_down")
	await _press("ui_down")
	check(box._selected == 2 and box._list.get_child(2).theme_type_variation == "RowOn", "arrows / D-pad move the highlight")
	await _press("ui_accept")
	check(box._node_id == "bargain", "Enter / (A) picks the highlighted choice")
	await _press("ui_up")
	check(box._selected == box._choices.size() - 1, "highlight wraps around (up from the first = last)")
	await _press("ui_down")  # back round to the first: "Deal."
	await _press("ui_accept")  # "Deal." -> promised_help +5
	check(mira.memory.has("promised_help"), "the controller choice is remembered like a key press")
	box.close()

	var accept_buttons := InputMap.action_get_events("ui_accept").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A)
	var cancel_buttons := InputMap.action_get_events("ui_cancel").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)
	check(accept_buttons.size() == 1 and cancel_buttons.size() == 1, "controller (A) confirms and (B) backs out of conversations")

	# 3. Quests, pure: start and finish from the giver's memory; reward once.
	var q := [{"id": "q", "title": "T", "text": "", "giver": "G", "start_when": {"has": ["a"]}, "done_when": {"has": ["b"]}, "reward": {"thanks": 7}}]
	var state := {}
	var g := Memory.new()
	check(QuestRules.update(q, state, {"G": g}).is_empty() and state.is_empty(), "no quest before its start condition")
	g.remember("a", "player", 1)
	check(QuestRules.update(q, state, {"G": g}) == [{"id": "q", "now": "active"}], "quest starts from memory")
	g.remember("b", "player", 1)
	check(QuestRules.update(q, state, {"G": g}) == [{"id": "q", "now": "done"}] and g.has("thanks"), "quest completes and the giver remembers the reward")
	QuestRules.update(q, state, {"G": g})
	check(g.entries.filter(func(e: Dictionary) -> bool: return e.event == "thanks").size() == 1, "reward given once")

	# 4. Quests in the world: Mira's promise (made above) started "The Brawler"; knocking him out finishes it.
	quests.check_now()
	check(quests.state.get("beat_brawler") == "active" and quests.log_text().contains("The Brawler"), "Mira's quest is active and in the quest log")
	var brawler: Node = main.get_node("Brawler")
	brawler.power = 1.0  # (a match for you: the blow does exactly what it says)
	brawler.take_hit(brawler.health.current, player.global_position, 0.0)  # the player's final blow; Mira watches
	quests.check_now()
	check(quests.state.get("beat_brawler") == "done" and mira.memory.has("kept_promise"), "beating the Brawler completes it; Mira remembers you kept your promise")
	check(not quests.log_text().contains("The Brawler"), "done quests leave the log")

	# 5. Quest state is saved.
	var saves: Node = root.get_node("SaveGame")
	saves.save_game("user://test_dialogue.json")
	quests.state.clear()
	saves.load_game("user://test_dialogue.json")
	check(quests.state.get("beat_brawler") == "done", "quest state survives save/load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_dialogue.json"))
