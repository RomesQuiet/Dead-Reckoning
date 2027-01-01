extends "res://tests/test_base.gd"
## Law 6 (ADR-023): NPCs can do every single thing the player can, with things: a bag filled out of real stores, eating, binding a
## wound, going through pockets, picking up what lies about, a hand in a purse, knives and grenades, shots they really have. What
## changes hands is the same before and after.

const Bag := preload("res://src/view/npcs/bag.gd")
const Chore := preload("res://src/view/npcs/chore.gd")
const Books := preload("res://src/sim/books.gd")
var gen: Node
var errands: Node


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "5")
	scene_path = "res://src/view/main.tscn"


## Every unit of a good: in the stores, in the bags of people, in yours, and lying about (the weapons in hands aside).
func _all(good: String) -> float:
	var sum := 0.0
	for r: Dictionary in gen.ledger.values():
		sum += Books.stock(r, good)
	var bags: Array = [player.bag]
	for n: Node in get_nodes_in_group("npc"):
		bags.append(n.bag)
	for d: Dictionary in player.dropped:
		bags.append({d.id: d.n})
	for b: Dictionary in bags:
		for id: String in b:
			var m := Bag.matter(errands.items, id)
			if not m.is_empty() and m[0] == good:
				sum += float(m[1]) * int(b[id])
	return sum


func _still(n: Node3D, at: Vector3) -> void:
	n.set_physics_process(true)
	n.global_position = at
	n._home = at
	n._routine = []
	n.doing = "work"
	n.velocity = Vector3.ZERO
	n.errands = []
	n.pastime.stop(n)
	n._set_action("idle")


func _until(what: Callable, frames := 600) -> bool:
	for k in frames:
		if what.call():
			return true
		await wait(1)
		paused = false
	return what.call()


