extends "res://tests/test_base.gd"
## The line pool: lines fit the person, and nobody repeats what was just said.

const Chatter := preload("res://src/sim/chatter.gd")
const Data := preload("res://src/sim/data.gd")


func _translated() -> void:
	var pt: Dictionary = load("res://src/sim/data.gd").load_json("res://data/text/pt_PT.json")
	var missing: Array = []
	var all: Dictionary = load("res://src/view/talk.gd").lines()
	for kind: String in all:
		if kind != "_about":
			for l in all[kind]:
				var text: String = l if l is String else l.t
				if not pt.has(text):
					missing.append(text)
	check(missing.is_empty(), "every spoken line has Portuguese %s" % [missing.slice(0, 5)])


func run() -> void:
	_translated()
	var lines: Dictionary = Data.load_json("res://data/lines.json")
	var fisher := {"role": "fisher", "traits": {"kindness": 0.9}, "time": "morning", "weather": "rain"}
	check(not Chatter.fits({"t": "x", "role": "trader"}, fisher) and Chatter.fits({"t": "x", "role": "fisher"}, fisher), "a job line only fits that job")
	check(Chatter.fits({"t": "x", "trait": "kindness"}, fisher) and not Chatter.fits({"t": "x", "low": "kindness"}, fisher), "kind people get kind lines, not curt ones")
	check(not Chatter.fits({"t": "x", "weather": "clear"}, fisher), "no talk of clear skies in the rain")

	var recent: Array = []
	var heard := {}
	for i in 13:
		heard[Chatter.pick(lines.again, fisher, randf(), recent)] = true
	check(heard.size() == 13, "13 greetings in a row, all different (%d)" % heard.size())

	var two := ["a", "b"]
	recent = []
	var first := Chatter.pick(two, fisher, 0.0, recent)
	var second := Chatter.pick(two, fisher, 0.0, recent)
	check(first != second and Chatter.pick(two, fisher, 0.0, recent) == first, "when all were heard, the oldest comes back")

	for kind: String in lines:
		if kind == "_about" or kind.begins_with("job_"):
			continue
		check(Chatter.pick(lines[kind], {"role": "none", "traits": {}, "time": "night", "weather": "clear"}, 0.5, []) != "", "everyone has something for %s" % kind)

	var mira: Node = main.get_node("Mira")
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = mira.global_position + Vector3(0, 0, 2.5)
	box.open(mira)
	check(mira._bubble.visible and mira._bubble.text != "" and box.last_line == mira._bubble.text, "what she says floats over her head: \"%s\"" % mira._bubble.text)
	check(not box.get_node("Box/Label").text.contains(mira._bubble.text), "and is not in your box")
	box.close()
	mira._start_talk()
	check(not box.is_open() and mira._bubble.visible, "someone walking up speaks; only you open the box")
	box.open(mira)
	preload("res://src/view/talk.gd").say_menu(box, mira)
	box.choose(0)
	check(not box.is_open() and mira.memory.has("complimented") and mira._bubble.text != "", "a compliment: she answers over her head and remembers it")
