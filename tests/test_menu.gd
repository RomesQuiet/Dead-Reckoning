extends "res://tests/test_base.gd"
## M1.9 polish: PT-PT/EN texts, settings (saved + applied), pause menu, main menu, HUD bars.

const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var settings: Node = root.get_node("Settings")
	var pause: Node = root.get_node("Pause")
	var llm: Node = root.get_node("Llm")
	settings.path = "user://test_settings.json"  # never touch the player's real settings file

	# 1. Translations: missing ones are only LISTED (all languages get translated together, later);
	#    a translation that exists must keep every placeholder.
	var pt := Data.load_json("res://data/text/pt_PT.json")
	var missing := []
	var keys := {}
	var rx := RegEx.create_from_string("tr\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	for dir in ["res://src/view", "res://src/view/menu", "res://src/view/npcs", "res://src/view/boat", "res://src/view/player"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				for m in rx.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
					keys[m.get_string(1).c_unescape()] = true
	for k: String in keys:
		if not pt.has(k):
			missing.append(k)
	if not missing.is_empty():
		print("NOTE  %d texts have no PT-PT translation yet (translated later): %s" % [missing.size(), str(missing)])
	var lines := []
	for file in ["mira", "rook", "tess"]:
		var d := Data.load_json("res://data/dialogue/%s.json" % file)
		for n: Dictionary in d.nodes.values():
			lines.append(n.text)
			for c: Dictionary in n.get("choices", []):
				lines.append(c.text)
	for q in ["beat_brawler", "rooks_respect"]:
		var qd := Data.load_json("res://data/quests/%s.json" % q)
		lines += [qd.title, qd.text]
	var untranslated := lines.filter(func(l: String) -> bool: return not pt.has(l))
	if not untranslated.is_empty():
		print("NOTE  %d dialogue/quest lines have no PT-PT translation yet" % untranslated.size())
	var ph := RegEx.create_from_string("%[+]?[a-z.0-9]*[sdf]|\\{[a-z_]+\\}")
	var bad := []
	for k: String in pt:
		if k.begins_with("_") or k == "CONTROLS_TEXT":
			continue
		var a := ph.search_all(k).map(func(m: RegExMatch) -> String: return m.get_string())
		var b := ph.search_all(pt[k]).map(func(m: RegExMatch) -> String: return m.get_string())
		a.sort()
		b.sort()
		if a != b:
			bad.append(k)
	check(bad.is_empty(), "translations keep every %%s / {name} placeholder %s" % str(bad))

	# 2. Switching language changes what the player sees, including character lines.
	settings.values.language = "pt_PT"
	settings.apply()
	check(TranslationServer.translate("Saved") == "Guardado", "Portuguese: 'Saved' -> 'Guardado'")
	await remove_npcs(["Mira"])
	var mira: Node = main.get_node("Mira")
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(mira)
	check(box.last_line.contains("Aquele brutamontes roxo"), "Mira speaks Portuguese")
	box.close()
	settings.values.language = "en"
	settings.apply()
	check(TranslationServer.translate("Saved") == "Saved", "back to English")

	# 3. Settings save, load (with validation) and apply.
	settings.set_value("mouse_sensitivity", 0.006)
	check(absf(player.mouse_sensitivity - 0.006) < 0.0001, "mouse sensitivity applies to the player at once")
	settings.values.mouse_sensitivity = 0.003
	settings.load_file()
	check(absf(settings.values.mouse_sensitivity - 0.006) < 0.0001, "settings are saved and loaded back")
	var f := FileAccess.open(settings.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"language": "klingon", "volume": 7.0, "ai_quality": "ultra"}))
	f.close()
	settings.load_file()
	check(settings.values.language == "en" and settings.values.volume == 1.0 and settings.values.ai_quality == "auto", "a broken settings file falls back to safe values")
	f = FileAccess.open(settings.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"fps_limit": "60", "shadows": "maximum", "view_distance": 3}))
	f.close()
	settings.load_file()
	check(settings.values.fps_limit == "60" and settings.values.shadows == "high" and settings.values.view_distance == "normal", "graphics settings load; unknown values fall back to the defaults")
	settings.apply()
	check(Engine.max_fps == 60, "the frame rate limit applies at once (%d)" % Engine.max_fps)
	settings.set_value("shadows", "off")
	var sun: DirectionalLight3D = main.get_node("Sun")
	check(not sun.shadow_enabled, "Shadows off turns the sun's shadows off")
	settings.set_value("shadows", "low")
	check(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, settings.SHADOWS.low), "Shadows low: on, shorter reach")
	settings.set_value("people_distance", "near")
	check(settings.people_distance() < settings.PEOPLE_DISTANCES.normal, "People drawn within: near is closer than normal")
	var rows := VBoxContainer.new()
	root.add_child(rows)
	load("res://src/view/menu/menu_ui.gd").settings_rows(rows, func(s: String) -> String: return s, "graphics")
	var preset: OptionButton = rows.find_child("preset", true, false)
	var shade: OptionButton = rows.find_child("shadows", true, false)
	preset.item_selected.emit(settings.PRESET_NAMES.find("low"))
	var followed: bool = shade.selected == settings.SHADOWS.keys().find("low")
	shade.item_selected.emit(settings.SHADOWS.keys().find("ultra"))
	check(followed and preset.selected == settings.PRESET_NAMES.find("custom"), "the rows follow the preset at once, and a row changed by hand shows Custom")
	rows.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	settings.reset_to_defaults()
	check(Engine.max_fps == 0 and sun.shadow_enabled, "defaults: no frame cap, shadows on")

	# 4. AI talk 'off' in Settings really turns it off.
	settings.values.ai_quality = "off"
	llm.stop()
	llm.start()
	check(llm.status.begins_with("failed: turned off"), "AI talk 'off' setting stops the AI (%s)" % llm.status)
	settings.values.ai_quality = "auto"
	llm.status = "off"

	# 5. Pause menu: Esc pauses and frees the mouse; not while talking.
	_press(pause, "pause")
	check(paused and pause.is_open() and pause._screen == "settings" and pause._root.find_child("Resume", true, false) != null, "Esc opens the settings menu and pauses the world")
	pause._group = "interface"
	pause._page("settings")
	check(pause._root.find_child("language", true, false) != null, "settings are reachable from the pause menu (Interface)")
	check(pause._root.find_child("volume", true, false) == null, "...and split in categories (Audio is another page)")
	pause._group = "graphics"
	pause._page("settings")
	check(pause._root.find_child("view_distance", true, false) != null and pause._root.find_child("fps_limit", true, false) != null, "Graphics page: view distance, frame rate limit...")
	check(pause._root.find_child("crowds", true, false) != null and pause._root.find_child("simulation_depth", true, false) == null, "people in the streets is one of the graphics rows, simulation depth is gone")
	check(settings.WATER[0] == "off" and settings.SHADOWS.keys()[-1] == "ultra", "choices stand from least to most")
	# Tab opens the game menu; the settings are not a page of it.
	check(pause._root.find_child("Tab_quests", true, false) == null, "the settings menu has no game pages")
	_press(pause, "pause")
	check(not pause.is_open() and not paused, "Esc again closes it")
	_press(pause, "game_menu")
	check(pause.is_open() and paused and pause._screen == "" and pause._tab == "map" and get_first_node_in_group("map_screen").visible, "Tab opens the game menu, on the map the first time")
	for id: String in ["map", "quests", "bag", "character", "crew", "prices", "fame"]:
		pause._page(id)
		var tab: Button = pause._root.find_child("Tab_" + id, true, false)
		check(tab != null and tab.theme_type_variation == "TabActive", "game menu page %s opens with its tab lit" % id)
	check(not get_first_node_in_group("map_screen").visible, "the map goes when another page comes")
	check(pause._root.find_child("Tab_combat", true, false) == null and pause._root.find_child("Tab_system", true, false) == null, "no combat page, no system page")
	pause._page("bag")
	_press(pause, "tab_next")
	check(pause._tab == "character", "E turns to the next page (Bag -> Character)")
	for part: Array in [["choice_1", "Part_loadout"], ["choice_2", "Part_skills"], ["choice_3", "Part_you"]]:
		_press(pause, part[0])
		check(pause._root.find_child(part[1], true, false).theme_type_variation == "TabActive", "%s: %s" % part)
	pause._page("map")
	_press(pause, "tab_prev")
	check(pause._tab == "fame", "Q turns back, and it goes round (Map -> Fame)")
	_press(pause, "game_menu")
	check(not pause.is_open(), "Tab closes it")
	_press(pause, "map")
	check(pause.is_open() and pause._tab == "map", "M opens it on the map")
	pause.close()
	_press(pause, "inventory")
	check(pause.is_open() and pause._tab == "bag", "I opens it on the bag")
	var food_id := ""
	for id: String in root.get_node("Errands").items.items:
		if root.get_node("Errands").items.items[id].get("kind") == "food":
			food_id = id
			break
	player.bag = {food_id: 1}
	player.health.current = 10
	pause._page("bag")
	var use: Button = pause._root.find_child("Use_" + food_id, true, false)
	use.pressed.emit()
	check(player.health.current > 10 and player.bag.is_empty(), "the Bag page uses food: it heals and the item goes (HP 10 -> %d)" % player.health.current)
	player.health.current = player.health.maximum
	pause.close()
	check(not paused and not pause.is_open(), "resume unpauses")
	box.open(mira)
	_press(pause, "pause")
	_press(pause, "game_menu")
	check(not pause.is_open(), "Esc or Tab during a conversation doesn't open the pause menu")
	box.close()

	# 6. Main menu builds, and New game resets the world.
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://src/view/menu/main_menu.tscn", "the game starts on the main menu")
	var menu: Node = load("res://src/view/menu/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	var texts := []
	for b in menu.find_children("*", "Button", true, false):
		texts.append(b.text)
	check("New game" in texts and "Settings" in texts and "Quit" in texts, "main menu has New game / Settings / Quit %s" % str(texts))
	menu._show_settings()
	menu._settings.queue_free()
	menu._show_new_world()
	check(menu._settings.find_child("PlayerName", true, false) != null and menu._settings.find_child("crowds", true, false) == null, "New game only asks who you are")
	menu.queue_free()
	# An old save's own settings (depth, crowds) are ignored: they are yours now.
	var saves: Node = root.get_node("SaveGame")
	settings.values.crowds = "few"
	saves.save_game(saves.quick_slot())
	settings.values.crowds = "normal"
	saves.load_game(saves.quick_slot())
	check(settings.values.crowds == "normal", "loading a save leaves your settings alone")
	root.get_node("World").clock.minutes = 99999.0
	root.get_node("SaveGame").new_game()
	check(root.get_node("World").clock.text() == "Day 1  09:00", "New game starts a fresh day 1")

	# 7. HUD bars follow health.
	player.health.current = 40
	await process_frame
	var hud: Node = get_first_node_in_group("hud")
	await process_frame
	check(hud.frame.hp_value == 40 and not hud.frame.breath_visible, "HUD health bar shows 40 (breath bar hidden on land)")


func _press(to: Node, action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	to._unhandled_input(e)
