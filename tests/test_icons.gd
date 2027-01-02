extends SceneTree
## Every weapon in data/items.json has its own picture, and every part of it is a shape that can be filled.

const Icons := preload("res://src/view/weapon_icons.gd")


func _init() -> void:
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")).items
	var pad := Control.new()
	var missing: Array = []
	var drawn := [0]
	pad.draw.connect(func() -> void:
		for id: String in items:
			var it: Dictionary = items[id]
			if str(it.get("kind", "")) in ["weapon", "gun", "thrown"]:
				if Icons.draw(pad, Vector2(40, 40), str(it.get("look", "")), Color.WHITE):
					drawn[0] += 1
				else:
					missing.append(id))
	root.add_child(pad)
	await process_frame
	await process_frame
	print("RESULT: %s drawn %d, missing %s" % ["PASS" if missing.is_empty() and drawn[0] > 0 else "FAIL", drawn[0], missing])
	quit()
