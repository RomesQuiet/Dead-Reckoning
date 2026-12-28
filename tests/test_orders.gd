extends "res://tests/test_base.gd"
## Crew orders (2026-12-28, developer: "charge, defend, attack those, come with me, stand by, do something. Easy and general, and highly
## sophisticated too").

const Orders := preload("res://src/sim/orders.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _say(text: String, to := "") -> String:
	var out: Array = []
	for g: Dictionary in Orders.read(text, ["ana", "rui"], to):
		var who: String = "all" if g.who.all else ("rest" if g.who.rest else (str(g.who.count) if g.who.count != 0 else (g.who.kind if g.who.kind != "" else "+".join(g.who.names))))
		out.append(who + ":" + ">".join(g.steps.map(func(s: Dictionary) -> String: return s.do + ("/" + s.what if s.what != "" else "") + ("=" + s.name if s.name != "" else "") + ("@" + s.when if s.when != "" else ""))))
	return " | ".join(out)


func _secs(s: float, until: Callable) -> bool:
	for k in int(s * 10):
		await wait(6)
		if until.call():
			return true
	return false


func run() -> void:
	for q: Array in [["Charge!", "all:charge"], ["defend me", "all:defend"], ["Attack those!", "all:attack"], ["come with me", "all:come"], ["stand by", "all:standby"], ["do something!", "all:free"], ["fall back!", "all:back"],
			["go there and wait for my signal, then attack the strongest", "all:go>attack/strongest@signal"], ["go there, wait for my signal, then attack the strongest", "all:go>attack/strongest@signal"],
			["you two flank them, the rest stay with me", "2:surround | rest:defend"], ["two of you flank them, the rest stay with me", "2:surround | rest:defend"], ["Ana, attack the leader and Rui, protect me", "ana:attack/strongest | rui:defend"], ["Ana and Rui, stay here", "ana+rui:standby"],
			["protect Ana", "all:defend=ana"], ["charge on my signal", "all:charge@signal"], ["when I attack, surround them", "all:surround@strike"], ["if they attack, fall back", "all:back@seen"], ["scout ahead then come back to me", "all:scout>come"],
			["search the bodies and come", "all:search>come"], ["shooters hold here, everyone else charge", "guns:standby | rest:charge"], ["don't attack", "all:standby"], ["stop fighting!", "all:back"], ["take him down", "all:attack/one"], ["help him up", "all:help"],
			["how are you?", ""], ["make sure nobody sneaks up on me", ""], ["on me!", "all:come"], ["once I throw the first punch, go wild", "all:charge@strike"], ["they attacked me yesterday", ""], ["why do you fight?", ""], ["I like the sea", ""], ["can you go there?", "all:go"], ["what's your name", ""]]:
		check(_say(q[0]) == q[1], "\"%s\" = %s (%s)" % [q[0], q[1], _say(q[0])])
	check(_say("wait here", "ana") == "ana:standby", "said to one: only that one")
	check(Orders.dares({"bravery": 0.9, "loyalty": 0.8}, 40.0, 12.0, 6.0) and not Orders.dares({"bravery": 0.1, "loyalty": 0.3}, 0.0, 12.0, 3.0), "the brave go in, the timid look at the odds")
	check(Orders.parse("{\"who\":\"all\",\"steps\":[{\"do\":\"defend\",\"when\":\"now\"}]}", []).size() == 1 and Orders.parse("{\"steps\":[{\"do\":\"burn\"}]}", []).is_empty() and Orders.parse("hm", []).is_empty(), "the AI's answer is checked")

	# --- for real ---
	var errands: Node = root.get_node("Errands")
	var command: Node = errands.command
	var gen: Node = main.get_node("Generated")
	await wait(40)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.role != "trader")
	folk.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	for n: Node3D in folk.slice(0, 6):
		n.set_physics_process(true)
	check(folk.size() >= 6, "people about (%d)" % folk.size())
	var mates: Array = folk.slice(0, 3)
	var bad: Array = folk.slice(3, 5)
	for o: Node in get_nodes_in_group("npc"):
		if not o in mates and not o in bad and o.global_position.distance_to(player.global_position) < 80.0:
			o.set_physics_process(false)
	var base: Vector3 = mates[0].global_position
	player.global_position = base + Vector3(0, 0.4, 2)
	player.health.maximum = 100000
	player.health.heal_full()
	for k in 3:
		mates[k].traits.merge({"bravery": 0.9, "loyalty": 0.9, "aggression": 0.6, "greed": 0.6, "honesty": 0.4, "kindness": 0.4}, true)
		mates[k].memory.remember("saved_me", "player", 50.0)
		mates[k].power = 5.0
		mates[k].health.maximum = 400
		mates[k].health.heal_full()
		errands.sign_on(mates[k])
		mates[k].global_position = player.global_position + Vector3(1.5 * k - 1.5, 0.2, 2.0)
	await wait(30)
	check(command.hands().size() == 3, "three hear you")

	command.shout("stand by")
	await wait(30)
	player.global_position += Vector3(12, 0.3, 0)
	await wait(120)
	check(mates.all(func(n: Node3D) -> bool: return n.global_position.distance_to(player.global_position) > 7.0 and not n.following), "stand by: they stay where they are")
	command.shout("come with me")
	check(await _secs(20, func() -> bool: return mates.all(func(n: Node3D) -> bool: return n.global_position.distance_to(player.global_position) < 6.0)), "come with me: they come")

	# a plan with a sign, against two who mean harm
	for b: Node3D in bad:
		b.traits.merge({"bravery": 1.0}, true)
		b.global_position = player.global_position + Vector3(0, 0.3, -14.0 - 2.0 * bad.find(b))
		b.coins = 200.0
		b.hunts = true
		b.set_meta("refused", Time.get_ticks_msec() + 3600000)
		b.set_physics_process(false)
		b.add_to_group("enemy")
	await wait(30)
	check(command.hostile().size() == 2, "two against you (%d)" % command.hostile().size())
	command.shout("wait for my signal, then charge")
	await wait(90)
	check(command.waiting() and mates.all(func(n: Node) -> bool: return n.foe == null), "they hold until you say so")
	command.tap()
	await wait(60)
	check(mates.all(func(n: Node) -> bool: return n.foe in bad) and mates[0].foe != mates[1].foe or mates[1].foe != mates[2].foe, "the sign: at them, not all at the same one")
	for b: Node3D in bad:
		b.set_physics_process(true)
	var beaten := {}  # (in tests the senseless are up again after 4 s: each beaten once is a win)
	check(await _secs(25, func() -> bool:
		for b: Node in bad:
			if b.knocked_out:
				beaten[b] = true
		return beaten.size() == bad.size()), "they fight with their hands, and win (%s)" % [bad.map(func(b: Node) -> int: return b.health.current)])

	# the fallen
	var purse: int = player.coins
	command.shout("search the bodies")
	check(await _secs(20, func() -> bool: return player.coins > purse), "the purses are brought to you (+%d)" % (player.coins - purse))
	mates[2].knocked_out = true
	mates[2]._lie()
	command.shout("help him up")
	check(await _secs(15, func() -> bool: return not mates[2].knocked_out), "a fallen mate is helped to their feet")

	# defend, fall back, do something, and a will of their own
	command.shout("defend me")
	await wait(150)
	check(mates.slice(0, 2).all(func(n: Node3D) -> bool: return n.global_position.distance_to(player.global_position) < 4.5), "defend: close round you")
	command.shout("do something")
	await wait(30)
	check(command.plans[mates[0].id].steps[0].do == "free", "do something: their own judgement")
	mates[0].memory.remember("cheated_me", "player", -300.0)
	command.shout("charge!")
	check(command.plans[mates[0].id].steps[0].do == "free" and mates[0]._bubble.text in errands.mates.rules.no.hate, "who hates you does not obey: \"%s\"" % mates[0]._bubble.text)
	var good: Node3D = folk[5]
	good.set_physics_process(true)
	mates[1].traits.merge({"honesty": 1.0, "kindness": 1.0}, true)
	check(command._wont(mates[1], {"do": "attack", "at_whom": [good]}, mates) != "", "the honest don't fall on people who did nothing")

	# the wheel
	var e := InputEventAction.new()
	e.action = "crew_order"
	e.pressed = true
	command._input(e)
	command._process(0.3)
	check(command._open and Engine.time_scale < 1.0, "held: the wheel, and time slows")
	await process_frame
	check(command._wheel.size.x > 600.0, "...over the whole screen")
	command._pick = Vector2(100, 0)
	check(command._choice() == "defend", "to the right: defend (%s)" % command._choice())
	e = InputEventAction.new()
	e.action = "crew_order"
	e.pressed = false
	command._input(e)
	check(not command._open and Engine.time_scale == 1.0 and command.plans[mates[2].id].steps[0].do == "defend", "let go: done")

	# at sea
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	for n: Node3D in mates:
		n.global_position = boat.global_position + Vector3(2, 1, 0)
		n.following = true
	mates[0].memory.entries.clear()
	player._toggle_boat(boat)
	await wait(40)
	command.shout("charge!")
	await wait(40)
	check(errands.mates.posted("guns") >= 2, "at sea it means: to the guns (%d)" % errands.mates.posted("guns"))
	command.shout("do something")
	await wait(40)
	check(["sails", "lookout", "fish", "repairs"].any(func(p: String) -> bool: return errands.mates.posted(p) > 0), "do something: what the ship needs")
