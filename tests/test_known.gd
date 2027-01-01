extends "res://tests/test_base.gd"
## The laws about what you know (ADR-023: 3, 4, 9, 10): src/view/known.gd, src/view/travel.gd, src/view/voyages.gd, src/sim/fading.gd.
## Whatever you have been in is on the list and can be travelled to, by a way that is really there; whom you met stays who they are.

const Seek := preload("res://src/sim/seek.gd")
const Fading := preload("res://src/sim/fading.gd")
const Routine := preload("res://src/sim/routine.gd")
var gen: Node
var known: Node
var map: Node
var world: Node


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func run() -> void:
	_pure()
	await wait(40)
	gen = main.get_node("Generated")
	world = root.get_node("World")
	known = root.get_node("Errands").known
	map = get_first_node_in_group("map_screen")
	map._refresh_places()
	await _places()
	await _ships()
	await _folk()
	await _wear()


func _pure() -> void:
	check(Seek.score("bread", [["Mira's shop", 1.0], ["rye bread fish", 0.75]]) > 60.0 and Seek.score("bred", [["Mira's shop", 1.0], ["rye bread fish", 0.75]]) > 20.0 and Seek.score("anchor", [["Mira's shop", 1.0], ["rye bread fish", 0.75]]) == 0.0,
		"what you type is found among names and wares, a slip of the finger too, nothing else")
	check(Seek.score("mira hok", [["Mira Hook", 1.0]]) > 60.0 and Seek.score("mira hook", [["Mira Hook", 1.0]]) > Seek.score("mira hook", [["Miranda Hooker", 1.0]]) and Seek.score("mria", [["Mira Hook", 1.0]]) > 40.0, "names with slips in them, the right one first")
	check(Fading.left(0.0, 0.0, 21.0 * 1440.0) < 0.0 and Fading.left(30.0, 0.0, 21.0 * 1440.0) > 0.0 and Fading.left(30.0, 0.0, 66.0 * 1440.0) < 0.0, "one rule for forgetting: importance times age")
	var day := [{"from": 12, "to": 13, "place": [0, 0], "doing": "eat"}, {"from": 8, "to": 18, "place": [100, 0], "doing": "work"}, {"from": 18, "to": 8, "place": [0, 0], "doing": "sleep"}]
	var a := Routine.where(day, [], 8.25)
	check(a.at.x > 20.0 and a.at.x < 50.0 and Routine.where(day, [], 11.0).at.x == 100.0 and Routine.where(day, [], 12.99).at.x == 0.0, "nobody jumps from home to work: a quarter past eight they are on the way (%.0f m of 100)" % a.at.x)
	var life := Routine.through(day, {"hunger": 0.2, "rest": 0.2}, 480.0, 480.0 + 5.0 * 1440.0 + 360.0)
	check(absf(float(life.worked) - 50.0) < 0.1, "five days and six hours: %.1f hours at work, not 126" % life.worked)


func _stand(at: Vector2) -> void:
	gen.terrain.stream_around(at, 9)
	gen.stream_props(at, 100000)
	player.global_position = Vector3(at.x, maxf(gen.terrain.terrain.height(at.x, at.y), 0.0) + 0.5, at.y)
	player.velocity = Vector3.ZERO


func _look() -> void:
	known._list_ms = -100000
	known.look(map)


func _has(id: String) -> Dictionary:
	known._list_ms = -100000
	return known.entry(id)


## Is the player standing free: on the ground, not in a house, not in a wall?
func _free() -> String:
	var p := player.global_position
	gen.terrain.stream_around(Vector2(p.x, p.z), 9)
	gen.stream_props(Vector2(p.x, p.z), 100000)
	await wait(70)
	p = player.global_position
	if root.get_node("Errands").house_at(p) != null:
		return "in a house"
	if player.swimming:
		return "in the water"
	if not player.is_on_floor():
		return "in the air"
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.2
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.15)
	ask.collision_mask = 1
	return "" if player.get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty() else "inside something"


