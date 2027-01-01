extends "res://tests/test_base.gd"
## Stealth (ADR-012): eyes in front only, dark and grass and crouching hide you, steps are heard, only wrong things matter; purses,
## sleepers, carrying, chests, counters; being told to get out, being caught, being searched for and given up on.

const Stealth := preload("res://src/sim/stealth.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func tap_attack() -> void:
	Input.action_press("attack")
	await wait(3)
	Input.action_release("attack")
	await wait(3)


func run() -> void:
	# --- pure
	check(Stealth.sight(8.0, 1.0, 1.0, false, 0.0, 3.0) > 0.7 and Stealth.sight(8.0, -0.8, 1.0, false, 0.0, 3.0) == 0.0, "plain as day in front of them, nothing behind their back")
	check(Stealth.sight(10.0, 1.0, 0.16, true, 0.0, 1.0) < 0.05 and Stealth.sight(3.0, 1.0, 0.16, true, 0.0, 1.0) > 0.2, "crouched in the dark they miss you at 10 m, not at 3")
	check(Stealth.sight(6.0, 1.0, 1.0, true, 0.85, 1.0) < 0.05 and Stealth.sight(6.0, 1.0, 1.0, false, 0.85, 1.0) > 0.4, "high grass hides who crouches in it")
	check(Stealth.light(1.0, 1.5, false, 0.0) > 0.8 and Stealth.light(1.0, 40.0, false, 0.0) < 0.2, "a lamp gives you away at night")
	check(Stealth.noise(2.0, true, "grass", 0.0) < 2.0 and Stealth.noise(7.0, false, "wood", 0.0) > 15.0 and Stealth.noise(0.0, false, "wood", 0.0) == 0.0, "running on boards is loud, creeping through grass is not")
	var a := 0.0
	var t := 0.0
	while a < 1.0:
		a = Stealth.alert(a, 0.8, 0.2, false)
		t += 0.2
	check(t > 0.4 and t < 1.5, "a clear look and they are sure in %.1f s" % t)
	check(Stealth.unfelt({"cunning": 0.3}, true, 5, 10, 0.7) and not Stealth.unfelt({"cunning": 1.0}, false, 0, 0, 0.7), "the busy feel less than the sly")

	# --- in the world
	var gen: Node = main.get_node("Generated")
	var s: RefCounted = player.stealth
	await wait(120)
	var someone: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.role not in ["soldier", "mentor", "trader"] and not n.following and float(n.power) < 2.0)
	check(someone.size() > 2, "people about (%d)" % someone.size())
	var n: Node3D = someone[0]
	var open := Vector3(player.global_position.x, 0, player.global_position.z)
	for o: Node3D in get_nodes_in_group("npc"):  # only this one here
		if o != n and o != someone[1]:
			o.set_physics_process(false)
			o.global_position += Vector3(0, 0, 400)
	someone[1].set_physics_process(false)
	n.set_physics_process(true)
	n.pastime.stop(n)
	var stand := func(behind: bool, d: float) -> void:
		n.velocity = Vector3.ZERO
		n.rotation.y = 0.0
		n.attention.left = 0.0
		player.global_position = n.global_position + n.global_basis.z * (d if behind else -d) + Vector3.UP * 0.05
		player._model.global_rotation.y = 0.0 if behind else PI
		player.velocity = Vector3.ZERO
	var town: Dictionary = gen.world.islands[0].towns[0]
	for k in 24:  # open ground: nothing between them and you
		var q := Vector3(town.pos[0], 0, town.pos[1]) + Vector3(cos(k * 0.6), 0, sin(k * 0.6)) * (float(town.radius) + 12.0 + k)
		n.global_position = Vector3(q.x, gen.terrain.terrain.height(q.x, q.z) + 0.1, q.z)
		await wait(2)
		stand.call(false, 4.0)
		s.light = 1.0
		s._cover = 0.0
		if s.seen_by(n) > 0.0 and q.y < 40.0 and n.global_position.y > 1.0:
			break
	s.light = 1.0
	s._cover = 0.0
	stand.call(true, 1.3)
	check(s.seen_by(n) == 0.0 and not n.sees_you(), "behind their back you are nobody")
	stand.call(false, 4.0)
	check(s.seen_by(n) > 0.5 and n.sees_you(), "in front of them they know you (%.2f)" % s.seen_by(n))
	# a purse
	stand.call(true, 1.3)
	s.crouched = true
	check(s.mark() == n and s.prompt() != "", "crouched behind them: \"%s\"" % s.prompt())
	n.coins = 1000.0
	var had: int = player.coins
	var got: int = s.purse(n, 0.0)
	check(got > 0 and player.coins == had + got and is_equal_approx(n.coins + preload("res://src/view/chests.gd").coins(get_first_node_in_group("world_gen")), 1000.0 - got), "what they have on them (the rest is at home), no others' (%d)" % got)
	check(n.memory.opinion_of("player") >= 0.0 and s._done(n), "they felt nothing; once a day is enough")
	# caught with your hand in it
	s._names.clear()
	stand.call(true, 1.3)
	s.crouched = true
	var rep: Dictionary = player.reputation.duplicate()
	stand.call(true, 1.3)
	s.purse(n, 1.0)
	check(n._bubble_left > 0.0 and n.memory.has("stole_from_us"), "felt it: they turn and shout (\"%s\")" % n._bubble.text)
	check(player.reputation != rep or root.get_node("Errands").law_of(n.island) == "", "and the law hears of it")
	# asleep
	n.memory.entries.clear()
	s.minds.clear()
	n.set_physics_process(true)
	n.pastime.stop(n)
	stand.call(true, 1.3)
	s.crouched = true
	s.wrong = ""
	s.hands_left = 0.0
	var whole: int = n.health.current
	check(s.takedown() and n.bound and not n.dead and n.health.current == whole, "from behind: tied and gagged without a blow, and not a scratch on them")
	s.crouched = true  # (2026-12-29: a takedown by the attack key left you unable to walk for good)
	player._wishes.attack = 0.0
	await tap_attack()
	check(player._wishes.has("attack"), "...and you can still move afterwards")
	check(not n.memory.has("beat_me_up") and n.memory.opinion_of("player") >= 0.0, "and they never saw who")
	s.pick_up(n)
	await wait(20)
	check(s.carrying == n and n.global_position.distance_to(player.global_position) < 1.6 and s.wrong in ["body", "hands"] and s.speed_mult() < 1.0, "over your shoulder, slowly, and nobody should see it")
	s.put_down()
	check(s.carrying == null, "put down")
	# heard, looked for, given up
	var m: Node3D = someone[1]
	m.set_physics_process(true)
	m.global_position = player.global_position + Vector3(9, 0.2, 0)
	m.pastime.stop(m)
	await wait(10)
	m.rotation.y = -PI / 2.0  # looking away
	m.attention.left = 0.0
	s.minds.clear()
	s.heard(player.global_position, 14.0, true)
	s.heard(player.global_position, 14.0, true)
	check(s.minds.has(m) and s.minds[m].a > 0.6 and m.has_meta("search"), "a noise: they come to look (%.2f)" % float(s.minds.get(m, {}).get("a", 0.0)))
	await wait(75)
	check(m.action == "search", "and walk over (%s, %s)" % [m.action, str(s.minds.get(m, {}))])
	player.global_position += Vector3(0, 0, 60)
	s.wrong = ""
	for i in 60:
		if s.minds.has(m):
			s.minds[m].left -= 0.5
			s._mind(m, s.minds[m], s.minds[m].a, 0.2)
	check(not m.has_meta("search"), "nothing there: they let it be")
	# a chest and a counter
	var homes: Array = get_nodes_in_group("interactable").filter(func(c: Node3D) -> bool: return c.get_meta("kind", "") == "chest" and not s.household(c.get_parent()).is_empty())
	check(not homes.is_empty(), "houses with people have chests (%d)" % homes.size())
	if not homes.is_empty():
		var folk: Array = s.household(homes[0].get_parent())
		var sum: float = folk.reduce(func(x: float, o: Node3D) -> float: return x + o.coins, 0.0)
		var took: int = s.chest(homes[0])
		var left: float = folk.reduce(func(x: float, o: Node3D) -> float: return x + o.coins, 0.0)
		check(absf(sum - left - took) < 1.0, "a chest holds what the household has (%d of %d)" % [took, int(sum)])
		check(s.chest(homes[0]) == 0, "and is empty after")
	var stall: Array = get_nodes_in_group("prop").filter(func(c: Node3D) -> bool: return str(c.name).contains("Stall"))
	if not stall.is_empty():
		var bag: int = player.bag.values().reduce(func(x: int, v: Variant) -> int: return x + int(v), 0)
		var what: String = s.take_from(stall[0])
		check(int(player.bag.get(what, 0)) >= 1 and player.bag.values().reduce(func(x: int, v: Variant) -> int: return x + int(v), 0) == bag + int(root.get_node("Errands").items.items[what].get("pack", 1)), "something off the counter (%s)" % what)
	# crouching
	s.crouched = false
	Input.action_press("crouch")
	await wait(2)
	Input.action_release("crouch")
	check(s.crouched and s.speed_mult() < 0.5, "C: down, and slower")
	Input.action_press("sprint")
	await wait(2)
	Input.action_release("sprint")
	check(not s.crouched, "running stands you up")
	var st: Dictionary = player.save_state()
	check(int(st.stealth.practice) == s.practice and s.practice > 0, "practice is saved")
