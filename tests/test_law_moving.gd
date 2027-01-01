extends "res://tests/test_base.gd"
## ADR-023 law 3: nothing changes its place unless somebody or something carries it, and only by its normal movements. Everything here is
## watched frame by frame: nobody and nothing may jump. (Transit.animate = as if somebody were looking.)

const Transit := preload("res://src/view/transit.gd")
const Fleet := preload("res://src/view/fleet.gd")

var _was := {}
var worst := {}  ## who -> the furthest they got in one frame
var _seen := {}


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "5")
	scene_path = "res://src/view/main.tscn"


func _follow(who: Array) -> void:
	_was = {}
	worst = {}
	_seen = {}
	_since = Engine.get_physics_frames()
	for n: Node3D in who:
		_was[n] = n.global_position
		worst[n] = 0.0
		_seen[n] = true


var _since := 0


## How fast each of them went over the last quarter of a second (a busy PC does several steps in one go).
func _look() -> void:
	for n: Variant in _was.keys():
		if is_instance_valid(n):
			_seen[n] = _seen[n] and n.visible
	var steps := Engine.get_physics_frames() - _since
	if steps < 15:
		return
	_since = Engine.get_physics_frames()
	for n: Variant in _was.keys():
		if is_instance_valid(n):
			var v: float = n.global_position.distance_to(_was[n]) * 60.0 / steps
			worst[n] = maxf(worst[n], v)
			if v > 9.0:
				print("FAST ", n.name, " ", v, " m/s ", _was[n], " -> ", n.global_position, " over ", steps, " steps, transit ", Transit.moving(n))
			_was[n] = n.global_position


func watch(frames: int, until := Callable()) -> int:
	for k in frames:
		await physics_frame
		_look()
		if until.is_valid() and until.call():
			return k
	return frames