func _places() -> void:
	var i := -1
	for k in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[k]
		if k > 0 and isl.get("sites", []).any(func(s: Dictionary) -> bool: return s.kind == "shipyard") and gen.world.posts.keys().any(func(id: String) -> bool: return gen.island_near(Vector3(gen.world.posts[id].bench_at[0], 0, gen.world.posts[id].bench_at[2])) == isl.name):
			i = k
			break
	if i < 0:
		i = 1
	var isl: Dictionary = gen.world.islands[i]
	var pid: String = map.places.filter(func(p: Dictionary) -> bool: return p.name == isl.name)[0].id
	var town: Dictionary = isl.towns[0]
	var c := Vector2(town.pos[0], town.pos[1])

	# Sailing past is not being there.
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat(boat)
	var was := boat.global_position
	boat.global_position = Vector3(c.x, boat.global_position.y, c.y)
	_look()
	check(player._boat == boat and pid in world.sighted and not pid in world.visited and known.travel("island:" + pid) != "", "sailing by an island you have seen it, not been there: no way to travel there")
	boat.global_position = was
	player._toggle_boat()

	# Everything you step into is on the list, and you can go there again.
	var wants: Array = []
	_stand(c)
	_look()
	check(pid in world.visited and not _has("island:" + pid).is_empty() and not _has("town:%s#0" % pid).is_empty(), "with your feet on it you have: island and town are on the list")
	wants.append_array(["town:%s#0" % pid, "square:%d:0" % i])
	for d: Dictionary in gen.world.props:
		if d.type == "board" and d.get("island", "") == isl.name:
			_stand(Vector2(d.pos[0], d.pos[1]) + Vector2(1.5, 1.0))
			_look()
			wants.append("board:" + d.name)
			break
	for id: String in gen.world.posts:
		var b: Array = gen.world.posts[id].bench_at
		if gen.island_near(Vector3(b[0], 0, b[2])) == isl.name:
			_stand(Vector2(b[0], b[2]) + Vector2(2.0, 2.0))
			_look()
			wants.append("shop:" + id)
			var goods: Array = gen.shops[id].bench.keys()
			if not goods.is_empty():
				var called: String = root.get_node("Errands").items.items[goods[0]].name
				check(known.find(called).any(func(e: Dictionary) -> bool: return e.id == "shop:" + id), "typing \"%s\" finds the bench where you saw one" % called)
			break
	for k in isl.get("sites", []).size():
		var s: Dictionary = isl.sites[k]
		player.global_position = Vector3(s.pos[0], float(s.y) + 1.0, s.pos[1])
		_look()
		wants.append("site:%d:%d" % [i, k])
	var dock: Node3D = map._nearest_dock(map.places.filter(func(p: Dictionary) -> bool: return p.id == pid)[0].arrive)
	player.global_position = dock.get_meta("from") + Vector3.UP * 0.4
	_look()
	wants.append("dock:" + str(dock.name))
	var house: Dictionary = gen._houses_round(c, float(town.radius))[0]
	_stand(Vector2(house.pos[0], house.pos[1]))
	player.global_position.y = float(house.y) + 0.4
	for k in 30:
		await wait(1)
		if is_instance_valid(player.indoors):
			break
	_look()
	wants.append("house:" + house.name)
	var bad: Array = []
	for id: String in wants:
		if _has(id).is_empty():
			bad.append(id + " is not on the list")
			continue
		_stand(c + Vector2(20, 0))
		var clock: float = world.clock.minutes
		var why: String = known.travel(id)
		var free := await _free()
		var e := _has(id)
		var off := Vector2(player.global_position.x, player.global_position.z).distance_to(e.pos)
		if why != "" or free != "" or off > (60.0 if id.begins_with("site") else (45.0 if id.begins_with("town") else 16.0)) or world.clock.minutes <= clock:
			bad.append("%s: \"%s\" %s, %.0f m off" % [id, why, free, off])
	check(bad.is_empty() and wants.size() >= 6, "each of %d kinds of place can be travelled to, on foot, standing free beside it %s" % [wants.size(), bad])
	check(known.find("notice bord").size() > 0 and known.find("notice bord")[0].kind == "board" and known.find("xqzzy").is_empty(), "find: a board, badly typed; nothing for nonsense")

	# Your own house, from the world's plan, wherever you are.
	var sale: Array = gen.world.props.filter(func(d: Dictionary) -> bool: return d.type == "house" and d.get("for_sale", false) and gen.island_near(Vector3(d.pos[0], 0, d.pos[1])) == isl.name)
	if not sale.is_empty():
		player.home = sale[0].name
		player.global_position = Vector3(0, 30, 0)
		var mine := _has("home:me")
		check(not mine.is_empty() and mine.pos.distance_to(Vector2(sale[0].pos[0], sale[0].pos[1])) < 1.0 and known.find("my house")[0].id == "home:me", "your own house is always on it, though it isn't built round you now")
		_stand(c)
		var why: String = known.travel("home:me")
		var free := await _free()
		check(why == "" and free == "" and Vector2(player.global_position.x, player.global_position.z).distance_to(mine.pos) < 16.0, "...and you can go home to its door (%s%s)" % [why, free])
		await wait(80)
		check(gen.get_node(NodePath(player.home)).has_node("HomeLight"), "a light burns there")
		player.home = ""

	# Told of is not been there.
	player.found_places.append(["The Lost Stone", c.x + 200.0, c.y, "zz1", false])
	var told := known.find("lost stone") as Array
	known._list_ms = -100000
	told = known.find("lost stone")
	check(told.size() == 1 and not told[0].visited and known.travel(told[0].id) != "", "a landmark you were told of is on the list, but you haven't been there")


