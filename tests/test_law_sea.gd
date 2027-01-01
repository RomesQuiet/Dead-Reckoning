extends "res://tests/test_base.gd"
## ADR-023, law 1 at sea: every coin and every unit of goods is counted before and after each thing that can happen to a ship: shots fired,
## ships sunk and taken, cargo robbed, bought, carried, handed over, hauled out of the water. The world's day stands still meanwhile, so
## nothing is made, eaten or used up: the sums must not move at all.

var gen: Node
var errands: Node
var naval: Node
var order: Object
var _coins := 0.0
var _goods := {}


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "6")
	scene_path = "res://src/view/main.tscn"


func _mark() -> void:
	_coins = gen.all_coins()
	_goods = gen.all_goods()


## used = what was worked into something (a hull), by good.
func _same(what: String, used := {}) -> void:
	var now: Dictionary = gen.all_goods()
	var off := ""
	for g: String in now.merged(_goods):
		var d := float(now.get(g, 0.0)) - float(_goods.get(g, 0.0)) + float(used.get(g, 0.0))
		if absf(d) > 0.01:
			off += " %s %+.2f" % [g, d]
	var c: float = gen.all_coins() - _coins
	check(off == "" and absf(c) < 0.5, "%s: every unit and every coin still there%s%s" % [what, off, "" if absf(c) < 0.5 else " coins %+.1f" % c])
	_mark()


func _pirate() -> Node3D:
	var all: Array = order.Drawable(player.global_position.x, player.global_position.z, 200000.0, root.get_node("World").clock.minutes, 60, -1).filter(func(e: Dictionary) -> bool:
		return e.kind == "pirate" and e.ship != "" and int(e.members) >= 6 and not _used.has(int(e.id)))
	var e: Dictionary = all[0]
	_used[int(e.id)] = true
	var s: Node3D = load("res://src/view/order_ship.gd").new()
	s.entry = e
	s.key = "p%d" % int(e.id)
	s.plan = {"kind": "lie", "pos": _sea(140.0), "dir": Vector2(0, 1)}
	s.name = "Pirates%d" % int(e.id)
	s.set_physics_process(false)
	gen.add_child(s)
	s.set_physics_process(false)
	s.hold_still(true)  # (busy: OrderShips lets her lie)
	return s


var _used := {}


func _sea(off: float) -> Vector2:
	return Vector2(boat.global_position.x + off, boat.global_position.z)


