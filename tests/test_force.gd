extends "res://tests/test_base.gd"
## Laws 2 and 5 in the world: blows, shots and balls stop at what stands between, and break it if they are strong enough; what
## breaks falls to pieces that can be taken, is written down, and is still broken when the place is built again.

const Force := preload("res://src/view/force.gd")
const Strength := preload("res://src/sim/strength.gd")
var gen: Node3D
var keeper: Node3D
var mid := Vector3.ZERO  ## a platform high over an island: nothing else is in the way


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "5")


func _thing(top: Node, what: String) -> Node3D:
	for b: Node in top.find_children("*", "StaticBody3D", true, false):
		if str(b.get_meta("thing", str(b.name))).to_lower().trim_prefix("deco_").trim_prefix("solid_").begins_with(what):
			return b
	return null


func _put(p: Dictionary) -> Node3D:
	gen.world.props.append(p)
	gen._build_props([p])
	return gen.get_node(str(p.name))


func run() -> void:
	await wait(10)
	gen = get_first_node_in_group("world_gen")
	keeper = gen.breakage
	var isl: Dictionary = gen.world.islands[2]
	mid = Vector3(isl.pos[0], 300.0, isl.pos[1])
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160, 1, 160)
	col.shape = box
	ground.add_child(col)
	main.add_child(ground)
	ground.global_position = mid + Vector3(0, -0.5, 0)
	player.global_position = mid + Vector3(0, 0.1, 40)
	await wait(20)
	await _things()
	await _walls()
	await _cannon()
	await _house()
	await _trees()
	_saved()


func _things() -> void:
	var stall := _put({"type": "stall", "name": "TestStall", "pos": [mid.x, mid.z], "y": mid.y, "rot": 0.0, "size": [3.4, 2.4, 2.0], "color": "#a07850", "roof": "#8a3a30"})
	await wait(3)
	var barrel := _thing(stall, "barrel")
	check(barrel != null, "the stall has a barrel")
	var key := Force.key_of(barrel, stall)
	var at := barrel.global_position + Vector3.UP * 0.5
	var blade := Strength.blow("cutlass")
	var v := Force.hit(barrel, at, Vector3.FORWARD, blade[0], "x", blade[1])
	check(v.state == "marked" and is_instance_valid(barrel), "one cut of a cutlass only marks it (%s)" % v.state)
	var axe := Strength.blow("axe")
	for k in 4:
		if is_instance_valid(barrel) and barrel.is_inside_tree():
			Force.hit(barrel, at, Vector3.FORWARD, axe[0], "x", axe[1])
	check(not is_instance_valid(barrel) or not barrel.is_inside_tree(), "an axe has it in pieces")
	var bits := get_nodes_in_group("piece")
	check(bits.size() >= 4, "its boards fall (%d pieces)" % bits.size())
	var worth := 0
	for b: Node in bits:
		worth += b.units
	check(worth == 1, "and are worth no more timber than was in it (%d)" % worth)
	await wait(120)
	check(bits.all(func(b: Node3D) -> bool: return b.global_position.y > mid.y - 0.3 and b.global_position.y < mid.y + 1.0), "they lie on the ground, not in it")
	var good: Node3D = bits.filter(func(b: Node) -> bool: return b.units > 0)[0]
	player.global_position = good.global_position + Vector3(0.6, 0.1, 0)
	await wait(5)
	check(keeper.pick(player) and int(player.bag.get("wood", 0)) == 1, "you can pick the timber up")
	# built again: still gone
	gen._rebuild("TestStall")
	keeper._rebuild_soon("TestStall")
	keeper.settle()
	await wait(2)
	var again: Node3D = gen.get_node("TestStall")
	check(again != stall and not again.find_children("*", "StaticBody3D", true, false).any(func(b: Node3D) -> bool: return Force.key_of(b, again) == key), "the stall built again has no barrel there")
	# nobody takes the pieces: the island has them
	keeper.piece("wood", mid + Vector3(3, 1, 3), Vector3.ZERO, "timber", 2)
	var region: Dictionary = gen.ledger[gen.world.islands[2].id if gen.world.islands[2].has("id") else "gen_2"]
	var had := float(region.market.timber)
	keeper.gather(keeper._pieces[-1])
	check(is_equal_approx(float(region.market.timber), had + 2.0), "what nobody takes is in the island's stores (%.1f -> %.1f)" % [had, region.market.timber])


