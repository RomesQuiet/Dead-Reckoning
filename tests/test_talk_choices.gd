extends "res://tests/test_base.gd"
## The interaction panel: always a typing box; buttons only for business and for what your history with them suggests.
## ("all", the old full list, is kept for the other tests.)
## Whatever you type can match any choice, shown or hidden (src/sim/npc_talk.gd with_choices). The real AI part is
## in test_ai_talk.gd; here the AI is faked as "starting" so the box lets you type.

const NpcTalk := preload("res://src/sim/npc_talk.gd")


func run() -> void:
	var settings: Node = root.get_node("Settings")
	var llm: Node = root.get_node("Llm")
	var gen: Node = main.get_node("Generated")
	await wait(10)
	# Pure: every choice becomes a label the AI may pick.
	var talk := {"situation": "", "events": {"hire": {"means": "m", "example": "e", "remember": {}}}}
	var t2 := NpcTalk.with_choices(talk, [{"text": "Got any work for me?", "next": "work"}, {"text": "Leave"}])
	check(t2.events.keys() == ["hire", "choice_0_got_any_work_for"] and talk.events.size() == 1, "each real choice becomes a label, a bare Leave does not (the character's own talk isn't changed)")
	check(NpcTalk.choice_index("choice_0_got_any_work_for") == 0 and NpcTalk.choice_index("choice_1_x") == 1 and NpcTalk.choice_index("hire") == -1, "a picked label maps back to its choice")
	check(preload("res://src/sim/talk_thread.gd").new(talk.merged({"persona": "x"}), "A", "", "", []).read("choice_0_got_any_work_for|").label == "none", "without the choices, that label is refused (trust boundary)")
	# The box, per setting.
	var who: Node = gen._people.filter(func(n: Node) -> bool: return not n.talk.is_empty() and root.get_node("Errands").jobs.roles.has(n.role))[0]
	who.set_physics_process(false)
	var box: Node = get_first_node_in_group("dialogue_box")
	llm.status = "starting"
	var counts := {}
	for mode: String in settings.TALK_CHOICES:
		settings.values.talk_choices = mode
		box.open(who)
		counts[mode] = box._choices.size()
		if mode == "few":
			check(box._text_box.visible, "the typing box is there from the start")
			check(not box._choices.any(func(c: Dictionary) -> bool: return c.text == "Got any work for me?" or c.get("opens", false)), "a stranger: no ready-made asks")
		check(box._all_choices.any(func(c: Dictionary) -> bool: return c.text == "Got any work for me?"), "%s: asking for work is still possible (typed)" % mode)
		box.close()
	check(counts.few < counts.all, "few shows fewer choices than all (%d vs %d): the always-there asks are left to your own words" % [counts.few, counts.all])
	llm.status = "off"
	settings.values.talk_choices = "few"
	who.memory.remember("helped_me", "player", 25.0)
	box.open(who)
	check(box._choices.any(func(c: Dictionary) -> bool: return c.text == "Got any work for me?"), "after you helped them, work is suggested")
	check(box._text_box.visible, "with the AI off you can still type (plain requests need none)")
	box.say("any work for me?")
	await wait(5)
	check(box.is_open() and box.modulate.a == 0.0 or box.modulate.a == 1.0, "typed: they answer")
	if not box.is_open():
		box.open(who)
	box.say("qwerty zzz")
	await wait(2)
	check(box.is_open() and box.modulate.a == 0.0, "you speak: the panel steps aside while they answer")
	await create_timer(8.0, true, false, true).timeout
	check(box.is_open() and box.modulate.a > 0.9 and box._text_box.visible, "and comes back, to click or type again")
	box.close()