func _ships() -> void:
	# The ship that lies where you are takes you; nobody's ship comes flying (law 3).
	var other: Dictionary = map.places.filter(func(p: Dictionary) -> bool: return p.id != "start" and not p.id in world.visited)[0]
	world.visited.append(other.id)
	var here: String = gen.island_near(player.global_position)
	var far := Vector3(other.arrive.x, boat.global_position.y, other.arrive.y)
	boat.global_position = far
	var at := player.global_position
	var why: String = known.travel("island:start")
	check(why != "" and player.global_position.distance_to(at) < 1.0 and boat.global_position.distance_to(far) < 1.0, "your ship lies at %s and you are on %s: \"%s\"" % [gen.island_near(far), here, why])
	var prize: Node3D = load("res://src/view/ship_gifts.gd").give(player, "sloop", "A test", player.global_position)
	prize.gift = false
	check(known.travel("island:start") != "", "somebody else's ship at the dock is not yours to take")
	known.note("ship:" + str(prize.name), "ship", "Your sloop", prize.global_position)
	why = known.travel("island:start")
	check(why == "" and prize.global_position.distance_to(player.global_position) < 40.0 and boat.global_position.distance_to(far) < 1.0, "a prize you have had the helm of takes you, and your own ship stays where she is")
	check(not _has("ship:" + str(boat.name)).is_empty() and _has("ship:" + str(boat.name)).island == gen.island_near(far) and not _has("ship:" + str(prize.name)).is_empty(), "both are on the list, where they lie")
	why = known.travel("ship:" + str(boat.name))
	check(Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(far.x, far.z)) < 260.0 and gen.island_near(player.global_position) == gen.island_near(far), "and you can go back to her (%s)" % why)
	# Who goes with you comes along; who follows you a mile off doesn't.
	var friend: Node3D = gen._people.filter(func(n: Node3D) -> bool: return n.island == gen.world.islands[0].name and n.can_talk())[0]
	friend.following = true
	friend.global_position = player.global_position + Vector3(2, 0, 0)
	var behind: Node3D = gen._people.filter(func(n: Node3D) -> bool: return n != friend and n.island == gen.world.islands[0].name and n.can_talk())[0]
	behind.following = true
	var stayed := behind.global_position
	check(known.travel("island:start") == "" and friend.global_position.distance_to(player.global_position) < 12.0 and behind.global_position.distance_to(stayed) < 1.0, "your friend beside you comes along, the one far off stays")
	friend.following = false
	behind.following = false