## You, a wall, and somebody behind it.
func _walls() -> void:
	var who: Node3D = get_first_node_in_group("npc")
	who.set_physics_process(false)
	who.visible = true
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 3, 0.3)
	col.shape = box
	wall.add_child(col)
	main.add_child(wall)
	var here := mid + Vector3(20, 0.05, 20)
	player.global_position = here
	who.global_position = here + Vector3(0, 0, -1.4)
	wall.global_position = here + Vector3(0, 1.5, -0.7)
	player._model.rotation.y = 0.0
	await wait(4)
	var had: int = who.health.current
	player.swing(20.0, 2.2, 0.0, 1.0, false, "fists", "")
	check(who.health.current == had, "your fist does not reach through a wall")
	who._swing_at = player
	who._attack_kind = "punch"
	who.look_at(player.global_position)
	var mine: int = player.health.current
	who._finish_attack()
	check(player.health.current == mine, "nor does theirs")
	who._attack_kind = "heavy"
	who._swing_at = player
	who._finish_attack()
	check(player.health.current == mine, "nor a heavy one")
	var Fighter: GDScript = load("res://src/view/npcs/fighter.gd")
	var f: RefCounted = who._fighter()
	f.finish("whirl", player, 10.0)
	check(player.health.current == mine, "nor a whirl")
	Force.blast(here + Vector3(0, 1.0, 1.0), 4.0, 0.0, 50.0, "player", player, func(n: Node3D, harm: float) -> void: n.take_hit(int(harm), here, 1.0))
	check(who.health.current == had, "a blast on this side does not hurt whoever is behind it")
	check(not player.stealth.Reach.hand(player, here, who.global_position), "nor can a hand reach a purse")
	wall.global_position += Vector3(0, 50, 0)
	await wait(2)
	who._attack_kind = "punch"
	player.swing(20.0, 2.2, 0.0, 1.0, false, "fists", "")
	check(who.health.current < had, "with the wall away it lands")
	had = who.health.current
	who.global_position = here + Vector3(0, 3.4, -1.0)
	await wait(1)
	player.swing(20.0, 2.2, -1.0, 1.0, false, "fists", "")
	check(who.health.current == had, "and not on somebody a storey higher")
	wall.queue_free()
	# a stone: it flies, and stops at what it meets
	who.global_position = here + Vector3(0, 0.05, -6)
	var stone: Node3D = load("res://src/view/player/thrown.gd").new()
	main.add_child(stone)
	var fence := StaticBody3D.new()
	fence.add_child(CollisionShape3D.new())
	fence.get_child(0).shape = box
	main.add_child(fence)
	fence.global_position = here + Vector3(0, 1.5, -3)
	await wait(2)
	var heard := [Vector3.INF]
	stone.landed = func(p: Vector3) -> void: heard[0] = p
	stone.fly(player, "stone", {"kind": "stone", "damage": 5, "speed": 16.0}, here + Vector3.UP * 1.5, who.global_position + Vector3.UP)
	had = who.health.current
	await wait(60)
	check(who.health.current == had and heard[0].is_finite() and absf(heard[0].z - fence.global_position.z) < 0.5, "a thrown stone stops at a fence and is heard there (%s)" % heard[0])
	fence.queue_free()
	who.set_physics_process(true)


func _fire(at: Vector3, way: Vector3, damage: int) -> void:
	var ball: Node3D = load("res://src/view/cannonball.gd").new()
	ball.damage = damage
	main.add_child(ball)
	ball.global_position = at
	ball.velocity = way * 45.0
	ball._age = 0.3
	for k in 90:
		await wait(1)
		if not is_instance_valid(ball):
			return


