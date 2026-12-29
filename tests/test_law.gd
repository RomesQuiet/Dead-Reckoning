extends "res://tests/test_base.gd"
## ADR-021: every coin of the running game (purses of islands, people, factions, the Marines' chest, crews, the sea floor, boards, you)
## stays, whatever happens, day after day; a ruined island climbs back with the World Government's help.

const Books := preload("res://src/sim/books.gd")
var gen: Node
var world: Node


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func days(n: float) -> void:
	for k in int(ceil(n * 12.0)):
		world.clock.minutes += 120.0
		gen.live(false)
		gen.population.Finish()
		while not gen.get_node("NoticeLife")._queue.is_empty():
			gen.get_node("NoticeLife")._process(0.01)


func run() -> void:
	await wait(30)
	gen = main.get_node("Generated")
	world = root.get_node("World")
	gen.set_process(false)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 400, 0)
	days(0.2)
	var all: float = gen.all_coins()
	var last := all
	for d in 3:
		days(1.0)
		var now: float = gen.all_coins()
		print("  day %d: %.0f M, off by %.2f" % [d + 1, now / 1e6, now - last])
		last = now
	check(absf(last - all) < maxf(all * 1e-7, 50.0), "three days of the whole game: not a coin more or less (off by %.1f of %.0f)" % [last - all, all])

	# an island is ruined: its purse, food and goods are gone to the sea floor
	var isl: Dictionary = gen.world.islands[3 if int(gen.ledger.values()[3].population) > 300 else 2]
	var r: Dictionary = gen.ledger[isl.id if isl.has("id") else "gen_%d" % gen.island_index(isl.name)]
	var was := float(r.wealth)
	gen.order.Sink(Books.purse(r) * 0.95)
	r.wealth = was * 0.05
	r.food = 0.0
	for g: String in r.market:
		r.market[g] = 0.0
	if r.control.begins_with("pirates") or r.control == "rebels":
		r.control = "independent"
	days(1.0)
	var low := float(r.wealth)
	check(low < 600.0, "%s is ruined: %.0f coins a head (was %.0f)" % [isl.name, low, was])
	days(10.0)
	check(float(r.wealth) > low * 1.5 or float(r.wealth) > 700.0, "ten days later it has %.0f, sent by the Government, earned and saved" % float(r.wealth))
	check(float(r.food) / maxf(float(r.population), 1.0) > 2.0, "...and %.1f days of food" % (float(r.food) / maxf(float(r.population), 1.0)))
	check(r.news.any(func(n: Dictionary) -> bool: return n.kind in ["relief", "trade_"] or str(n.kind).begins_with("trade_") or str(n.kind).begins_with("cargo_")), "people there talk of it: %s" % str(r.news.map(func(n: Dictionary) -> String: return n.kind)))
	var end: float = gen.all_coins()
	check(absf(end - last) < maxf(all * 1e-7, 100.0), "still every coin (off by %.1f)" % (end - last))

	# saved with all it owns
	var saved: Variant = JSON.parse_string(JSON.stringify(gen.ledger_state()))
	gen.load_ledger(saved)
	check(absf(gen.all_coins() - end) < maxf(all * 1e-7, 100.0), "the books survive a save")
