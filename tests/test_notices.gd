extends "res://tests/test_base.gd"
## 2026-12-29 (ADR-020): notice boards grow out of the world, people take and finish notices, and nothing is made from nothing.

const Notices := preload("res://src/sim/notices.gd")
const Books := preload("res://src/sim/books.gd")
var gen: Node
var errands: Node
var life: Node
var world: Node


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


## Every coin there is, as far as boards can move them: island purses, named people, you, what is laid aside, purses lying about.
func coins() -> float:
	var sum: float = player.coins
	for r: Dictionary in gen.ledger.values():
		sum += Books.purse(r)
	for n: Node in gen._people:
		sum += n.coins
	for isl: String in gen.notices:
		for n: Dictionary in gen.notices[isl]:
			if n.state in ["open", "taken"] and n.kind != "wanted":
				sum += float(n.sum) if n.kind == "lost" else float(n.pay)
	return sum


func goods(good: String) -> float:
	var sum := 0.0
	for r: Dictionary in gen.ledger.values():
		sum += Books.stock(r, good)
	for isl: String in gen.notices:
		for n: Dictionary in gen.notices[isl]:
			if n.state == "taken" and n.kind == "supply" and n.good == good:
				sum += float(n.get("loaded", 0.0))
			if n.has("stuff") and n.stuff[0] == good:  # (what a parcel is made of)
				sum += float(n.stuff[1])
	return sum