func _cannon() -> void:
	var here := mid + Vector3(-40, 0, 0)
	var wall := _put({"type": "wall", "name": "TestWall", "from": [here.x, here.z - 10], "to": [here.x, here.z + 10], "y": mid.y, "height": 4.0, "thick": 1.0, "color": "#8d8576"})
	await wait(3)
	var shots := 0
	while shots < 20 and not gen.broken.get("TestWall", {}).has("gaps"):
		await _fire(here + Vector3(20, 1.6, 0.5), Vector3.LEFT, 30)
		shots += 1
	keeper.settle()
	await wait(3)
	check(shots in range(5, 17), "round shot breaches a town wall in some ten hits (%d)" % shots)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var through: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(here + Vector3(6, 1.6, 0.5), here + Vector3(-6, 1.6, 0.5), 1))
	var beside: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(here + Vector3(6, 1.6, 7.5), here + Vector3(-6, 1.6, 7.5), 1))
	check(through.is_empty() and not beside.is_empty(), "there is a gap where it was hit, and the rest stands")
	# a ball hurts you too
	player.global_position = here + Vector3(6, 0.05, 30)
	player.health.current = player.health.maximum
	await wait(5)
	await _fire(player.global_position + Vector3(14, 1.1, 0), Vector3.LEFT, 20)
	check(player.health.current < player.health.maximum, "a cannonball hits you as it hits anybody (%d of %d)" % [player.health.current, player.health.maximum])
	player.health.current = player.health.maximum
	var bench := _put({"type": "bench", "name": "TestBench", "pos": [here.x + 6, here.z + 40], "y": mid.y, "rot": 0.0})
	await wait(2)
	await _fire(bench.global_position + Vector3(12, 0.45, 0), Vector3.LEFT, 12)
	await wait(2)
	check(not is_instance_valid(bench), "and a bench is matchwood")
	Force.blast(here + Vector3(6, 0.4, 45), 0.1, 1.0, 0.0, "x", main.get_node("Player"))


func _house() -> void:
	var here := mid + Vector3(40, 0, 0)
	var house := _put({"type": "house", "name": "GenHouseTest1", "pos": [here.x, here.z], "y": mid.y, "rot": 0.0, "size": [9.0, 6.8, 7.0], "floors": 2, "color": "#c9b79a", "roof": "#b5523b", "roof_style": "pitched", "clutter": false})
	await wait(3)
	var mine: Node3D = get_first_node_in_group("npc")
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var line := PhysicsRayQueryParameters3D.create(here + Vector3(3.4, 1.7, -20), here + Vector3(3.4, 1.7, 0), 1)
	check(absf(space.intersect_ray(line).position.z - (here.z - 3.5)) < 0.1, "the back wall is solid")
	await _fire(here + Vector3(3.4, 1.7, -20), Vector3.BACK, 30)
	check(gen.broken.get("GenHouseTest1", {}).get("holes", []).size() == 1, "a ball leaves a hole in a house")
	for k in 200:
		await wait(1)
		if keeper._jobs.is_empty():
			break
	await wait(3)
	var high: float = mid.y + float(gen.broken.GenHouseTest1.holes[0][2])
	line.from.y = high
	line.to.y = high
	var in_: Dictionary = space.intersect_ray(line)
	check(in_.is_empty() or in_.position.z > here.z - 3.0, "you can see and shoot through it (%s)" % str(in_.get("position")))
	var arr: Dictionary = gen.Facade.arrays(gen.as_it_stands(gen.prop_called("GenHouseTest1")[0]), 0.3, 3.4, Vector2(1.6, 2.4), 0)
	var whole: Dictionary = gen.Facade.arrays(gen.prop_called("GenHouseTest1")[0], 0.3, 3.4, Vector2(1.6, 2.4), 0)
	check((arr.wall[Mesh.ARRAY_VERTEX] as PackedVector3Array) != (whole.wall[Mesh.ARRAY_VERTEX] as PackedVector3Array), "and the wall you see has it")
	# enough of them and it comes down on whoever is in it
	mine.set_physics_process(false)
	mine.global_position = here + Vector3(1, 0.2, 0)
	player.home = "GenHouseTest1"
	player.stash = {"GenHouseTest1": {"meal": 2}}
	await wait(2)
	var shots := 1
	while shots < 40 and not gen.ruins.has("GenHouseTest1"):
		gen.struck(gen.get_node("GenHouseTest1"), 30.0, false, here + Vector3(-3, 5.0, -3.5), Vector3.BACK)
		shots += 1
	keeper.settle()
	await wait(3)
	check(gen.ruins.has("GenHouseTest1") and gen.get_node("GenHouseTest1").has_meta("ruin"), "%d balls bring it down, your own house too" % shots)
	check(not is_instance_valid(mine) or mine.get("dead") == true, "whoever was in it is dead")
	check(player.stash.is_empty() and player.dropped.any(func(d: Dictionary) -> bool: return d.id == "meal"), "what was in your chest lies in the rubble")
	player.home = ""


