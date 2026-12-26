extends "res://tests/test_base.gd"
## The character maker (2026-12-25): every choice changes the look, it goes to the player, the save and back, a broken
## save never breaks the game, and both ways in (new world, game menu) work.

const Looks := preload("res://src/view/people/looks.gd")


func _find(from: Node, n: String) -> Node:
	return from.find_child(n, true, false)


func run() -> void:
	var Screen: GDScript = load("res://src/view/menu/looks_screen.gd")  # (load: it needs the autoloads)
	# --- there and back through the save file's own format
	var look := Looks.anybody(5, true)
	var text := JSON.stringify(Looks.to_save(look))
	var back := Looks.from_save(JSON.parse_string(text))
	check(JSON.stringify(Looks.to_save(back)) == text, "a look saved and loaded is the same look")
	var wild := Looks.from_save({"tall": 9.0, "skin": "no", "hair_tone": 7, "shape": {"female": true, "hair": "mohawk", "beard": "beard_long", "brow": 99, "sliders": {"nose_long": 55.0, "evil": 1.0, "jaw_wide": "x"}, "wears": [{"piece": "tricorn", "dye": "nonsense"}, {"piece": "crown"}, 5, {"piece": "bicorne"}]}})
	check(wild.tall <= 1.12 and wild.shape.hair == "" and wild.shape.beard == "" and wild.shape.brow <= 12 and wild.shape.sliders.nose_long == 1.0 and not wild.shape.sliders.has("evil"), "nonsense in a save is put right")
	check(not Looks.piece_at(wild, "legs").is_empty() and not Looks.piece_at(wild, "top").is_empty() and Looks.piece_at(wild, "hat").piece == "tricorn" and wild.shape.wears.size() == 3, "one hat at a time, no unknown clothes, and nobody goes naked (%d pieces)" % wild.shape.wears.size())
	check(Looks.from_save(null).shape == Looks.yours().shape, "no look in an old save: the usual newcomer")

	# --- the screen
	var screen: Control = Screen.new()
	root.add_child(screen)
	screen.open(Looks.yours(), "Done")
	await process_frame
	var tabs: Array = Screen.TABS.map(func(t: Array) -> String: return t[0])
	for t: String in tabs:
		screen.show_tab(t)
		check(screen._rows.get_child_count() > 3, "the %s page has its choices (%d)" % [t, screen._rows.get_child_count()])
	screen.show_tab("body")
	_find(screen, "Part_strong").value = 0.8
	check(is_equal_approx(screen.look.shape.sliders.strong, 0.8), "a slider changes the body")
	_find(screen, "Sex").item_selected.emit(1)
	check(screen.look.shape.female and screen.look.shape.beard == "" and int(screen.look.skin.x) >= 9, "a woman: no beard, her own skin")
	screen.show_tab("face")
	for g: String in Looks.FACE_GROUPS:
		screen.group = g
		screen.show_tab("face")
		for s: Array in Looks.FACE_GROUPS[g]:
			check(_find(screen, "Part_" + s[0]) != null, "face: %s, %s" % [g, s[1]])
	screen.show_tab("clothes")
	var hats: Array = Looks.pieces_for("hat", true)
	_find(screen, "Piece_hat").item_selected.emit(hats.find("tricorn"))
	await process_frame
	check(Looks.piece_at(screen.look, "hat").get("piece", "") == "tricorn", "a hat put on")
	_find(screen, "Piece_hat").item_selected.emit(0)
	await process_frame
	check(Looks.piece_at(screen.look, "hat").is_empty(), "and taken off")
	var before := JSON.stringify(screen.look)
	screen.surprise()
	check(JSON.stringify(screen.look) != before and screen.look.shape.female, "surprise me: somebody else")
	# every name on the screen has words, every slider is one the body knows
	var words := true
	for place: String in Looks.PLACES:
		words = words and Looks.PLACE_NAMES.has(place) and Looks.PLACES[place].all(func(p: String) -> bool: return Looks.PIECE_NAMES.has(p))
	check(words and Looks.HAIRS.all(func(h: String) -> bool: return Looks.HAIR_NAMES.has(h)) and Looks.BEARDS.all(func(b: String) -> bool: return Looks.BEARD_NAMES.has(b)), "everything has a name")
	var got := [{}]
	screen.done.connect(func(l: Dictionary) -> void: got[0] = l)
	_find(screen, "Done").pressed.emit()
	check(not got[0].is_empty(), "Done hands the look over")
	screen.queue_free()

	# --- on you, through the game menu, and through a save
	var pause := root.get_node("Pause")
	pause.open()
	pause._page("character")
	_find(pause, "ChangeLooks").pressed.emit()
	var s2: Control = _find(pause, "Screen")
	check(s2 != null and s2.look.shape == player.appearance.shape, "the game menu opens it on you as you are")
	s2.look.tall = 1.08
	Looks.put_on(s2.look, "coat", "coat")
	s2.done.emit(s2.look)
	check(is_equal_approx(player.appearance.tall, 1.08) and not Looks.piece_at(player.appearance, "coat").is_empty() and pause._screen == "", "and you wear it")
	pause.close()
	var kept: Dictionary = JSON.parse_string(JSON.stringify(player.save_state()))
	player.change_appearance(Looks.yours())
	player.load_state(kept)
	check(is_equal_approx(player.appearance.tall, 1.08) and not Looks.piece_at(player.appearance, "coat").is_empty(), "saved and loaded with you")
	# --- before a new world
	var menu: Control = load("res://src/view/menu/main_menu.tscn").instantiate()
	root.add_child(menu)
	menu._show_new_world()
	_find(menu, "ChooseLooks").pressed.emit()
	var s3: Control = _find(menu, "Screen")
	s3.look.tall = 0.93
	s3.done.emit(s3.look)
	check(is_equal_approx(menu._look.tall, 0.93) and _find(menu, "PlayerName") != null, "the new world page keeps the look you made")
	menu.queue_free()