func run() -> void:
	Transit.animate = true
	var errands: Node = root.get_node("Errands")
	var naval: Node = root.get_node("Naval")
	var gen: Node = main.get_node("Generated")
	await wait(60)
	var dock: Node3D = boat._nearest_dock()
	var from: Vector3 = dock.get_meta("from")
	var to: Vector3 = dock.get_meta("to")
	var along := (to - from).normalized()

	# 1. Crew: signed on in the street, they walk to the ship, come over the rail and walk to their place. Never gone, never jumping.
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.island == gen.world.islands[0].name).slice(0, 2)
	for k in 2:
		folk[k].global_position = from + along * (3.0 + 2.0 * k) + Vector3.UP * 0.2
		folk[k].visible = true
		folk[k].set_physics_process(true)
		errands.sign_on(folk[k])
	player.global_position = boat.foot(0.0, dock) + Vector3.UP * 0.2
	await wait(30)
	_follow([player] + folk)
	player._toggle_boat(boat)
	var took: int = await watch(1200, func() -> bool: return player._boat == boat and folk[0].aboard and folk[1].aboard)
	check(player._boat == boat and folk.all(func(n: Node) -> bool: return n.aboard), "you and both of your crew are aboard after %.1f s" % (took / 60.0))
	for n: Node3D in folk:
		print(n.name, " aboard ", n.aboard, " action ", n.action, " at ", boat.to_local(n.global_position), " to ", boat.to_local(n.get_meta("order_at", Vector3.ZERO)), " coming ", errands.gangway.coming.get(n), " transit ", Transit.moving(n), " wall ", n.is_on_wall(), " doing ", n.doing, " phys ", n.is_physics_processing())
	await watch(120)
	print("furthest in a frame: ", worst.values(), " in sight all along: ", _seen.values())
	check(worst.values().max() < 8.0, "nobody moved quicker than legs can (%.1f m/s)" % worst.values().max())
	check(folk.all(func(n: Node3D) -> bool: return _seen[n] and n.visible and n.global_position.distance_to(boat.global_position) < 6.0), "and nobody was out of sight for a moment")

	# 2. Docking: turned the wrong way and a little off, she is hauled in and turned with real speeds; then you step off.
	boat._cast_off()
	boat.moored = false
	var side := along.cross(Vector3.UP).normalized()
	var berth: Dictionary = Fleet.berth_at(boat, dock)
	boat.global_position = Vector3(berth.pos.x, boat.global_position.y, berth.pos.z) + berth.side * 1.8
	boat.rotation.y = float(berth.to_sea) + PI + 0.6
	await wait(5)
	_follow([boat, player] + folk)
	var turned := 0.0
	var yaw := boat.rotation.y
	player.go_ashore()
	check(player._boat == boat and not boat.berthing.is_empty(), "E by the dock: the lines go over, and that is all")
	for k in 1500:
		await physics_frame
		_look()
		turned = maxf(turned, absf(wrapf(boat.rotation.y - yaw, -PI, PI)))
		yaw = boat.rotation.y
		if player._boat == null and boat.moored and boat.berthing.is_empty():
			break
	print("furthest in a frame: ", worst.values(), " turned ", turned)
	check(player._boat == null and boat.moored, "tied up, and you are ashore")
	check(worst[boat] < 2.0 and turned < 0.02, "she was hauled there: %.2f m/s and %.3f rad a frame at most" % [worst[boat], turned])
	check(worst[player] < 8.0 and folk.all(func(n: Node3D) -> bool: return worst[n] < 8.0), "and everybody with her")
	await watch(1800, func() -> bool: return not Transit.moving(player) and boat.moored and boat.berthing.is_empty() and Fleet.berth_at(boat, dock).sea)
	check(Fleet.berth_at(boat, dock).sea, "and the hands on the dock swing her round, bow to the open sea")
	var fin: Dictionary = Fleet.berth_at(boat, dock)
	check(Vector2(boat.global_position.x - fin.pos.x, boat.global_position.z - fin.pos.z).length() < 0.6, "she lies alongside (%.2f m off)" % Vector2(boat.global_position.x - fin.pos.x, boat.global_position.z - fin.pos.z).length())
	await watch(400)
	print(folk.map(func(n: Node3D) -> Array: return [n.aboard, _seen[n], worst[n], n.global_position]))
	check(folk.all(func(n: Node3D) -> bool: return not n.aboard and _seen[n] and worst[n] < 8.0 and n.global_position.y > -0.4), "your people came off after you, over the rail")

	# 3. Nobody flies: a jump ashore from far off ends in the water.
	var one: CharacterBody3D = folk[0]
	var start := one.global_position
	Transit.go(one, [Transit.leg(start + Vector3(30.0, 0.0, 0.0), "jump")])
	_follow([one])
	await watch(200, func() -> bool: return not Transit.moving(one))
	check(Vector2(one.global_position.x - start.x, one.global_position.z - start.z).length() < 4.5, "nobody jumps 30 m (%.1f)" % Vector2(one.global_position.x - start.x, one.global_position.z - start.z).length())
	one.global_position = start

	# 4. A ship you buy is another hull; your old one lies where she lay.
	var sign: Node3D = get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind") == "boatshop" and n.get_meta("dock") == String(dock.name))[0]
	var old := boat
	var lay := old.global_position
	player.coins = 10000000
	_follow([old])
	errands.buy_ready(sign, "sloop")
	await watch(30)
	var own: Node3D = Fleet.own(self)
	check(own != old and own.ship_class == "sloop" and old.ship_class == "boat" and old.global_position.distance_to(lay) < 0.1 and Fleet.yours(self).size() == 2, "you have two ships now; the old one hasn't moved")
	check(own.moored or own.hand != null, "the new one lies there, or somebody is sailing her in")
	own.sinking = 0.0  # both lost
	own._gone_under()
	old._gone_under()
	await wait(3)
	check(Fleet.own(self) == null and gen.get_node("Wrecks").list.size() == 2, "sunk is sunk")

	# 5. Nobody is stuck: an island lends a real boat of its own.
	var i: int = Fleet.lender(player, sign.global_position)
	var fishers: float = gen.order.Haven(i).fishers
	errands.borrow_boat(sign)
	await wait(3)
	own = Fleet.own(self)
	check(own != null and own.lent != "" and is_equal_approx(gen.order.Haven(i).fishers, fishers - 1.0), "a boat on loan, out of the island's own (%.0f -> %.0f)" % [fishers, gen.order.Haven(i).fishers])
	errands._pay_loan(sign, own)
	check(own.lent == "", "paid for: she is yours")
	own._gone_under()
	await wait(2)

	# 6. In the water far from land: somebody comes, hauls you up, and lands you.
	var out := to.normalized() * 1.0
	var sea := Vector3(0, -1.0, 0)
	for r in range(300, 3000, 60):
		sea = to + along * float(r)
		if errands.mates.coast(sea) > 260.0:
			break
	player.god = true
	player.global_position = Vector3(sea.x, -1.6, sea.z)
	player.velocity = Vector3.ZERO
	fishers = gen.order.Haven(i).fishers
	var ferry: Node3D = null
	for k in 3000:
		await physics_frame
		var some: Array = errands.ferries.boats("rescue")
		if not some.is_empty():
			ferry = some[0]
			break
	check(ferry != null and ferry.global_position.distance_to(player.global_position) > 200.0 and not load("res://src/view/sight.gd").watched(player, ferry.global_position), "somebody has seen you: a sail, far off (%.0f m)" % (ferry.global_position.distance_to(player.global_position) if ferry else -1.0))
	if ferry == null:
		return
	_follow([ferry])
	var near: int = await watch(9000, func() -> bool: return ferry.global_position.distance_to(player.global_position) < ferry.reach())
	check(near < 9000 and worst[ferry] < 11.0, "she sails to you (%.0f s, %.1f m/s)" % [near / 60.0, worst[ferry]])
	await wait(30)
	player._toggle_boat()
	await watch(400, func() -> bool: return player._boat == ferry)
	check(player._boat == ferry and not player.at_helm, "you are hauled aboard, on her deck, not at her wheel")
	player.take_helm()
	check(not player.at_helm, "and she isn't yours to steer")
	var home: int = await watch(16000, func() -> bool: return player._boat == null)
	check(home < 16000 and player.global_position.y > -0.5, "landed on a dock after %.0f s" % (home / 60.0))
	check(worst[ferry] < 11.0, "all of it under sail and on lines (%.1f m/s)" % worst[ferry])
	player.god = false
