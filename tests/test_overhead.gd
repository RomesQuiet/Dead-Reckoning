extends "res://tests/test_base.gd"
## 2026-12-29: words over heads are drawn flat on the screen; two plates never cross, and no camera draws the old ones.

const Overhead := preload("res://src/view/overhead.gd")


func run() -> void:
	var rects := [Rect2(100, 100, 80, 30), Rect2(120, 110, 80, 30), Rect2(90, 90, 80, 30), Rect2(600, 100, 80, 30)]
	var out: Array = Overhead.place(rects)
	var crossed := 0
	for i in out.size():
		for j in i:
			crossed += int((out[i] as Rect2).intersects(out[j]))
	check(crossed == 0 and out[0] == rects[0] and out[3] == rects[3], "plates are moved apart, the nearest stays: %s" % str(out))
	var foot: PackedVector2Array = Overhead.tail(Rect2(100, 100, 200, 40), Vector2(220, 170))
	check(foot.size() == 3 and foot[2].is_equal_approx(Vector2(220, 170)) and foot[0].y == 140.0, "a balloon's tail runs from the plate to the speaker: %s" % str(foot))
	check(Overhead.tail(Rect2(100, 100, 200, 40), Vector2(220, 120)).is_empty(), "none when they are not under it")
	var blocks: Array = []
	for kind: String in ["chatter", "name", "chatter", "you", "chatter", "ship", "ship", "ship"]:
		blocks.append({"kind": kind})
	var kept: Array = Overhead.pick(blocks).map(func(b: Dictionary) -> String: return b.kind)
	check(kept == ["you", "chatter", "name", "chatter", "ship", "ship"], "what is said to you comes first; of the rest only a few: %s" % str(kept))
	var save: Node = root.get_node("SaveGame")
	save.popups.clear()
	save.announce("WANTED", "news")
	save.hint("Hint", "a hint")
	await wait(30)
	var shown: Node = main.get_node("HUD").get_children().filter(func(c: Node) -> bool: return c.get_script() == preload("res://src/view/notices.gd"))[0]
	check(get_first_node_in_group("hud").popup.text.begins_with("WANTED") and shown.tip.text.begins_with("HINT"), "news in the banner, the hint in its own card: %s / %s" % [shown.banner.text, shown.tip.text])
	var drawn := get_nodes_in_group("overhead").filter(func(l: Node) -> bool: return (l as Label3D).layers != 0)
	check(not get_nodes_in_group("overhead").is_empty() and drawn.is_empty(), "every word over a head is left to the flat drawing")
	var hud: Node = main.get_node("HUD")
	var at: Array = hud.get_children().filter(func(c: Node) -> bool: return c.get_script() == Overhead)
	check(at.size() == 1 and at[0].get_index() > get_first_node_in_group("hud").frame.get_index(), "which lies over the marks on screen")
