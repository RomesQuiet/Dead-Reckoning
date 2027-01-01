extends "res://tests/test_base.gd"
## The deeds of a story with the world really running (src/view/stories.gd): somebody runs from you, a captive walks home behind you,
## toughs guard a place and come for you when they see you, the chest is inside the house, the box lies under water.

var S: Node
var gen: Node
var world: Node
var home: Dictionary


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func ground(at: Vector2) -> Vector3:
	return Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 0.5, at.y)


func go(at: Vector2) -> void:
	gen.terrain._settled_at = Vector2(INF, INF)
	gen.terrain.stream_around(at, 40)
	gen.stream_props(at, 100000)
	player.global_position = ground(at)
	player.velocity = Vector3.ZERO


## A story of ours, at this scene.
func at_scene(id: String, crew := false) -> Dictionary:
	S.forget()
	player.stories.clear()
	var folk: Array = S._folk(home.name).filter(func(n: Node) -> bool: return not n.role in ["mentor", "brute"])
	var list: Array = []
	var s := {}
	for giver: Node in folk:  # (not everybody has a story with these people in it)
		list.clear()
		S._made.clear()
		S._add(list, home.name, "beaten", id, giver, {}, -1, Vector2(home.towns[0].pos[0], home.towns[0].pos[1]))
		s = S.story_of(list[0])
		if not s.is_empty():
			break
	S.begin(s)
	s = player.stories[list[0].key]
	s.used = []
	s.then = id
	s.act = 2
	S._next(s)
	return s


## A step of `far` metres from there that a person can walk, as near to the way `to` as the hill allows.
func step(from: Vector2, to: Vector2, far: float) -> Vector2:
	var best := from + to * far
	var most := -INF
	for k in 24:
		var way := Vector2.from_angle(k * TAU / 24.0)
		var ok := true
		for m in int(far):
			var a: float = gen.terrain.terrain.height(from.x + way.x * m, from.y + way.y * m)
			var b: float = gen.terrain.terrain.height(from.x + way.x * (m + 1), from.y + way.y * (m + 1))
			ok = ok and absf(a - b) < 0.7 and b > 0.0
		if ok and way.dot(to) > most:
			most = way.dot(to)
			best = from + way * far
	return best


func ticks(seconds: float) -> void:
	for i in int(seconds):
		await wait(60)
		S.tick()


func run() -> void:
	await wait(40)
	S = root.get_node("Errands").stories
	gen = main.get_node("Generated")
	world = root.get_node("World")
	root.get_node("Errands").set_process(false)
	player.god = true
	player.guide.over = true
	home = gen.world.islands.filter(func(i: Dictionary) -> bool: return S._folk(i.name).size() >= 14)[0]
	var mid := Vector2(home.towns[0].pos[0], home.towns[0].pos[1])
	world.clock.minutes = 1440.0 + 11.0 * 60.0

	# the chase
	var s := at_scene("bolt")
	check(s.scene.id == "bolt", "a chase (%s)" % s.scene.goal)
	var who: Node3D = S._who(s.cast.stranger.id)
	go(Vector2(who._home.x, who._home.z) + Vector2(4, 0))
	await wait(90)
	player.global_position = who.global_position + Vector3(4, 0.3, 0)
	var from := who.global_position
	await ticks(1.0)
	for k in 6:
		if S._run.has(s.key):
			break
		player.global_position = who.global_position + Vector3(4, 0.3, 0).rotated(Vector3.UP, k)
		await ticks(1.0)
	check(S._run.has(s.key), "they see you and run")
	from = who.global_position
	var far := 0.0
	for k in 5:
		await ticks(1.0)
		far = maxf(far, who.global_position.distance_to(from))
		player.global_position = who.global_position + (player.global_position - who.global_position).normalized() * 6.0 + Vector3(0, 0.2, 0)
	check(far > 6.0, "really run (%.0f m)" % far)
	player.global_position = who.global_position + Vector3(1.2, 0.2, 0)
	await ticks(2.0)
	var box: Node = root.get_node("Errands")._box()
	check(box.is_open() and s.scene.id == "bolt", "a hand on them ends it")
	box.choose(0)
	check(s.scene.id == "sunk_box" and gen.terrain.terrain.height(s.scene.x, s.scene.z) < -2.4, "...and leads on: a box under %.1f m of water" % (-0.4 - gen.terrain.terrain.height(s.scene.x, s.scene.z)))
	go(Vector2(s.scene.x + 3.0, s.scene.z))
	await ticks(2.0)
	var node: Variant = S._clues.get(s.key)
	check(is_instance_valid(node) and absf(node.global_position.y - gen.terrain.terrain.height(s.scene.x, s.scene.z)) < 0.5, "it lies on the bottom")

	# the captive, watched by toughs
	s = at_scene("free_witness")
	var at := Vector2(s.scene.x, s.scene.z)
	who = S._who(s.cast.witness.id)
	go(at + Vector2(60, 0))
	await ticks(3.0)
	var guards: Array = S._guards.get(s.key, [])
	check(guards.size() == 3 and guards.any(func(n: Node3D) -> bool: return S._way.has(n.id)), "hired hands set out for it: nobody is put there in a moment (law 3)")
	var due := 0.0
	for w: Dictionary in S._way.values():
		due = maxf(due, w.due)
	world.clock.minutes = maxf(world.clock.minutes, due + 1.0)  # (the time the walk takes)
	await ticks(3.0)
	check(guards.size() == 3 and guards.all(func(n: Node3D) -> bool: return Vector2(n.global_position.x, n.global_position.z).distance_to(at) < 14.0), "three rough people of the island stand there (%d)" % guards.size())
	check(Vector2(who.global_position.x, who.global_position.z).distance_to(at) < 6.0, "and the one they hold")
	player.global_position = ground(at + Vector2(9, 0))
	for k in 6:
		for n: Node3D in guards:
			n.look_at(Vector3(player.global_position.x, n.global_position.y, player.global_position.z), Vector3.UP)
		await ticks(1.0)
		if guards.any(func(n: Node3D) -> bool: return n.hunts):
			break
	check(guards.any(func(n: Node3D) -> bool: return n.hunts), "seen: they come for you")
	node = S._clues.get(s.key)
	if is_instance_valid(node):
		S.look(node)
	check(s.scene.id == "free_witness" and not box.is_open(), "nobody lets you cut ropes while they are at you")
	for n: Node3D in guards:
		n.give_up(player)
	player.global_position = who.global_position + Vector3(1.2, 0.2, 0)
	await ticks(1.0)
	S.look(S._clues[s.key])
	check(box.is_open(), "they are down: you cut the ropes")
	box.choose(0)
	check(s.scene.id == "walk_home" and who.following, "and they come with you")
	var way := (mid - at).normalized()
	for k in 14:
		player.global_position = ground(step(Vector2(who.global_position.x, who.global_position.z), way, 7.0))
		await ticks(1.0)
	check(Vector2(who.global_position.x, who.global_position.z).distance_to(at) > 15.0, "on their own feet (%.0f m on)" % Vector2(who.global_position.x, who.global_position.z).distance_to(at))

	# the chest is in the house
	s = at_scene("open_house")
	go(Vector2(s.scene.x, s.scene.z))
	await ticks(2.0)
	node = S._clues.get(s.key)
	check(is_instance_valid(node), "there is something to find")
	if is_instance_valid(node):
		var chest := INF
		for c: Node3D in get_nodes_in_group("interactable"):
			if c.get_meta("kind", "") == "chest":
				chest = minf(chest, c.global_position.distance_to(node.global_position))
		check(chest < 1.2, "in a chest indoors (%.1f m from it)" % chest)