func run() -> void:
	await wait(30)
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	world = root.get_node("World")
	life = gen.get_node("NoticeLife")
	var QW: GDScript = load("res://src/view/quest_world.gd")
	gen.set_process(false)  # (only the boards move here)
	player.guide.over = true
	player.global_position = Vector3(0, 400, 0)
	player.set_physics_process(false)
	var money := coins()
	var stuff := {"timber": goods("timber"), "iron": goods("iron"), "cloth": goods("cloth")}
	var towns: Array = gen.world.islands.map(func(i: Dictionary) -> String: return i.name)

	# --- ten days of every board, far from you
	for r: Dictionary in gen.ledger.values().slice(4, 12):  # some islands run short of something
		stuff.iron -= Books.draw(r, "iron", 1e9, 0.8)
	var seen := {}
	var ended := {}
	var by := {}
	var most := 0
	for h in 240:
		world.clock.minutes += 60.0
		for isl: String in towns:
			life.over(isl, world.clock.minutes)
			var up := 0
			for n: Dictionary in gen.notices[isl]:
				seen[n.id] = n.kind
				up += int(n.state in ["open", "taken"] and n.kind != "wanted")
				if n.state in ["done", "gone"]:
					ended[n.id] = n.state
				if n.state == "done":
					by[n.kind] = str(n.taker_name)
			most = maxi(most, up)
	var kinds := {}
	for id: String in seen:
		kinds[seen[id]] = int(kinds.get(seen[id], 0)) + 1
	print("  in ten days: ", kinds, " done by: ", by)
	check(["mail", "parcel", "supply", "lost", "passage"].all(func(k: String) -> bool: return kinds.get(k, 0) > 0), "all sorts of notices go up by themselves")
	check(ended.values().count("done") > 50 and ended.values().count("gone") > 0, "people did %d of them, %d came to nothing" % [ended.values().count("done"), ended.values().count("gone")])
	check(["mail", "parcel", "supply", "lost", "passage"].all(func(k: String) -> bool: return by.has(k)), "every sort was done by somebody other than you")
	check(most <= 7, "a board never overflows (%d)" % most)
	var off := absf(coins() - money) / money
	check(off < 1e-6, "not a coin more or less in the whole world (%.0f -> %.0f)" % [money, coins()])
	for g: String in stuff:
		check(absf(goods(g) - stuff[g]) < 1.0, "%s: carried about, none made, none lost (%.0f -> %.0f)" % [g, stuff[g], goods(g)])
	await wait(1)

	# --- the start island, close up
	var isl: String = gen.world.islands[0].name
	var region: Dictionary = errands._region_named(isl)
	var board: Vector3 = QW.board_of(player, isl)
	gen.notices[isl] = []
	var folk: Array = life.folk_on(isl)
	for n: Node3D in folk:
		n.coins = maxf(n.coins, 1500.0)
	check(life.post("parcel", isl, folk, world.clock.minutes) and range(20).any(func(_k: int) -> bool: return life.post("lost", isl, folk, world.clock.minutes)), "a parcel and a lost purse on the start island")
	var parcel: Dictionary = gen.notices[isl][0]
	var lost: Dictionary = gen.notices[isl][1]
	money = coins()
	player.asks = {}
	var jobs: Array = QW.board_jobs(errands, isl)
	check(jobs.size() == 2, "both can be taken")
	QW.take_job(errands, jobs[0])
	check(parcel.state == "taken" and parcel.taker == "player" and QW.board_jobs(errands, isl).size() == 1, "you take one: it is off the board for others")
	check(life.status(isl).any(func(s: String) -> bool: return s.contains("you")), "the board says who has it (\"%s\")" % life.status(isl)[0])
	errands._fail(parcel.id, "too_late")
	check(parcel.state == "open", "let it lapse and it hangs there again")
	life.take(parcel, folk[0], world.clock.minutes)
	QW.take_job(errands, jobs[0])
	check(not player.asks.has(parcel.id), "somebody else was quicker: it is theirs")

	# the purse: find it, bring it back
	var owner: Node3D = life.person(lost.owner)
	player.set_physics_process(true)
	gen.terrain.stream_around(Vector2(lost.x, lost.z), 999)
	player.global_position = Vector3(lost.x + 1.0, lost.y + 0.5, lost.z)
	await wait(40)
	check(is_instance_valid(life._purses.get(lost.id)), "the lost purse really lies there")
	QW._hold_purse(lost)
	var job := lost.duplicate(true)
	job.merge({"giver": lost.id, "state": "open", "held": int(lost.sum), "deadline": 0.0, "given": true}, true)
	player.asks = {lost.id: job}
	errands.Hand.into_bag(player, "lost")
	errands._asks_tick()
	check(player.asks.has(lost.id), "(no hurry once you hold it)")
	var had: int = player.coins
	var theirs: float = owner.coins
	owner.global_position = player.global_position + Vector3(1, 0, 0)
	QW.tick(errands, player)
	check(player.asks.has(lost.id), "(nothing is handed over by itself)")
	errands.Hand.deliver(errands, lost.id, owner)
	check(player.coins - had == int(lost.sum) / 4 and absf(owner.coins - theirs - (lost.sum - int(lost.sum) / 4)) < 0.01 and lost.state == "done", "brought back: a quarter for you, the rest is theirs again")

	# a passenger, across and settled
	var going: Node3D = folk.filter(func(n: Node3D) -> bool: return n.role != "trader" and not str(n.name).begins_with("Start") and n != owner)[0]
	var to: String = life._near(isl, 1)[0]
	going.coins = 900.0
	var fare := {"id": "board:%s:passage1" % isl, "kind": "passage", "by": going.id, "target": going.id, "target_name": going.real_name, "target_where": "", "island": to, "far": 9000.0, "pay": 500, "hours": 48.0, "text": "PASSAGE"}
	going.coins -= 500.0
	life._put(fare, isl, world.clock.minutes, 5000.0)
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "passage")[0])
	check(errands.choices_for(going).any(func(c: Dictionary) -> bool: return str(c.text).contains("Get your things")), "you can fetch your passenger")
	QW.board_passenger(errands, going, fare.id)
	check(going.following and player.asks[fare.id].fetched and not going.aboard, "they come with you, on their own feet")
	going.join_crew()  # (you go aboard, they after you: errands.gd crew_aboard)
	QW._passage_tick(errands, player)
	check(going.aboard and going.island == "", "they are aboard")
	var saved: Dictionary = player.save_state()
	player.load_state(JSON.parse_string(JSON.stringify(saved)))
	check(player.asks.get(fare.id, {}).get("aboard", false), "a passage survives a save")
	var here := int(region.population)
	var there := int(errands._region_named(to).population)
	var dest: Dictionary = gen.world.islands[gen.island_index(to)]
	player.global_position = Vector3(dest.dock[0], 6.0, dest.dock[1])
	had = player.coins
	QW._passage_tick(errands, player)
	check(player.coins == had and going.aboard, "still aboard: nothing yet")
	errands.crew_ashore(player)
	var beside: Vector3 = going.global_position
	QW._passage_tick(errands, player)
	check(going.global_position.distance_to(beside) < 0.1 and going._home.distance_to(beside) > 5.0, "they walk to their new door, they are not put there")
	check(player.coins == had + 500 and not going.aboard and going.island == to, "landed on %s, they pay" % to)
	check(int(region.population) == here - 1 and int(errands._region_named(to).population) == there + 1, "one person fewer here, one more there")

	# goods asked for, out of your hold
	var need := {"id": "board:%s:supply1" % isl, "kind": "supply", "good": "timber", "units": 6, "target_name": "6 timber", "pay": Books.take(region, 900.0), "hours": 90.0, "text": "NEEDED: 6 timber."}
	life._put(need, isl, world.clock.minutes, 5000.0)
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "supply")[0])
	boat.cargo = {"timber": 8}
	boat.bought = {"timber": 8}
	player.global_position = boat.global_position + Vector3(3, 2, 0)
	var wood := Books.stock(region, "timber")
	had = player.coins
	QW.hand_over(errands, need.id)
	check(int(boat.cargo.timber) == 2 and absf(Books.stock(region, "timber") - wood - 6.0) < 0.01 and player.coins == had + int(need.pay), "6 timber out of your hold are in the island's stores, and you are paid %d" % int(need.pay))

	# a crew somebody else dealt with
	var crew := {"id": "board:%s:crew999999" % isl, "kind": "wanted", "crew": 999999, "target_name": "Nobody", "pay": 700, "hours": 168.0, "text": "WANTED: Nobody."}
	life._put(crew, isl, world.clock.minutes, 90000.0)
	life.over(isl, world.clock.minutes)
	world.clock.minutes += 800.0
	life.over(isl, world.clock.minutes)
	check(crew.state == "gone" and crew.taker_name == "", "a crew that is no more comes off the board; nobody brought them in, so nobody is said to have")

	# loads off the quay: the same ones the porters would carry
	var here_: Dictionary = gen.world.islands[0]
	var cargo := {"to": here_.get("id", "gen_0"), "good": "timber", "amount": 20.0, "minutes": world.clock.minutes, "loads": 6, "from_name": "Test Isle"}
	gen.landed = [cargo]
	gen.terrain.stream_around(Vector2(here_.dock[0], here_.dock[1]), 999)
	check(life.post("haul", isl, folk, world.clock.minutes), "a cargo on the quay wants hands")
	var haul: Dictionary = gen.notices[isl][-1]
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "haul")[0])
	check(player.job.get("things", []).size() == int(haul.loads) and int(cargo.loads) == 6 - int(haul.loads) and haul.taker == "player", "%d loads are yours, the porters have %d left" % [player.job.get("things", []).size(), int(cargo.loads)])
	errands.drop_job("test")
	check(int(cargo.loads) == 6 and haul.state == "open", "drop it: they lie on the quay again and the notice hangs again")
	QW.take_job(errands, QW.board_jobs(errands, isl).filter(func(j: Dictionary) -> bool: return j.kind == "haul")[0])
	had = player.coins
	var keeper: Node3D = player.job.boss
	for k in int(haul.loads):
		errands._pick(player.job.things[0])
		player.global_position = gen.get_node("TradePosts").front(keeper, "store")
		errands._job_tick()
	check(player.job.is_empty() and player.coins == had + int(haul.pay) and haul.state == "done", "carried to the store: paid %d" % int(haul.pay))

	# --- saved
	var d: Variant = JSON.parse_string(JSON.stringify(gen.trade_state()))
	var many: int = gen.notices[isl].size()
	gen.load_trade(d)
	check(gen.notices[isl].size() == many and many > 0, "boards survive a save (%d)" % many)

	# --- close up: somebody walks to the board, takes the parcel there and brings it
	gen.notices[isl] = []
	player.asks = {}
	gen.stream_props(Vector2(board.x, board.z), 100000)
	gen.terrain.stream_around(Vector2(board.x, board.z), 999)
	player.global_position = board + Vector3(6, 0.5, 6)
	world.clock.minutes = ceilf(world.clock.minutes / 1440.0) * 1440.0 + 10.0 * 60.0
	gen.set_process(true)
	await wait(90)
	folk = life.folk_on(isl)
	life.post("parcel", isl, folk, world.clock.minutes)
	parcel = gen.notices[isl][-1]
	for k in 12:  # (whoever is about just then)
		life._somebody(parcel, life.folk_on(isl), world.clock.minutes)
		if parcel.has("coming") or parcel.state == "taken":
			break
	check(parcel.has("coming") and parcel.state == "open", "somebody sets out for the board: %s" % parcel.get("coming", "nobody"))
	var who: Node3D = life.person(parcel.get("coming", ""))
	var target: Node3D = life.person(parcel.target)
	if who:
		var took := false
		for k in 240:
			await wait(10)
			paused = false
			player.global_position = board + Vector3(6, 0.5, 6)
			if parcel.state == "taken" and not took:
				took = true
				print("  took it %.1f m from the board, says \"%s\"" % [life._gap(who.global_position, board), who._bubble.text if who.get("_bubble") else ""])
				target.global_position = who.global_position + Vector3(9, 0.3, 0)
			if parcel.state == "done":
				break
		check(took, "they take the sheet at the board")
		print("  ", who.name, " ", who.action, " ", who.doing, " ", who.get_meta("outing", {}), " phys ", who.is_physics_processing(), " ", target.name, " ", target.global_position, " ", who.global_position)
		check(parcel.state == "done", "...and hand the parcel over (%s, %.1f m)" % [parcel.state, life._gap(who.global_position, target.global_position)])
	var b: Node3D = get_nodes_in_group("poster").filter(func(n: Node3D) -> bool: return n.get_meta("island") == isl)[0]
	errands._paint_poster(b)
	check(b.has_node("Sheets") and b.get_node("Sheets").get_child_count() >= 3, "the sheets hang on the board")
