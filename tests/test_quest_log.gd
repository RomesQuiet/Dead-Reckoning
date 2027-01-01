extends "res://tests/test_base.gd"
## 2026-12-31 (ADR-023): one list of everything on hand (Errands.log), ONE of it followed; giving up with what comes of it; people your
## quests are about stay in the world; a messenger finds somebody far off; nobody blames you for what others did.

var gen: Node
var errands: Node
var log: Node
var life: Node
var world: Node
var QW: GDScript
var Deeds: GDScript


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func _tick(n := 1) -> void:
	for k in n:
		log.tick()


func _people(island: String) -> Array:
	return gen._people.filter(func(n: Node3D) -> bool: return n.island == island and not str(n.name).begins_with("Start") and n.get_meta("row", -1) < 0 and not n.dead)


func run() -> void:
	await wait(60)
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	log = errands.log
	life = gen.get_node("NoticeLife")
	world = root.get_node("World")
	QW = load("res://src/view/quest_world.gd")
	Deeds = load("res://src/view/deeds.gd")
	var quests: Node = root.get_node("Quests")
	# --- a new game: the first day is what you follow
	await wait(80)
	check(player.tracked == "guide" and log.tracked().title == errands.guide.now().title, "a new game: the first day is followed (\"%s\")" % log.tracked().get("title", "-"))
	check(quests.markers().size() == errands.guide.markers().size() and not quests.markers().is_empty(), "...and only it is marked")
	var isl: String = gen.world.islands[0].name
	errands.set_process(false)
	errands.guide.set_process(false)
	gen.set_process(false)
	life.set_process(false)
	player.set_physics_process(false)
	var folk := _people(isl)
	for n: Node3D in folk:
		n.coins = maxf(n.coins, 1500.0)
	gen.notices[isl] = []
	check(life.post("parcel", isl, folk, world.clock.minutes), "a parcel on the board")
	var coins0: float = gen.all_coins()
	var cloth: Callable = func() -> float: return gen.ledger.values().reduce(func(a: float, r: Dictionary) -> float: return a + float(r.get("market", {}).get("cloth", 0.0)), 0.0)
	var parcel: Dictionary = gen.notices[isl][-1]
	check(parcel.text.contains("who lives") and str(parcel.target_where) != "" and life.person(parcel.target).get_meta("row", -1) < 0, "the notice says where: \"%s\"" % parcel.text)
	var job: Dictionary = QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "parcel")[0]
	check(QW.about_them(errands, job).size() == 2, "the box says where they live and what they look like (%s)" % str(QW.about_them(errands, job)))
	player.global_position = QW.board_of(player, isl) + Vector3(1, 0.5, 1)
	QW.take_job(errands, job)
	_tick(2)
	var id: String = "ask:" + str(parcel.id)
	check(player.tracked == "guide" and log.all().size() == 2 and log.all().filter(func(q: Dictionary) -> bool: return q.tracked).size() == 1, "taken while something else is followed: it waits in the list")
	for q: Dictionary in log.all():
		check(["id", "kind", "title", "text", "goal", "pay", "left", "marks", "can_drop", "tracked"].all(func(k: String) -> bool: return q.has(k)) and q.title != "" and q.goal != "", "%s: \"%s\" / \"%s\"" % [q.id, q.title, str(q.goal).left(90)])
	check(gen.pinned(parcel.target), "whom it is for stays in the world")
	log.track(id)
	quests._marks_frame = -1
	check(log.tracked().id == id and quests.markers().size() == 1 and quests.markers()[0].radius > 20.0, "follow it: its ground to search is the only mark")
	var kept: Variant = JSON.parse_string(JSON.stringify(player.save_state()))
	player.tracked = ""
	player.seeks = {}
	player.load_state(kept)
	_tick()
	check(player.tracked == id and player.seeks.has(parcel.target) and player.asks.has(parcel.id) and int(player.bag.get("parcel", 0)) == 1, "saved: what you follow, whom you look for, the parcel in your bag")

	# --- giving it up
	check(log.give_up(id) != "" and not player.asks.has(parcel.id) and parcel.state == "open" and not player.bag.has("parcel"), "given up at the board: it hangs there again, the parcel with it")
	_tick()
	check(player.tracked == "" and log.tracked().is_empty() and quests._find_markers().is_empty(), "nothing else jumps in")
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "parcel")[0])
	_tick()
	check(player.tracked == id, "nothing followed: what you take on is followed")
	player.global_position += Vector3(60, 0, 0)
	var from: Node3D = life.person(parcel.by)
	var like: float = from.memory.opinion_of("player")
	var c1: float = gen.all_coins()
	var said: String = log.give_up(id)
	print("   coins ", gen.all_coins() - c1, " ", parcel.state, " ", like, " ", from.memory.opinion_of("player"), " ", from.real_name, " ", life.person(str(parcel.by)).real_name, from.memory.entries)
	check(parcel.state == "gone" and from.memory.opinion_of("player") < like and absf(gen.all_coins() - coins0) < 1.0, "given up elsewhere: \"%s\", the sender remembers, not a coin lost" % said)

	# --- somebody else kills the one it is for: no blame
	check(life.post("parcel", isl, _people(isl), world.clock.minutes + 5.0), "another parcel")
	var second: Dictionary = gen.notices[isl][-1]
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "parcel")[0])
	from = life.person(second.by)
	like = from.memory.opinion_of("player")
	coins0 = gen.all_coins()
	var purse: float = from.coins
	var dead: Node3D = life.person(second.target)
	dead.dead = true
	dead.knocked_out = true
	_tick()
	check(not player.asks.has(second.id) and second.state == "gone" and is_equal_approx(from.memory.opinion_of("player"), like) and from.coins > purse and absf(gen.all_coins() - coins0) < 1.0, "the one it was for is dead: it is over, nobody blames you, the pay goes back")
	dead.dead = false
	dead.knocked_out = false
	var giver: Node3D = _people(isl)[1]
	var victim: Node3D = _people(isl)[2]
	player.asks[giver.id] = {"kind": "bully", "target": victim.id, "target_name": victim.real_name, "giver_name": giver.real_name, "giver_id": giver.id, "no_kill": true, "state": "open", "hours": 24, "deadline": world.clock.minutes + 900.0, "text": "x", "pay": 100}
	like = giver.memory.opinion_of("player")
	errands.on_killed(victim, "somebody_else")
	check(not player.asks.has(giver.id) and is_equal_approx(giver.memory.opinion_of("player"), like), "somebody else killed them: not your fault")
	player.asks[giver.id] = {"kind": "food", "giver_name": giver.real_name, "giver_id": giver.id, "state": "open", "hours": 24, "deadline": world.clock.minutes + 900.0, "text": "Food's short.", "pay": 0}
	_tick()
	check(log.give_up("ask:" + giver.id) != "" and giver.memory.opinion_of("player") < like and not player.asks.has(giver.id), "a favour given up: they remember")

	# --- every other kind has its line
	var m: Dictionary = QW.make_map(gen, "t1")
	player.maps = [m]
	player.asks = {"w": {"kind": "wanted", "crew": 1, "board": isl, "target_name": "Captain X", "state": "open", "pay": 900, "hours": 90.0, "deadline": world.clock.minutes + 5000.0, "text": "WANTED"},
		"s": {"kind": "supply", "good": "timber", "units": 6, "board": isl, "target_name": "6 timber", "state": "open", "pay": 200, "text": "NEEDED"},
		"d": {"kind": "delivery", "good": "timber", "units": 10, "to": gen.world.islands[1].name, "giver_name": "T", "giver_id": giver.id, "state": "open", "pay": 200, "deadline": world.clock.minutes + 3000.0}}
	log.stale()
	check(log.all().size() == 5, "a map, a wanted crew, goods, a contract, the first day (%d)" % log.all().size())
	for q: Dictionary in log.all():
		check(q.title != "" and q.goal != "" and not str(q.goal).contains("%"), "%s: \"%s\": \"%s\" [%s]" % [q.kind, q.title, str(q.goal).get_slice("\n", 0).left(100), q.left])
	log.give_up("map:" + str(m.key))
	check(player.maps.is_empty(), "a map can be thrown away")
	player.asks = {}
	_tick()

	# --- the mail: to a real person on a real island, by hand
	gen.notices[isl] = []
	check(life.post("mail", isl, _people(isl), world.clock.minutes + 9.0), "the mail is late somewhere")
	var mail: Dictionary = gen.notices[isl][-1]
	var takes: Node3D = life.person(mail.target)
	check(takes != null and takes.island == mail.island, "for %s on %s" % [mail.to_name, mail.island])
	coins0 = gen.all_coins()
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "mail")[0])
	_tick()
	player.global_position = Vector3(takes.global_position.x + 80.0, 90.0, takes.global_position.z)
	player.sailed += float(mail.far)
	QW.tick(errands, player)
	check(player.asks.has(mail.id), "on the island is not yet delivered")
	takes.set_physics_process(false)
	takes.visible = true
	takes.global_position = Vector3(takes.global_position.x, 90.0, takes.global_position.z)
	player.global_position = takes.global_position + Vector3(1.5, 0, 0)
	await wait(2)
	var c0: int = player.coins
	var r: Dictionary = errands.Hand.said(errands, takes, "I have a letter bag for you, the mail!")
	check(r.get("ok", false) and player.coins == c0 + int(mail.pay) and not player.asks.has(mail.id) and mail.state == "done" and absf(gen.all_coins() - coins0) < 1.0, "said and handed over: \"%s\" (+%d)" % [r.get("line", ""), player.coins - c0])

	# --- a messenger: to somebody far off, by the clock
	var all := _people(isl)
	var boy: Node3D = all[0]
	var far: Node3D = all.filter(func(o: Node3D) -> bool: return o != boy and o.role != "trader")[-1]
	boy.memory.entries.clear()
	boy.memory.remember("helped_me", "player", 60.0)
	boy.memory.remember("friends", far.id, 30.0)
	boy.faction = ""
	boy.traits.merge({"kindness": 0.9, "loyalty": 0.9}, true)
	boy.global_position = Vector3(boy.global_position.x, boy.global_position.y, boy.global_position.z)
	far.global_position = boy.global_position + Vector3(140, 0, 0)
	player.global_position = boy.global_position + Vector3(1.5, 0.3, 0)
	check(Deeds.whom(boy, "tell %s that I am sorry" % far.real_name) == far, "somebody 140 m away is known by name")
	r = Deeds.ask(boy, "tell", far, 0.0, {"text": "tell %s that the boat leaves at dawn" % far.real_name})
	check(r.ok and boy.has_meta("go_find"), "he goes to find them: \"%s\"" % r.line)
	check(Deeds._words("tell %s that the boat leaves at dawn" % far.real_name, far.real_name) == "the boat leaves at dawn", "your words, without the name")
	boy.set_physics_process(false)
	far.set_physics_process(false)
	Deeds.far_tick(player)
	check(boy.has_meta("go_find"), "not there at once")
	world.clock.minutes += 200.0
	Deeds.far_tick(player)
	check(not boy.has_meta("go_find") and far._bubble.text != "" or boy._bubble.text.contains("dawn"), "after the time it takes to walk there: \"%s\"" % boy._bubble.text)
	r = Deeds.ask(boy, "tell", null, 0.0, {"text": "tell Zebulon Quux hello"})
	check(not r.ok and r.line.length() > 8, "nobody he knows: \"%s\"" % r.line)

	# --- the first day given up
	errands.guide.set_process(true)
	log.give_up("guide")
	_tick()
	check(log.ids().is_empty() and player.guide.get("off", false), "the first day can be left: nothing on hand")
	check(not errands.log_text().contains("WANTED by"), "what you are wanted for is no quest")
