extends "res://tests/test_base.gd"
## 2026-12-26: the guided start in the real game (src/view/guide.gd): what to do next, the first fight's coaching, the
## sailing lesson with the teacher aboard, the letter afterwards; and the board's mail runs (quest_world.gd).

const Lesson := preload("res://src/sim/sailing_lesson.gd")
const QuestWorld := preload("res://src/view/quest_world.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


## Sail her with the wind `angle` degrees off (side -1 / 1), sail trimmed, until the lesson moves on.
func _sail(boat: Node3D, guide: Node, angle: float, side: float) -> String:
	var was: String = player.guide.get("lesson", "")
	var world: Node = root.get_node("World")
	for k in 60:
		var w: float = atan2(world.wind.y, world.wind.x) + deg_to_rad(angle) * side
		boat.rotation.y = atan2(-cos(w), -sin(w))
		boat.trim = load("res://src/sim/sailing.gd").ideal_trim(angle)
		boat._yaw_rate = 0.0
		await wait(10)
		if player.guide.get("lesson", "") != was:
			break
	return player.guide.get("lesson", "")


func run() -> void:
	# 1. The rules of the lesson
	var f := {"aboard": true, "helm": true, "speed": 6.0, "angle": 90.0, "trim": 0.6, "best": 0.6, "side": 1.0}
	check(Lesson.doing("beam", f) and Lesson.doing("trim", f) and Lesson.cue("beam", f).good and Lesson.cue("trim", f).good, "wind on the beam, sail trimmed")
	f.angle = 130.0
	f.best = 0.87
	check(not Lesson.doing("beat", f) and Lesson.cue("beat", f).text.contains("{trim_in}"), "close to the wind with a slack sail is not it, and you are told why (%s)" % Lesson.cue("beat", f).text)
	f.trim = 0.85
	check(Lesson.doing("beat", f) and Lesson.cue("beat", f).good, "beside the red, sail set: that is it")
	# The big line never lies: turning the way it says brings the bow nearer to where it should be
	for side: float in [-1.0, 1.0]:
		for deg: float in [20.0, 175.0]:
			var wind := Vector2.RIGHT
			var head := deg_to_rad(deg) * side
			var fwd := Vector2.from_angle(head)
			var text: String = Lesson.cue("beam", {"aboard": true, "helm": true, "angle": deg, "side": signf(fwd.cross(wind)), "speed": 5.0}).text
			var after := Vector2.from_angle(head + (-0.1 if text.contains("left") else 0.1))  # (y points down: left is a smaller angle)
			var Sail := load("res://src/sim/sailing.gd")
			check(absf(Sail.wind_angle(after, wind) - 90.0) < absf(Sail.wind_angle(fwd, wind) - 90.0), "wind %d degrees off, side %d: %s" % [deg, side, text])

	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var guide: Node = errands.guide
	var boat: Node3D = main.get_node("Boat")
	var world: Node = root.get_node("World")
	await wait(30)
	await settled()
	var m: Node3D = gen.get_node("StartMentor")
	var brute: Node3D = gen.get_node("StartBrute")

	# 2. One thing at a time
	check(guide.now().title == "Find your feet" and guide.markers().size() == 1 and guide.markers()[0].pos.distance_to(m.global_position) < 1.0, "first: walk to whoever saw you, marked")
	m.talked()
	m.memory.remember("promised_help", "player", 10.0)
	check(guide.now().title.contains("fists") or guide.now().title == "Practice", "first the town: practice with the teacher (tests/test_first_day.gd has it all)")
	brute.set_physics_process(false)
	brute.global_position = Vector3(400, 0, 400)
	player.guide.town = 99
	m.memory.remember("brute_dealt", "player", 5.0)
	m.memory.remember("town_done", "player", 1.0)
	check(guide.now().title == "Learn to sail" and guide.markers()[0].name == "Your boat", "the town behind you: they'll teach you to sail")
	var node: String = load("res://src/sim/dialogue.gd").start_node(m.dialogue, m.memory)
	var asks: Array = load("res://src/sim/dialogue.gd").choices(m.dialogue, node, m.memory).map(func(c: Dictionary) -> String: return c.text)
	check("Teach me to sail." in asks and "I can sail well enough." in asks, "they offer it (%s)" % node)

	# 3. The whole lesson, sailed
	m.memory.remember("wants_sailing", "player", 3.0)
	await wait(45)
	check(player.guide.get("lesson") == "board" and guide.markers()[0].pos.distance_to(boat.global_position) < 1.0, "it begins at the boat, marked")
	world.wind_locked = true
	world.wind = Vector2(0.0, 0.7)
	boat.global_position = Vector3(0, boat.global_position.y, 3500)  # open water
	player.global_position = boat.global_position + Vector3(1.5, 1, 0)
	player._toggle_boat()
	await wait(10)
	check(player._boat == boat and player.guide.get("lesson") == "off", "aboard")
	await wait(5)
	check(m.global_position.distance_to(player.global_position) < 4.0 and m.has_meta("on_ship") and m._model.is_visible_in_tree(), "the teacher stands beside you (%.1f m)" % m.global_position.distance_to(player.global_position))
	Input.action_press("move_forward")
	var seen: Array = []
	for leg: Array in [[90.0, 1.0], [90.0, 1.0], [90.0, 1.0], [128.0, 1.0]]:
		seen.append(await _sail(boat, guide, leg[0], leg[1]))
	Input.action_release("move_forward")
	check(seen == ["beam", "trim", "beat", "home"], "set off, wind from the side, sail, beside the red, home (%s)" % ", ".join(seen))
	var dock: Node3D = get_nodes_in_group("dock").filter(func(d: Node3D) -> bool: return d.name == "StartDock")[0]  # (home: out here another island's dock may be nearer)
	var end: Vector3 = dock.get_meta("to")
	boat.global_position = Vector3(end.x + 4.0, boat.global_position.y, end.z)
	boat._speed = 0.0
	await wait(5)
	var xp0: int = player.xp
	player._toggle_boat()
	await wait(20)
	check(not player.guide.has("lesson") and player.guide.get("sails") == true and player.xp > xp0, "moored: you can sail")
	check(not m.has_meta("on_ship") and m.global_position.distance_to(player.global_position) < 80.0, "and they step ashore")
	check(player.chains.has(m.id) and player.asks.has("chain_" + m.id) and player.asks["chain_" + m.id].kind == "letter" and int(player.bag.get("letter", 0)) == 1 and QuestWorld._person(self, player.asks["chain_" + m.id].target).island == player.asks["chain_" + m.id].island, "a letter to carry (%s, %s)" % [player.chains[m.id].title, str(player.asks.get("chain_" + m.id, {})).left(160)])
	# 3b. Then the chart, the next island, and the end of the guide
	var isl0: Dictionary = guide.next_island()
	check(guide.now().title == "Set a course" and guide.now().text.contains(isl0.name), "then: set a course for %s (%s)" % [isl0.name, guide.now().get("title", "-")])
	player.marks = [[isl0.pos[0], isl0.pos[1]]]
	player.waypoint = 0
	check(guide.now().title == "The next island", "course set: sail there")
	player.guide.erase("guns")
	var aft: Vector3 = boat.global_position
	boat.global_position = Vector3(0, aft.y, 3500)
	boat.moored = false
	player.global_position = boat.global_position + Vector3(1.5, 1, 0)
	player._toggle_boat(boat)
	check(guide.now().title == "Your cannons", "on the way out: how to fire a cannon")
	root.get_node("Naval").gun_fire(player, boat.deck.guns[0], boat.global_position + Vector3(40, 0, 0))
	check(guide.now().title != "Your cannons", "fired: on you go")
	player._toggle_boat(boat)
	boat.global_position = aft
	player.global_position = m.global_position + Vector3(2, 0.5, 0)
	var here: String = gen.island_near(player.global_position)
	var kept: Dictionary = player.asks.duplicate(true)
	player.asks.clear()
	errands.notices(here)
	var box: Node = get_first_node_in_group("dialogue_box")
	var offers: Array = box._choices.map(func(c: Dictionary) -> String: return str(c.text))
	check(offers.any(func(t: String) -> bool: return t.begins_with("Parcel")), "a board is never empty (%s)" % ", ".join(offers.map(func(t: String) -> String: return t.left(26))))
	box.close()
	var parcel: Dictionary = QuestWorld.board_jobs(errands, here).filter(func(j: Dictionary) -> bool: return j.kind == "parcel")[0]
	QuestWorld.take_job(errands, parcel)
	errands.log.tick()  # (once a second in the game: whom you look for from now on)
	check(QuestWorld.markers(player).any(func(k: Dictionary) -> bool: return k.name == parcel.target_name), "where to take it is marked")
	var whom: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.id == parcel.target)[0]
	var c1: int = player.coins
	player.global_position = whom.global_position + Vector3(1.2, 0.2, 0)
	QuestWorld.tick(errands, player)
	check(player.asks.has(parcel.giver), "standing beside somebody delivers nothing")
	whom.talked()
	whom.visible = true
	errands.Hand.deliver(errands, parcel.giver, whom)
	check(player.coins == c1 + int(parcel.pay) and whom._bubble_left > 0.0 and whom.memory.opinion_of("player") > 0.0, "handed over: paid, thanked (\"%s\") and remembered" % whom._bubble.text)
	player.asks = kept
	world.visited.append(str(isl0.get("id", isl0.name)))
	guide._watch(player)
	check(player.guide.get("over") == true and guide.now().is_empty() and guide.markers().is_empty(), "there: the guide is over, for good")

	# 4. Saved: done is done, a lesson in progress is not left hanging
	var state: Dictionary = player.save_state()
	player.guide = {}
	player.load_state(state)
	check(player.guide.get("sails") == true and player.guide.get("over") == true and not player.guide.has("lesson"), "saved")

	# 5. The mail: against the clock, under sail
	var isl: String = gen.world.islands[1].name
	var jobs: Array = QuestWorld.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "mail")
	check(jobs.size() == 1 and jobs[0].island != isl and jobs[0].pay >= 500 and jobs[0].hours >= 1.0, "a mail run on the board (%s, %d coins, %.1f h)" % [jobs[0].target_name if not jobs.is_empty() else "-", jobs[0].pay if not jobs.is_empty() else 0, jobs[0].hours if not jobs.is_empty() else 0.0])
	if not jobs.is_empty():
		QuestWorld.take_job(errands, jobs[0])
		var to: Dictionary = gen.world.islands.filter(func(i: Dictionary) -> bool: return i.name == jobs[0].island)[0]
		player.global_position = Vector3(to.pos[0], 60, to.pos[1])
		player.set_physics_process(false)
		QuestWorld.tick(errands, player)
		check(player.asks.has(jobs[0].giver) and player.bag.get("mail_bag", 0) == 1, "the bag is in your hands until you give it to somebody")
		player.sailed += float(jobs[0].far)
		var takes: Node3D = QuestWorld._person(self, jobs[0].target)
		check(takes.island == jobs[0].island, "a real person there takes it: %s" % takes.real_name)
		var c0: int = player.coins
		errands.Hand.deliver(errands, jobs[0].giver, takes)
		check(not player.asks.has(jobs[0].giver) and player.coins == c0 + int(jobs[0].pay), "sailed there and handed over (+%d)" % (player.coins - c0))