func _folk() -> void:
	# Somebody out of the crowd whom you met keeps what is theirs (law 9).
	var pop: RefCounted = gen.population
	world.clock.minutes = ceilf(world.clock.minutes / 1440.0) * 1440.0 + 600.0
	var isl: Dictionary = gen.world.islands.slice(1).reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if int(a.towns[0].houses) >= int(b.towns[0].houses) else b)  # (the busiest)
	var c := Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1])
	_stand(c)
	gen.live()
	pop.Finish()
	for k in 14:
		await wait(30)
		paused = false
	var bodies: Array = gen._bg.values().filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.can_talk() and not n.has_gun())
	check(not bodies.is_empty(), "people of the crowd about (%d of %d, clock %.1f)" % [bodies.size(), gen._bg.size(), world.clock.hour()])
	if bodies.is_empty():
		return
	var one: Node3D = bodies[0]
	var row: int = one.get_meta("row")
	var id: String = one.id
	one.talked()
	one.learn("rough")
	one.set_meta("told_me", ["I like the sea"])
	one.weapon = ""
	one.health.current = int(one.health.maximum * 0.4)
	one.goods["keepsake"] = 1.0
	one.last_seen_minutes = world.clock.minutes
	one.last_seen_pos = one.global_position
	var hurt: int = one.health.current
	var called: String = one.real_name
	var other: Node3D = bodies[1] if bodies.size() > 1 else null
	var other_row := -1
	if other:
		other_row = other.get_meta("row")
		other.weapon = ""
		other.memory.entries.clear()
	var disarmed_before: bool = one.born_weapon != ""
	gen._despawn(row)
	if other:
		gen._despawn(other_row)
	check(world.met_people.has(id) and known.people.has(id) and pop.IsKnown(row), "they go out of sight and stay somebody you know")
	var w: Dictionary = known.whereabouts(id)
	check(w.alive and w.island == isl.name and not _has("person:" + id).is_empty() and not _has("home:" + id).is_empty(), "you know where they are, and where they live (%s)" % str(_has("person:" + id).get("sub", "")))
	var back: Node3D = gen._spawn(row, player.global_position + Vector3(2, 0, 0))
	check(back.met() and back.display_name == called and "rough" in back.known and back.get_meta("told_me", []) == ["I like the sea"] and back.health.current == hurt and back.weapon == "" and back.goods.get("keepsake") == 1.0,
		"they come back themselves: name, what you knew of them, wounds (%d), no blade%s, their things" % [back.health.current, "" if disarmed_before else " (they had none)"])
	if other:
		var again: Node3D = gen._spawn(other_row, player.global_position + Vector3(-2, 0, 0))
		check(again.weapon == "", "a stranger whose blade you took has none either: it can't be taken twice")
		gen._despawn(other_row)
	gen._despawn(row)
	# Through a save.
	var saves: Node = root.get_node("SaveGame")
	saves.save_game()
	var n_spots: int = known.spots.size()
	known.spots = {}
	known.people = {}
	saves.load_game()
	pop = gen.population
	check(known.people.has(id) and known.spots.size() == n_spots and pop.IsKnown(row), "a save keeps whom you met and where you have been (%d places)" % n_spots)
	back = gen._spawn(row, player.global_position + Vector3(2, 0, 0))
	check(back.met() and "rough" in back.known and back.weapon == "" and back.health.current >= hurt and back.goods.get("keepsake") == 1.0, "...and what is theirs")
	gen._despawn(row)
	# Their days go by, far away, at any speed; a jump of days is lived.
	var before: Dictionary = pop.Whereabouts(row, world.clock.minutes)
	world.clock.minutes += 2.0 * 1440.0
	gen.live()
	pop.Finish()
	gen.live()
	var healed: Dictionary = pop.Whereabouts(row, world.clock.minutes)
	check(float(before.health) > 0.0 and (float(healed.health) < 0.0 or float(healed.health) > float(before.health)), "two days on their wounds have closed (%.0f -> %.0f, -1 = whole)" % [before.health, healed.health])
	# At night they lie at home, and there you find them.
	world.clock.minutes = ceilf(world.clock.minutes / 1440.0) * 1440.0 + 27.5 * 60.0
	gen.live()
	pop.Finish()
	gen.live()
	pop.Finish()
	w = known.whereabouts(id)
	var door: Dictionary = gen.house_near(Vector2(w.home.x, w.home.z), 7.0)
	check(w.doing == "sleep" and not door.is_empty(), "deep in the night they are asleep, in a house with a door of its own")
	player.global_position = Vector3(w.home.x + 60.0, gen.terrain.terrain.height(w.home.x + 60.0, w.home.z) + 1.0, w.home.z)  # (near: a long way there, and it is morning)
	var why: String = known.travel("person:" + id)
	check(why == "" and Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(w.home.x, w.home.z)) < 8.0, "you can go to them, wherever they are now (%s)" % why)
	var free := await _free()
	check(free == "", "...and stand at their door (%s)" % free)
	for k in 10:
		if gen._bg.has(row):
			break
		await wait(30)
		paused = false
	check(gen._bg.has(row) and gen._bg[row]._abed, "and there they lie, in their bed")
	# However fast time runs, those you know live on; the crowd's hours wait (law 9).
	gen._despawn(row)
	gen.live()
	pop.Finish()
	var asleep_at: String = pop.Whereabouts(row, world.clock.minutes).doing
	var life0: int = pop.Person(row).state.life_log.size() + int(pop.Person(row).state.ate_day)
	Engine.time_scale = 25.0
	for k in 16:
		world.clock.minutes += 60.0
		gen.live()
		pop.Finish()
	Engine.time_scale = 1.0
	check(asleep_at == "sleep" and gen._folk_owed > 10.0 and int(pop.Person(row).state.ate_day) == world.clock.day(), "at 25 times the speed they had their noon meal, while the townspeople are owed %.0f hours" % gen._folk_owed)
	gen.live()
	pop.Finish()
	# A house comes down on whoever lives in it, not on somebody at the other end of the island (law 7).
	world.clock.minutes = ceilf(world.clock.minutes / 1440.0) * 1440.0 + 27.5 * 60.0
	gen.live()
	pop.Finish()
	w = known.whereabouts(id)
	door = gen.house_near(Vector2(w.home.x, w.home.z), 7.0)
	var ruin := Node3D.new()
	ruin.name = "Fallen"
	main.add_child(ruin)
	ruin.global_position = Vector3(door.pos[0], float(door.y), door.pos[1])
	gen._under_it(ruin, 500, false)
	check(not known.whereabouts(id).get("alive", false) and known.people[id].dead and _has("person:" + id).is_empty() and known.travel("person:" + id) != "", "a house falls on those asleep in it, and you know they are dead")
	ruin.free()
	# People go to another island by ship.
	var there: Dictionary = gen.world.islands[2]
	var mover: Node3D = gen._people.filter(func(n: Node3D) -> bool: return n.get_meta("row", -1) < 0 and not n.is_physics_processing() and n.island != "" and n.island != there.name and not n.id.begins_with("start_"))[0]
	mover.talked()
	var heads := func() -> int: return int(gen.ledger.values().reduce(func(a: int, r: Dictionary) -> int: return a + int(r.population), 0))
	var all_heads: int = heads.call()
	gen.settle(mover, there.name, world.clock.minutes)
	var trip: Dictionary = known.whereabouts(mover.id)
	check(trip.at_sea and trip.to == there.name and mover.island == "" and not mover.visible and heads.call() == all_heads and known.travel("person:" + mover.id) != "", "who moves to another island is at sea first (%s)" % _has("person:" + mover.id).get("sub", ""))
	check(not mover._stats.home.is_empty() and gen.island_near(Vector3(mover._stats.home[0], 0, mover._stats.home[1])) == there.name and not gen.house_near(Vector2(mover._stats.home[0], mover._stats.home[1]), 6.0).is_empty(), "...with a real house waiting for them")
	var state: Dictionary = JSON.parse_string(JSON.stringify(mover.save_state()))
	mover.load_state(state)
	check(mover.has_meta("voyage") and mover._stats.home[0] == state.lives[0], "a save keeps the voyage and the new home")
	world.clock.minutes = float(mover.get_meta("voyage").arrive) + 5.0
	gen.live()
	check(mover.island == there.name and not mover.has_meta("voyage"), "...and lands when the ship is in")


