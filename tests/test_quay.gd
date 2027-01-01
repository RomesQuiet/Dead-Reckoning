extends "res://tests/test_base.gd"
## ADR-023 law 3 by the ship's side: what you buy is carried down to her and what you sell is carried up, by people, crate by crate; she waits
## at the dock for those of your crew who are on their way; and a ship that is gone from under a fight leaves her people in the water, not
## nowhere. (Transit.animate = as if somebody were looking.)

const Transit := preload("res://src/view/transit.gd")
var gen: Node
var errands: Node


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "5")
	scene_path = "res://src/view/main.tscn"


func _off(was: Dictionary) -> String:
	var now: Dictionary = gen.all_goods()
	var out := ""
	for g: String in now.merged(was):
		if absf(float(now.get(g, 0.0)) - float(was.get(g, 0.0))) > 0.01:
			out += " %s %+.2f" % [g, float(now.get(g, 0.0)) - float(was.get(g, 0.0))]
	return out


func until(frames: int, what: Callable) -> int:
	for k in frames:
		await physics_frame
		if what.call():
			return k
	return frames


func run() -> void:
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	await settled()
	Transit.animate = true
	player.god = true
	player.guide.over = true
	player.coins = 100000
	gen.finish_live()
	gen._living_left = 1e12  # (no heartbeat: nothing is made or eaten)
	var isle: String = gen.world.islands[0].name
	var dock: Node3D = boat._nearest_dock()
	var from: Vector3 = dock.get_meta("from")
	var along := ((dock.get_meta("to") as Vector3) - from).normalized()
	print("   dock ", from, " ", dock.get_meta("to"), " heights ", gen.terrain.terrain.height(from.x, from.z), " ", range(0, 30, 3).map(func(r: int) -> float: return snappedf(gen.terrain.terrain.height(from.x - along.x * r, from.z - along.z * r), 0.1)))
	var region: Dictionary = errands._region_named(isle)
	region.market.cloth = 500.0
	boat.cargo = {}
	boat.bought = {}

	# 1. bought goods come down the dock in somebody's arms
	var trader: Node3D = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.role == "trader" and n.island == isle and n.get_meta("row", -1) < 0)[0]
	var land: RefCounted = gen.terrain.terrain
	var store := from - along * 8.0
	trader.global_position = Vector3(store.x, land.height(store.x, store.z) + 0.3, store.z)
	player.global_position = trader.global_position + Vector3(1.5, 0.2, 0)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.island == isle and n != trader and n.role != "trader" and n.faction == "" and not str(n.name).begins_with("Start") and not n.dead and n.navigation <= 0.0 and not n.dialogue.is_empty())
	var hand: Node3D = folk[0]
	errands.sign_on(hand)
	hand.visible = true
	hand.set_physics_process(true)
	hand.global_position = trader.global_position + Vector3(-1.5, 0.2, 1.0)
	await wait(60)
	var all: Dictionary = gen.all_goods()
	var coins: float = gen.all_coins()
	for k in 2:
		errands._cargo_trade(trader, boat, "cloth", true)
	errands._box().close()  # (a menu stops the world)
	check(int(boat.cargo.get("cloth", 0)) == 0 and errands.quay.goods().get("cloth", 0.0) == 10.0, "ten cloth bought: it lies in the store yet, nothing is in the hold")
	var carried := [false]
	var took: int = await until(7000, func() -> bool:
		if Engine.get_physics_frames() % 300 == 0:
			print("   ", errands.quay.loads.map(func(l: Dictionary) -> Array: return [l.wait, l.arms, int(l.clock)]), errands.quay._carriers.size(), " ", hand.action, " ", hand.is_physics_processing(), " ", hand.global_position, " to ", hand.get_meta("order_at", "-"), " ship ", boat.global_position, " foot ", boat.foot(0.0))
		carried[0] = carried[0] or hand.has_meta("carries")
		return errands.quay.loads.is_empty())
	check(int(boat.cargo.get("cloth", 0)) == 10 and int(boat.bought.cloth) == 10, "after %.0f s of carrying it is aboard and paid for (%s)" % [took / 60.0, boat.cargo])
	check(carried[0], "your hand carried it down in their arms")
	check(_off(all) == "" and absf(gen.all_coins() - coins) < 0.5, "not a unit or a coin more or less (%s, %+.1f)" % [_off(all), gen.all_coins() - coins])

	# 2. saved in the middle of it, and the ship gone before it is all aboard: your money back
	errands._cargo_trade(trader, boat, "cloth", true)
	errands._cargo_trade(trader, boat, "cloth", true)
	errands._box().close()
	var saved: Array = errands.quay.save_state()
	errands.quay.load_state(JSON.parse_string(JSON.stringify(saved)))
	check(errands.quay.goods().get("cloth", 0.0) == 10.0, "loads on their way are in the save")
	boat._cast_off()
	boat.moored = false
	var berth := boat.global_position
	boat.global_position += along * 400.0
	await wait(60)
	check(errands.quay.loads.is_empty() and int(boat.cargo.cloth) == 10, "she has sailed: what wasn't aboard stays here")
	check(_off(all) == "" and absf(gen.all_coins() - coins) < 0.5, "and every coin for it is back (%s, %+.1f)" % [_off(all), gen.all_coins() - coins])
	boat.global_position = berth
	boat.moored = true
	boat._rope_to(dock)

	# 3. she waits for your people
	hand.global_position = from + along * 9.0 + Vector3.UP * 0.2
	hand.velocity = Vector3.ZERO
	hand.following = true
	player.global_position = boat.foot(0.0, dock) + Vector3.UP * 0.2
	await wait(20)
	player._toggle_boat(boat)
	await until(900, func() -> bool: return player._boat == boat)
	var waited := [0, 0]
	await until(2400, func() -> bool:
		if Engine.get_physics_frames() % 200 == 0:
			print("   >", hand.global_position, " to ", hand.get_meta("order_at", "-"), " ", hand.action, " coming ", errands.gangway.coming.size(), " moored ", boat.moored, " you ", player._boat == boat, " transit ", Transit.moving(hand), hand.velocity)
		if not hand.aboard:
			waited[0] += 1
			waited[1] += 1 if boat.moored else 0
		return hand.aboard)
	check(hand.aboard and waited[0] > 30 and waited[1] == waited[0], "you at the wheel, she stays made fast till your hand is over the rail (%d frames)" % waited[0])
	await wait(10)
	check(not boat.moored, "then the lines come in")

	# 4. a ship that vanishes from under a boarding fight leaves her people in the water
	var naval: Node = root.get_node("Naval")
	var isl: Dictionary = gen.world.islands[0]
	boat.global_position = Vector3(float(isl.pos[0]) + float(isl.radius) + 700.0, boat.global_position.y, float(isl.pos[1]))
	await wait(5)
	var e: Dictionary = gen.order.Drawable(player.global_position.x, player.global_position.z, 200000.0, root.get_node("World").clock.minutes, 60, -1).filter(func(c: Dictionary) -> bool: return c.kind == "pirate" and c.ship != "" and int(c.members) >= 6)[0]
	var ship: Node3D = load("res://src/view/order_ship.gd").new()
	ship.entry = e
	ship.key = "p%d" % int(e.id)
	ship.plan = {"kind": "lie", "pos": Vector2(boat.global_position.x + 16.0, boat.global_position.z), "dir": Vector2(0, 1)}
	gen.add_child(ship)
	ship.set_physics_process(false)
	ship.hold_still(true)
	await wait(90)
	check(naval.board_by_force(player, ship), "over her rail")
	await wait(30)
	var crew: Array = naval.fight.crew.duplicate()
	var names: Array = crew.map(func(n: Node) -> String: return n.real_name)
	check(crew.all(func(n: Node) -> bool: return n.get_meta("row", -1) < 0 and n.has_meta("hand_of")), "her people are her own crew, nobody's neighbours from some island (%s)" % [names])
	var members: int = gen.order.CrewMembers(int(e.id))
	var one: Node3D = crew[1]
	var no: int = one.get_meta("hand_of")[1]
	one.kill("player")
	await wait(3)
	check(gen.order.CrewMembers(int(e.id)) == members - 1 and no in gen.lost_hands[ship.key], "one of them dead: one fewer in the books, and that one never comes back")
	ship.queue_free()
	await wait(20)
	var alive: Array = crew.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion() and not n.dead)
	check(naval.fight.is_empty() and alive.size() == crew.size() - 1 and alive.all(func(n: Node3D) -> bool: return n.visible and n.is_physics_processing()), "the ship is gone: her %d living are in the water, on their own" % alive.size())
	Transit.stop(player)
	player.global_position = boat.global_position + Vector3(900, 0, 0)
	await until(600, func() -> bool: return alive.all(func(n: Variant) -> bool: return not is_instance_valid(n)))
	print("   ", alive.map(func(n: Variant) -> Variant: return [n.dead, n.global_position, n.get_meta_list(), n.action] if is_instance_valid(n) else null), " crew ", gen.order.CrewMembers(int(e.id)), " of ", members, " you ", player.global_position, " boat ", boat.global_position, " ", player._boat, " life ", gen.get_node("ShipLife")._look)
	check(alive.all(func(n: Variant) -> bool: return not is_instance_valid(n)) and gen.order.CrewMembers(int(e.id)) == members - 1, "out of your sight they are the crew's again")
	Transit.animate = false
