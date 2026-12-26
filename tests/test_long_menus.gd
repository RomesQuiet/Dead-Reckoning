extends "res://tests/test_base.gd"
## 2026-12-26, developer: "fix menus with lots of options... they can't scroll and options continue to the bottom".
## A long list in the talk box keeps the option you are on in sight, whatever stands over it; the wheel and keys 1-9 work;
## no page of the game menu hangs out of the screen.


func run() -> void:
	var box: Node = get_first_node_in_group("dialogue_box")
	var label: RichTextLabel = box.get_node("Box/Label")
	var picked := [-1]
	var many: Array = []
	for k in 60:
		many.append({"text": "Option number %d, with a few words to say what it does." % (k + 1), "call": func() -> void: picked[0] = k})
	box.menu("Line one of what stands on top\nline two\nline three\n\nNews:\n- something\n- something else", many)
	await wait(20)
	var screen: Vector2 = root.get_visible_rect().size
	check(box.get_global_rect().end.y <= screen.y and box.get_global_rect().position.y >= 0.0, "the box stays on the screen (%s of %s)" % [box.get_global_rect(), screen])
	check(label.get_content_height() > label.size.y, "60 options don't fit (%d of %d)" % [label.get_content_height(), label.size.y])
	var hidden: Array = []
	for k in 60:
		await wait(4)
		var y: float = label.get_paragraph_offset(box._head_lines + k) - label.get_v_scroll_bar().value
		if box._selected != k or y < -2.0 or y > label.size.y - 20.0:
			hidden.append(k + 1)
		if k < 59:
			var e := InputEventAction.new()
			e.action = "weapon_next" if k % 2 else "ui_down"  # (the mouse wheel, or an arrow)
			e.pressed = true
			box._unhandled_input(e)
	check(hidden.is_empty(), "every option you come to is in sight (not: %s)" % str(hidden))
	var seven := InputEventAction.new()
	seven.action = "choice_7"
	seven.pressed = true
	box._unhandled_input(seven)
	check(picked[0] == 6, "7 picks the seventh")
	box.close()

	var pause: Node = root.get_node("Pause")
	pause.open()
	for page: String in ["journal", "bag", "character", "fame", "prices", "combat", "system", "settings"]:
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