func _wear() -> void:
	# Law 10: importance times age, and never those you need.
	var folk: Array = gen._people.filter(func(n: Node3D) -> bool: return n.get_meta("row", -1) < 0 and not n.is_physics_processing() and not n.id.begins_with("start_") and n.can_talk() and not n.met())
	var chat: Node3D = folk[0]
	var friend: Node3D = folk[1]
	var hand: Node3D = folk[2]
	for n: Node3D in [chat, friend, hand]:
		n.talked()
	friend.memory.remember("saved_me", "player", 60.0)
	known.parted(friend)
	player.crew.append(hand.id)
	for k in 40:
		player.stories_told["old%d" % k] = {"title": "t", "end": "e", "log": ["a", "b", "c"], "day": 1, "home": "x"}
	known.note("house:once", "house", "A house", Vector3(1, 0, 1))
	known.note("board:ever", "board", "Notice board", Vector3(1, 0, 1))
	player.home = ""
	world.clock.minutes += 45.0 * 1440.0
	gen.population.Finish()
	known.tidy(gen)
	check(not known.people.has(chat.id) and not chat.met() and not chat.memory.has("introduced"), "somebody you talked to once is a stranger again after six weeks")
	check(known.people.has(friend.id) and friend.met() and friend.memory.has("introduced") and known.people.has(hand.id), "a friend is not, nor one of your crew")
	check(not known.spots.has("house:once") and known.spots.has("board:ever"), "a house you were in once is gone from your mind, the notice board is not")
	check(player.stories_told.old1.log == ["c"], "old stories keep how they ended, not every line")
	for k in 900:
		known.people["x%d" % k] = {"name": "X", "role": "", "x": 0.0, "z": 0.0, "at": world.clock.minutes, "first": 0.0, "talks": 1, "w": 5.0, "dead": false, "told": false}
	known.tidy(gen)
	check(known.people.size() <= known.MOST_PEOPLE + 40 and known.people.has(friend.id), "however many you meet, the list stays bounded (%d)" % known.people.size())
	player.crew.erase(hand.id)
	# A save from before there was a list.
	known.load_state(null)
	check(known.people.has(friend.id), "an older save: whom you had met is on the list")
	player.found_places = [["Old Tower", 10.0, 20.0]]
	known._list_ms = -100000
	check(known.find("old tower").size() == 1 and known.find("old tower")[0].visited, "...and the landmarks you had found")
