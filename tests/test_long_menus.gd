extends "res://tests/test_base.gd"
## 2026-12-26, developer: "fix menus with lots of options... they can't scroll and options continue to the bottom".
## A long list in the talk box keeps the option you are on in sight, whatever stands over it; arrows, clicks and keys work;
## no page of the game menu hangs out of the screen.


func run() -> void:
	var box: Node = get_first_node_in_group("dialogue_box")
	var picked := [-1]
	var many: Array = []
	for k in 60:
		many.append({"text": "Option number %d, with a few words to say what it does." % (k + 1), "call": func() -> void: picked[0] = k})
	box.menu("Line one of what stands on top\nline two\nline three\n\nNews:\n- something\n- something else", many)
	await wait(20)
	var screen: Vector2 = root.get_visible_rect().size
	var view: ScrollContainer = box._scroll
	check(box.get_global_rect().end.y <= screen.y and box.get_global_rect().position.y >= 0.0, "the box stays on the screen (%s of %s)" % [box.get_global_rect(), screen])
	check(box._page.size.y > view.size.y, "60 options don't fit (%d of %d)" % [box._page.size.y, view.size.y])
	var hidden: Array = []
	for k in 60:
		await wait(4)
		var row: Control = box._list.get_child(k)
		if box._selected != k or not view.get_global_rect().grow(2.0).encloses(row.get_global_rect()):
			hidden.append(k + 1)
		if k < 59:
			var e := InputEventAction.new()
			e.action = "weapon_next" if k % 2 else "ui_down"
			e.pressed = true
			box._unhandled_input(e)
	check(hidden.is_empty(), "every option you come to is in sight (not: %s)" % str(hidden))
	(box._list.get_child(11) as Button).pressed.emit()
	check(picked[0] == 11, "a click picks that one")
	var seven := InputEventAction.new()
	seven.action = "choice_7"
	seven.pressed = true
	box._unhandled_input(seven)
	check(picked[0] == 6, "7 picks the seventh")
	box.close()

	var pause: Node = root.get_node("Pause")
	pause.open()
	for page: String in ["journal", "bag", "character", "reputation", "prices", "combat", "system", "settings"]:
		pause._page(page)
		await wait(6)
		var out: Array = []
		for c: Control in pause.find_children("*", "Control", true, false):
			var p: Node = c.get_parent()
			while p and not p is ScrollContainer:
				p = p.get_parent()
			if p == null and c.is_visible_in_tree() and (c is Button or c is Label) and c.get_global_rect().end.y > screen.y + 1.0:
				out.append(c.name)
		check(out.is_empty(), "%s: nothing below the edge (%s)" % [page, str(out)])
	pause.close()