func _trees() -> void:
	var isl: Dictionary = gen.world.islands[0]
	player.global_position = Vector3(isl.pos[0], 60, isl.pos[1])
	var ground: RefCounted = gen.terrain.terrain
	var tree := {}
	var chunk: Node3D
	for r in range(40, int(isl.radius), 30):
		for a in 12:
			var p := Vector2(isl.pos[0], isl.pos[1]) + Vector2.from_angle(a * TAU / 12.0) * r
			if ground.height(p.x, p.y) < 3.0:
				continue
			gen.terrain.stand_on(p)
			var key := Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))
			chunk = gen.terrain._chunks.get(key)
			if chunk == null:
				continue
			for c: Node in chunk.get_children():
				if c.has_meta("grown") and not c.get_meta("grown").stone and float(c.get_meta("grown").r) > 0.2:
					tree = c.get_meta("grown")
			if not tree.is_empty():
				break
		if not tree.is_empty():
			break
	check(not tree.is_empty(), "there is a tree on the island")
	if tree.is_empty():
		return
	player.global_position = Vector3(tree.x + 6.0, float(tree.y) + 3.0, tree.z)
	await wait(4)
	var at := Vector3(tree.x, float(tree.y) + 1.0, tree.z)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(2.0, 0, 0), at, 1))
	check(not hit.is_empty() and Force.what(hit.collider, hit.position, int(hit.shape)).what == "tree", "a blow finds the tree on its ground")
	var axe := Strength.blow("axe")
	var blows := 0
	while blows < 60 and not load("res://src/sim/flora.gd").gone.has(tree.key):
		Force.hit(hit.collider, hit.position, Vector3.LEFT, axe[0], "x", axe[1], int(hit.shape))
		blows += 1
	check(blows in range(6, 40), "an axe fells it in %d blows" % blows)
	check(keeper._falling.size() == 1, "it falls (it does not vanish)")
	for k in 1200:
		await wait(1)
		if keeper._falling.is_empty():
			break
	var logs: Array = gen.broken._logs
	check(logs.size() == 1 and get_nodes_in_group("log").size() == 1, "and lies there as a trunk")
	check(keeper._stumps.has(tree.key), "its stump stays")
	var Flora: GDScript = load("res://src/sim/flora.gd")
	var origin := Vector2(floori(tree.x / 64.0) * 64.0, floori(tree.z / 64.0) * 64.0)
	var grows: Array = Flora.scatter(ground, 0, gen.terrain._biomes[0], origin, 64.0)
	check(not grows.any(func(p: Dictionary) -> bool: return Flora.key(p.x, p.z) == tree.key), "the island's woods are one tree fewer")
	if not logs.is_empty():
		var units := int(logs[0].units)
		keeper.cut_up(get_first_node_in_group("log"))
		var got := 0
		for b: Node in keeper._pieces:
			if is_instance_valid(b) and b.good == "timber" and b.age() < 2.0:
				got += b.units
		check(got == units and units > 0, "cut up it gives its timber (%d)" % got)


func _saved() -> void:
	var state: Dictionary = JSON.parse_string(JSON.stringify(gen.order_state()))
	var was: Dictionary = gen.broken.duplicate(true)
	gen.broken = {}
	load("res://src/sim/flora.gd").gone = {}
	gen.load_order(state)
	keeper.settle()
	check(str(gen.broken.get("TestWall", {}).get("gaps")) == str(was.TestWall.gaps) and gen.broken._flora.gone.size() == was._flora.gone.size() and gen.ruins.has("GenHouseTest1"), "all of it is in the save")
	check(load("res://src/sim/flora.gd").gone.size() == was._flora.gone.size(), "and the felled tree is still felled")
	gen.load_order({"broken": {"x": 5, "_logs": "no", "y": {"i": 0, "parts": {"a": "b"}}, "_flora": {"gone": {"k": [1]}}, "_ground": [[1, 2]]}})
	check(gen.broken.size() >= 1 and gen.broken._logs.is_empty(), "a broken save of broken things breaks nothing")