func run() -> void:
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	naval = root.get_node("Naval")
	await settled()
	order = gen.order
	player.god = true
	player.guide.over = true
	player.coins = 200000
	gen.finish_live()
	gen._living_left = 1e12  # (no heartbeat: nothing is made or eaten)
	var region: Dictionary = errands._region_named(gen.world.islands[0].name)

	# trade: bought goods are on their way, then in the hold
	var trader: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.island == gen.world.islands[0].name and n.get_meta("row", -1) < 0)[0]
	boat.cargo = {}
	boat.bought = {}
	region.market.iron = maxf(float(region.market.iron), 400.0)
	region.market.timber = maxf(float(region.market.timber), 900.0)
	region.market.cloth = maxf(float(region.market.cloth), 400.0)
	region.food = maxf(float(region.food), 2000.0)
	_mark()
	for k in 3:
		errands._cargo_trade(trader, boat, "cloth", true)
	check(int(boat.cargo.get("cloth", 0)) == 15 and errands.quay.loads.is_empty(), "fifteen cloth bought and brought aboard (%s)" % [boat.cargo])
	_same("bought by the load")
	errands._cargo_trade(trader, boat, "cloth", false)
	_same("sold by the load")
	boat.cargo.iron = 7  # (taken somewhere: not paid for)
	_mark()
	errands._fence(trader, boat)
	check(not boat.cargo.has("iron") and int(boat.cargo.cloth) == 10, "the fence takes only what you didn't pay for")
	_same("fenced")
	player.asks["sup"] = {"kind": "supply", "state": "open", "good": "cloth", "units": 6, "board": gen.world.islands[0].name, "pay": 0, "target_name": "cloth", "giver_id": "nobody", "giver_name": "x"}
	player.global_position = boat.global_position + Vector3(4, 1, 0)
	load("res://src/view/quest_world.gd").hand_over(errands, "sup")
	check(int(boat.cargo.cloth) == 4 and not player.asks.has("sup"), "goods handed over at the board")
	_same("handed over")

	# food is the ship's
	player.crew = ["nobody"]
	errands.crew_size = 4
	errands.mates._buy_stores(trader, 10, 500)
	check(boat.stores == 10.0, "food for the crew lies in the ship")
	_same("stores bought")
	player.crew = []

	# a better ship takes the yard's iron
	var screen: Control = load("res://src/view/menu/ship_screen.gd").new()
	root.add_child(screen)
	screen.start(player, null)
	player.global_position = trader.global_position + Vector3(1, 0.3, 0)
	var needs: Dictionary = load("res://src/sim/order.gd").upgrade_needs("cannons", 0)
	check(screen.buy("cannons") and not needs.is_empty(), "two more guns fitted")
	_same("guns out of the island's own iron", needs)
	region.market.iron = 3.0
	_mark()
	check(not screen.buy("plating") and player.upgrades.get("plating", 0) == 0, "no iron on the island: no plating")
	_same("nothing taken for what can't be done")
	screen.queue_free()
	region.market.iron = 400.0

	# at sea: your own guns
	player.global_position = boat.global_position + Vector3(2.0, 1, 0)
	player._toggle_boat(boat)
	var isl: Dictionary = gen.world.islands[0]
	boat.moored = false
	boat.global_position = Vector3(float(isl.pos[0]) + float(isl.radius) + 900.0, boat.global_position.y, float(isl.pos[1]))
	await wait(5)
	_mark()
	var had: int = boat.shot
	check(had > 0, "there is shot in your locker (%d)" % had)
	naval.player_fire(player, boat.global_position + boat.global_basis.x * 90.0)
	await wait(20)
	_same("balls in the air")
	await wait(500)
	check(boat.shot < had and get_nodes_in_group("cannonball").is_empty() and float(order.AllGoods().get("iron", 0.0)) > 0.0, "a broadside takes shot out of it (%d left)" % boat.shot)
	_same("balls on the sea floor")
	boat.shot = 0
	_mark()
	naval._guns_left = [0.0, 0.0]
	check(not naval.player_fire(player, boat.global_position + boat.global_basis.x * 90.0) and get_nodes_in_group("cannonball").is_empty(), "an empty locker: no shot")
	boat.shot = 40

	# a pirate ship: her shot, her hold
	var ship := _pirate()
	await wait(2)
	var id := int(ship.entry.id)
	order.GivePurse(id, 500.0, "timber", 31.5)
	order.GivePurse(id, 0.0, "cloth", 9.0)
	_mark()
	var balls: int = order.ShotLeft(false, id)
	naval.fire(ship, boat, 0, false, 4)
	await wait(60)
	check(balls - order.ShotLeft(false, id) == 4, "she fires her own shot (%d -> %d)" % [balls, order.ShotLeft(false, id)])
	await wait(500)
	_same("her broadside")
	order.TakeShot(false, id, 1 << 20)
	naval.fire(ship, boat, 0, false, 4)
	await wait(30)
	check(get_nodes_in_group("cannonball").is_empty(), "out of shot her guns are silent")
	var souls := _souls()
	_mark()
	ship.hit(99999, true)
	await wait(5)
	_same("a pirate ship sunk by you")
	check(_souls() == souls, "and every one of her people is somewhere (%d, %d)" % [souls, _souls()])
	var crates: Array = get_nodes_in_group("floater").filter(func(f: Node) -> bool: return f.good != "")
	check(not crates.is_empty(), "her cargo comes up in crates (%d)" % crates.size())
	var crate: Node3D = crates[0]
	var g: String = crate.good
	var n: int = crate.units
	var before := int(boat.cargo.get(g, 0))
	crate.global_position = boat.global_position + boat.global_basis.x * 3.0
	crate.linear_velocity = Vector3.ZERO
	var Flotsam: GDScript = load("res://src/view/flotsam.gd")
	check(Flotsam.prompt(player) != "" and Flotsam.haul(player) and int(boat.cargo.get(g, 0)) > before, "you haul one in: %d %s" % [n, g])
	_same("hauled out of the water")
	for f: Node in get_nodes_in_group("floater"):
		f.lose()
	await wait(2)
	_same("the rest gone under")

	# a pirate ship whose people are all dead: everything stays in her
	var dead := _pirate()
	await wait(2)
	order.GivePurse(int(dead.entry.id), 700.0, "iron", 12.0)
	_mark()
	var prize: Node3D = naval.crewless(dead)
	check(prize != null and int(prize.cargo.get("iron", 0)) >= 12 and prize.chest >= 700 and prize.shot > 0, "a ship without a living soul keeps her cargo, her coins (%d) and her shot (%d)" % [prize.chest, prize.shot])
	_same("a crewless ship taken")
	prize.global_position = boat.global_position + Vector3(200, 0, 0)

	# a lane's trader
	var lanes: Node = gen.get_node("Traffic")
	var t: Dictionary = lanes._all.filter(func(x: Dictionary) -> bool: return x.kind == "lane")[0]
	var now: float = root.get_node("World").clock.minutes
	for r: Dictionary in gen.ledger.values():
		for good: String in r.market:
			r.market[good] = maxf(float(r.market[good]), 600.0)
	gen.lane_cargo.clear()
	lanes.forget()
	_mark()
	var load_: Dictionary = lanes.cargo_of(t, now)
	check(float(load_.amount) >= 10.0 and is_same(load_, lanes.cargo_of(t, now)), "a trader carries %d %s out of her island's stores, the same each time you look" % [int(load_.amount), load_.good])
	_same("loaded")
	var m: Node3D = lanes._spawn(t)
	await wait(2)
	var traders := float(order.Haven(int(t.from_i)).traders)
	var cargo := int(load_.amount)
	load_.amount = float(cargo)
	var won: Node3D = naval.crewless(m)
	check(float(order.Haven(int(t.from_i)).traders) == maxf(traders - 1.0, 0.0), "her island has one trader fewer")
	check(won != null and int(won.cargo.get(load_.good, 0)) == cargo, "and her cargo is still in her")
	_same("a trader taken")
	won.global_position = boat.global_position + Vector3(260, 0, 0)
	var t2: Dictionary = lanes._all.filter(func(x: Dictionary) -> bool: return x.kind == "lane" and x.id != t.id)[0]
	var second: Dictionary = lanes.cargo_of(t2, now)
	lanes._deliver(second)
	_same("landed and paid for")
	second.until = now - 1.0
	var sunk: Node3D = lanes._spawn(t2)
	await wait(2)
	_mark()
	sunk.hit(99999, true)
	await wait(5)
	_same("a trader sunk")

	# a fishing boat is a boat of her island
	var f: Dictionary = lanes._all.filter(func(x: Dictionary) -> bool: return x.kind == "fish")[0]
	var fisher: Node3D = lanes._spawn(f)
	await wait(3)
	var boats := float(order.Haven(int(f.island)).fishers)
	_mark()
	fisher.hull = 1.0
	naval.hold_of(player)
	fisher.give_up(player)
	check(float(order.Haven(int(f.island)).fishers) == boats - 1.0, "a fishing boat taken is one fewer for her island")
	_same("a fishing boat taken")

	# a ship from the Marines
	player.marine_post = "lieutenant"
	_mark()
	var got: bool = load("res://src/view/ship_gifts.gd").navy(player)
	check(got, "an officer's cutter")
	_same("one of the Marines' own ships")
	player.marine_post = "vice_admiral"
	check(not load("res://src/view/ship_gifts.gd").navy(player), "a frigate has to be built first")
	_same("a keel laid and the yard paid")
	player.marine_post = ""

	# saved and loaded
	order.Overboard(0, "cloth", 3.0)
	boat.cargo.cloth = 5
	boat.stores = 6.0
	Flotsam.spill(self, boat.global_transform, 20.0, {"timber": 12.0})
	await wait(2)
	_mark()
	root.get_node("SaveGame").save_game()
	root.get_node("SaveGame").load_game()
	await wait(3)
	gen._living_left = 1e12
	_same("saved and loaded")

	# your own ship goes down with all that is in her
	boat = load("res://src/view/fleet.gd").own(self)
	_mark()
	player.god = false
	boat.take_damage(99999)
	boat.sinking = boat._sink_time()
	await wait(4)
	check(load("res://src/view/fleet.gd").own(self) == null, "your own ship is on the bottom")
	_same("your own ship lost")



## Everybody: on the islands, in the crews, in the Marines.
func _souls() -> int:
	var n := 0
	for r: Dictionary in gen.ledger.values():
		n += int(r.population)
	for h: int in order.Hands():
		n += h
	return n
