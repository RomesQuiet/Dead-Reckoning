extends "res://tests/test_base.gd"
## The map as a page of the game menu (2026-12-31): no side page, one search bar, an icon for every place you know, and the
## right button held 1.5 s on one takes you there.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var pause: Node = root.get_node("Pause")
	var errands: Node = root.get_node("Errands")
	var map: Control = get_first_node_in_group("map_screen")
	await wait(80)
	await settled()
	# you know a dock once you have stood on it (law 4)
	check(not errands.known.all().any(func(k: Dictionary) -> bool: return k.kind == "dock"), "a dock you were never on is no place you know")
	var dock: Node3D = get_nodes_in_group("dock").filter(func(d: Node3D) -> bool: return d.name == "StartDock")[0]
	var was := player.global_position
	player.global_position = (dock.get_meta("from") as Vector3).lerp(dock.get_meta("to"), 0.5) + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	await wait(70)
	check(errands.known.all().any(func(k: Dictionary) -> bool: return k.kind == "dock"), "you stood on it: now you know it")
	player.global_position = was + Vector3(0, 0.3, 0)
	await wait(60)
	pause.open("map")
	await wait(3)
	check(map.visible and map.get("panel") == null and map.get_node("Chart").size.x == map.size.x, "the chart has the whole width: no side page")
	check(map.get_node("Chart").position.y == pause.TOP, "it starts under the row of pages")
	var known: Array = map.known_places()
	check(known.size() > 0, "places you know: %d" % known.size())
	if known.is_empty():
		return
	# --- search
	map.search.focus()
	await wait(2)
	var one: Dictionary = known.filter(func(e: Dictionary) -> bool: return str(e.name).length() > 3)[0]
	map.search.box.text = str(one.name).left(4).to_lower()
	map.search.ask()
	check(map.search.rows.any(func(e: Dictionary) -> bool: return e.name == one.name), "four letters find \"%s\"" % one.name)
	check(str(map.shown.get("name", "")) != "", "the chart shows the first answer while you type")
	map.search.box.text = "zzzzqq"
	map.search.ask()
	check(map.search.rows.is_empty(), "nothing for what there isn't")
	map.search.box.text = ""
	map.search.ask()
	check(map.search.rows.size() > 0, "nothing typed: it offers what is near (%d)" % map.search.rows.size())
	map.search.shut()
	# --- the held button
	var e: Dictionary = known.filter(func(k: Dictionary) -> bool: return k.kind in ["dock", "shop", "board", "landmark", "town"])[0]
	map.view.snap(e.pos, 0.6)
	map.marks_layer._draw()
	var at: Vector2 = map.view.to_screen(e.pos)
	check(not map._spot_at(at).is_empty() and str(map._spot_at(at).known.get("id", "")) != "", "its icon can be pointed at (%s)" % e.kind)
	map.hold_on(e)
	for i in 10:
		map._holding(0.1)
	check(map.going.is_empty() and map.held_for > 0.9, "after a second you are still here")
	map.hold_off()
	map._holding(1.0)
	check(map.going.is_empty() and map.held.is_empty(), "letting go early: nothing happens")
	map.hold_on(e)
	for i in 16:
		map._holding(0.1)
	check(map.going.get("id", "") == e.id, "after 1.5 s you are on your way")
	for i in 8:
		map._holding(0.1)
	check(map.going.is_empty(), "and it ended: %s" % (map._note if map._note != "" else "there you are"))
	# (law check 2027-01-01) turning from the map keeps the world still; Tab closes whatever has the focus; the bag hides nothing; each sign
	# belongs to its own island; Load lies over the settings and Esc takes you back to them
	if pause.is_open():
		pause.close()
	pause.open("map")
	await process_frame
	pause._page("bag")
	check(paused and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "from the map to the bag: the world still stands")
	player.bag.letter = 1
	player.bag.timber = 2
	pause._page("quests")
	pause._page("bag")
	await process_frame
	check(pause.find_child("Item_letter", true, false) != null and pause.find_child("Item_timber", true, false) != null, "letters and timber are in the bag page too")
	(pause.find_child("Item_letter", true, false) as Button).grab_focus()
	var tab := InputEventAction.new()
	tab.action = "game_menu"
	tab.pressed = true
	pause._input(tab)
	check(not pause.is_open() and not paused, "Tab closes the menu from a button")
	for s: Dictionary in map.known_places():
		if s.get("island") is String and s.island != "" and map.island_no(s) >= 0 and str(map.places[map.island_no(s)].name) != s.island:
			check(false, "%s belongs to %s" % [s.name, s.island])
	check(map.places.size() > 1 and map.island_no({"island": str(map.places[1].name)}) == 1 and map.island_no({"island": "Nowhere"}) == -1, "a sign knows its island by name")
	pause.open("bag")  # with arrows or a pad something always has the focus, also after the page made its rows anew
	var down := InputEventAction.new()
	down.action = "ui_down"
	down.pressed = true
	pause._input(down)
	pause._process(0.0)
	var first: Control = pause.get_viewport().gui_get_focus_owner()
	check(first is Button, "an arrow key gives the page a focus")
	(pause.find_child("Page", true, false)).refresh()
	await process_frame
	pause._process(0.0)
	check(pause.get_viewport().gui_get_focus_owner() != null, "and keeps it when the page is made anew")
	pause.close()
	pause.open("settings")
	await process_frame
	(pause.find_child("Load", true, false) as Button).pressed.emit()
	var list: Node = root.get_child(root.get_child_count() - 1)
	check(paused and pause.is_open() and list.has_signal("cancelled"), "the list of saves lies over the settings, the world stands still")
	var esc := InputEventAction.new()
	esc.action = "pause"
	esc.pressed = true
	list._unhandled_input(esc)
	await process_frame
	check(not is_instance_valid(list) and pause.is_open() and paused, "Esc: back to the settings")
	pause.close()
	if pause.is_open():
		pause.close()
	check(not paused, "the world goes on")