func run() -> void:
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	await settled()
	player.god = true
	player.guide.over = true
	player.xp = 100000
	gen.get_node("OwnWill").set_process(false)
	var folk: Array = []
	for n: Node3D in get_nodes_in_group("npc"):
		if n._stats.has("home") and n.can_talk() and not str(n.name) in ["StartMentor", "StartBrute"] and not n.role in ["trader", "navigator", "soldier"]:
			folk.append(n)
	check(folk.size() >= 4, "people about (%d)" % folk.size())
	for n: Node3D in folk.slice(4):
		n.set_physics_process(false)
	var a: Node3D = folk[0]
	var b: Node3D = folk[1]
	var c: Node3D = folk[2]
	var here: Vector3 = player.global_position
	var ground := func(x: float, z: float) -> Vector3: return Vector3(here.x + x, gen.terrain.terrain.height(here.x + x, here.z + z) + 0.1, here.z + z)

	# --- the bag: out of the stores, and back
	var goods := ["food", "cloth", "iron", "timber"]
	var was := goods.map(_all)
	for n: Node3D in get_nodes_in_group("npc"):
		Bag.open(n)
	var held: int = get_nodes_in_group("npc").reduce(func(s: int, n: Node) -> int: return s + n.bag.values().reduce(func(x: int, y: int) -> int: return x + y, 0), 0)
	check(held > 0, "people have things on them (%d)" % held)
	var now := goods.map(_all)
	check(range(4).all(func(k: int) -> bool: return absf(now[k] - was[k]) < 0.01), "all of it out of the stores: every unit still there")
	a.bag.fish = 2
	var full: float = _all("food")
	var state: Dictionary = a.save_state()
	check(int(state.bag.fish) == 2 and state.bag_from != "", "their bag is in the save")
	Bag.close(a)
	check(a.bag.is_empty() and absf(_all("food") - full) < 0.01, "a stranger back in the crowd: into the stores again")
	a.load_state(state)
	check(Bag.count(a, "fish") == 2, "...and out of the save")
	a.bag.fish = 0
	a.bag.erase("fish")

	# --- a save: what a stranger has on them lies in the stores again (they are made anew), what those you know have stays theirs
	gen.population.Finish()
	var row := -1
	for i: Dictionary in gen.world.islands:
		var some: Array = gen.population.Pick(i.name, 1, 5)
		if row < 0 and not some.is_empty():
			row = some[0]
	var face: Node3D = gen._spawn(row, player.global_position + Vector3(6, 0.5, 6))
	var region: Dictionary = gen.region_of(face)
	var cloth := Books.stock(region, "cloth")
	face.bag_from = region.name
	Books.draw(region, "cloth", 6.0)
	face.bag = {"bandage": 2}
	var saved: Dictionary = gen.ledger_state().values().filter(func(r: Dictionary) -> bool: return r.name == region.name)[0]
	check(absf(Books.stock(saved, "cloth") - cloth) < 0.01 and absf(Books.stock(region, "cloth") - cloth + 6.0) < 0.01, "saved, a stranger's bandages are cloth in the island's stores")
	gen._despawn(row)
	check(absf(Books.stock(region, "cloth") - cloth) < 0.01, "...and so they are when the stranger is a face in the crowd again")

	# --- a wound, and something to bind it with
	_still(a, ground.call(4, 0))
	_still(b, ground.call(9, 0))
	_still(c, ground.call(4, 12))
	a.bag = {"bandage": 1}
	a.health.current = int(a.health.maximum * 0.4)
	var hurt: int = a.health.current
	check(await _until(func() -> bool: return a.health.current > hurt + 5), "hurt, they see to it: %d -> %d of %d" % [hurt, a.health.current, a.health.maximum])
	check(Bag.count(a, "bandage") == 0 and a.has_meta("bandaged"), "...with their own bandage, and it is used up")
	a.health.current = a.health.maximum
	a.needs.hunger = 0.9
	a.bag = {"meal": 1}
	a._set_action("idle")
	check(gen.get_node("OwnWill").ask(a, player) == "eat", "hungry, with a meal in the bag: they eat")
	check(await _until(func() -> bool: return a.bag.is_empty()) and a.needs.hunger < 0.5, "...it is gone, and so is the hunger (%.2f)" % a.needs.hunger)

	# --- through the pockets of whoever they beat
	a.traits.greed = 0.9
	a._stats.traits.greed = 0.9
	a.weapon = ""
	b.weapon = "cutlass"
	b.bag = {"bandage": 2}
	b.coins = 120.0
	var coins: float = a.coins + b.coins
	a.power = 1.0
	b.Mortal.give_up(b, a, true)
	check(a.trained > 0.0 and a.power > a._own_power, "the winner has learned from it (power %.2f -> %.2f)" % [a._own_power, a.power])
	check(await _until(func() -> bool: return b.coins < 1.0), "...walks over and empties their pockets")
	check(absf(a.coins + b.coins - coins) < 0.01 and Bag.count(a, "bandage") == 2, "coins and things: what one lost the other has")
	check(a.weapon != "" or Bag.count(a, "cutlass") == 1 or player.dropped.any(func(d: Dictionary) -> bool: return d.id == "cutlass"), "...and the blade (it lies there, or it is theirs)")
	b.given_up = false

	# --- what lies about
	var Drops: GDScript = load("res://src/view/drops.gd")
	a.weapon = ""
	a.born_weapon = "knife"
	player.dropped.clear()
	_still(a, ground.call(4, 0))
	player.bag.knife = 1
	Drops.left(player, "knife", 1, ground.call(9, 1), "")
	player.bag.erase("knife")
	await wait(3)
	check(gen.get_node("OwnWill").ask(a, player) == "pick", "a knife on the ground: they go for it")
	check(await _until(func() -> bool: return a.weapon == "knife") and player.dropped.is_empty(), "...and have it; it no longer lies there")
	a.traits.greed = 0.1
	a.traits.honesty = 0.95
	_still(a, ground.call(9, 0))
	Drops.left(player, "bandage", 1, ground.call(12, 1), "player")
	await wait(3)
	check(gen.get_node("OwnWill").ask(a, player) == "pick" and a.has_meta("brings"), "an honest one finds what you lost")
	check(await _until(func() -> bool: return player.bag.get("bandage", 0) == 1, 1200), "...and brings it to you")

	# --- a hand in a purse
	_still(a, ground.call(4, 0))
	_still(b, ground.call(6, 0))
	a.traits.honesty = 0.1
	a.traits.greed = 0.9
	a.coins = 10.0
	b.coins = 400.0
	b.health.current = b.health.maximum
	check(Chore.steal(a, b, 0.0) > 0 and absf(a.coins + b.coins - 410.0) < 0.01, "a purse is cut: %d coins change hands, none are lost" % int(a.coins - 10.0))
	var thefts: RefCounted = gen.get_node("Land").thefts
	check(thefts.all.size() == 1 and thefts.all[0].thief == a.id, "it is written down whose doing it was")
	check(thefts.of(b).is_empty(), "...not yours: you have nothing to own up to")
	thefts.all[0].seen = [b.id]
	c.role = "soldier"
	thefts._named(thefts.all[0])
	check(a.has_meta("outlaw") and c.foe == a, "named, the thief has a Marine after them")
	c.foe = null
	c.role = "farmer"
	a.fright = null
	var mine: int = player.coins
	player.coins = 1000
	a.coins = 0.0
	check(Chore.steal(a, player, 1.0) == 0 and player.coins == 1000 and a.fright == player, "a clumsy hand in YOUR purse: you feel it, and they run with nothing")
	var got: int = Chore.steal(a, player, 0.0)
	check(got > 0 and player.coins == 1000 - got and int(a.coins) == got, "a quick one: %d coins lighter, and they are on the thief" % got)
	player.coins = mine

	# --- knives, and shots they really have
	a._scared_left = 0.0
	a.fright = null
	a.traits.bravery = 1.0
	_still(a, ground.call(4, 0))
	_still(b, ground.call(11, 0))
	a.weapon = ""
	a.bag = {"throwing_knife": 2}
	b.health.maximum = 500
	b.health.current = 500
	a._face(b.global_position - a.global_position)
	a._fighter()._throwing = "throwing_knife"
	a.fighter.throw_now(b)
	check(Bag.count(a, "throwing_knife") == 1, "a knife leaves their bag")
	check(await _until(func() -> bool: return b.health.current < 500 or player.dropped.size() > 0, 240), "...and hits, or lies there (%d of 500)" % b.health.current)
	await wait(90)
	check(player.dropped.any(func(d: Dictionary) -> bool: return d.id == "throwing_knife"), "either way it lies there afterwards")
	player.dropped.clear()
	a.weapon = "pistol"
	a.bag = {"shot": 3}
	b.health.current = 500
	_still(b, ground.call(8, 0))
	for k in 3:
		a._fire(b)
	check(Bag.count(a, "shot") == 0 and b.health.current < 500, "three shots, three out of the bag (%d of 500 left)" % b.health.current)
	var left: int = b.health.current
	a._fire(b)
	check(b.health.current == left, "no powder, no shot")
	a.bag = {"cutlass": 1}
	a.fighter._for = ""
	a.foe = b
	a._set_action("fight_foe")
	a.fighter.act(b, 0.016)
	check(a.weapon == "cutlass" and Bag.count(a, "pistol") == 1, "...then steel out of the bag, the pistol into it")
	a.foe = null

	# --- a wall takes the ball meant for somebody
	a.weapon = "pistol"
	a.bag = {"shot": 1}
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(0.6, 4, 5)
	wall.add_child(box)
	wall.collision_layer = 1
	gen.add_child(wall)
	wall.global_position = (a.global_position + b.global_position) / 2.0 + Vector3.UP
	await wait(2)
	left = b.health.current
	a._fire(b)
	check(b.health.current == left, "a wall between them takes the ball")
	wall.queue_free()

	# --- parried, floored, out of breath: among themselves
	b.power = 20.0
	b._own_power = 20.0
	b._parries_used = 0
	a.foe = b
	b._set_action("block")
	a._stagger_left = 0.0
	a.global_position = b.global_position + Vector3(1.3, 0, 0)
	left = b.health.current
	check(not b.take_hit(20, a.global_position, 1.0, str(a.name)) and b.health.current == left and a._stagger_left > 0.3, "one of them parries another, who reels")
	b.knock_down()
	check(b._down_left > 0.0 and b.health.invulnerable and b._stagger_left > 0.3, "somebody thrown down lies there for a moment")
	check(await _until(func() -> bool: return b._down_left <= 0.0) and not b.health.invulnerable, "...and is up again")
	a.breath = 3.0
	a.tire(5.0)
	check(a.winded, "nobody runs and strikes for ever")
	a.foe = null
	a._set_action("idle")
	check(await _until(func() -> bool: return not a.winded, 300), "...a rest, and their breath is back (%.0f)" % a.breath)

	# --- their own choice: to throw, to creep up on you (on a floor of their own: nobody walks through the picture)
	var slab := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(60, 1, 60)
	slab.add_child(plate)
	slab.collision_layer = 1
	gen.add_child(slab)
	slab.global_position = Vector3(here.x, 119.5, here.z)
	ground = func(x: float, z: float) -> Vector3: return Vector3(here.x + x, 120.05, here.z + z)
	here.y = 120.1
	revive(a)
	a.traits.bravery = 1.0
	a.foe = null
	_still(a, ground.call(4, 0))
	_still(b, ground.call(13, 0))
	a.set_physics_process(false)
	b.set_physics_process(false)
	a.weapon = "knife"
	a.bag = {"throwing_knife": 3}
	a.fighter._for = ""
	a._cooldown_left = 0.0
	await wait(2)
	var throws := false
	for k in 12:
		throws = throws or a.fighter._throws(b, 9.0, (b.global_position - a.global_position).normalized())
	check(throws and a._attack_kind == "throw" and a._windup_left > 0.5, "nine metres off, knives in the bag: one is thrown, and you see it coming")
	a._windup_left = 0.0
	a._attack_kind = "punch"
	player.xp = 0
	var spared := true
	a.fighter.let_go(player)
	for k in 12:
		spared = spared and not a.fighter._throws(player, 9.0, (player.global_position - a.global_position).normalized())
	check(spared, "never at somebody new to this")
	player.xp = 100000
	a.global_position = ground.call(9, 0)
	player.velocity = Vector3.ZERO
	player.global_position = here
	a.hunts = true
	a._unseen = true
	a.fighter._throw_wait = 100.0
	a.fighter.move_wait = 100.0
	a.fighter.act(player, 0.016)
	check(a.crouched, "after you while you look the other way: down low")
	a._unseen = false
	a.fighter.act(player, 0.016)
	check(not a.crouched, "...and up as soon as you turn round")
	a.hunts = false
	a.set_physics_process(true)
	b.set_physics_process(true)

	# --- hiding
	var heap := StaticBody3D.new()
	var hay := CollisionShape3D.new()
	hay.shape = CylinderShape3D.new()
	heap.add_child(hay)
	heap.collision_layer = 1
	heap.add_to_group("hideout")
	gen.add_child(heap)
	heap.global_position = ground.call(14, 6)
	_still(a, ground.call(12, 6))
	await wait(2)
	var wall_ := StaticBody3D.new()  # (somebody frightened finds it by themselves: out of sight of whoever they run from)
	var side := CollisionShape3D.new()
	side.shape = BoxShape3D.new()
	side.shape.size = Vector3(0.5, 5, 9)
	wall_.add_child(side)
	wall_.collision_layer = 1
	gen.add_child(wall_)
	wall_.global_position = heap.global_position + Vector3(-5.0, 1, 0)
	_still(a, heap.global_position + Vector3(-1.9, 0.1, 0))
	_still(b, heap.global_position + Vector3(-9.0, 0.1, 0))
	a.traits.bravery = 0.1
	a.faction = ""
	a.fright = b
	a._heal_wait = 0.0
	a.chore = {}
	await wait(2)
	a.fright = b
	check(a._hides() and a.chore.get("kind") == "hide", "frightened, out of sight for a moment: into the hay")
	Chore.drop(a)
	a.fright = null
	wall_.queue_free()
	_still(a, ground.call(12, 6))
	revive(a)  # (the one who parried them had the better of them meanwhile)
	b.foe = null
	check(Chore.start(a, "hide", heap), "somewhere to hide")
	check(await _until(func() -> bool: return a.hidden == heap, 300), "frightened, they get into the hay (%s, %s, %.1f m off)" % [a.action, a.chore.get("kind", "-"), a.global_position.distance_to(heap.global_position)])
	b.foe = a
	b._think()
	check(b.action != "fight_foe", "whoever is after them has lost them")
	b.foe = null
	a._hidden_left = 0.4
	check(await _until(func() -> bool: return a.hidden == null, 120) and a.global_position.distance_to(heap.global_position) > 1.0, "...and out again when it has been quiet long enough")
