extends "res://tests/test_base.gd"
## Stories in a real (small) world (src/view/stories.gd): real events make them, a robot plays them to the end through the game's own
## menus, places, people and crews; they survive a save; not a coin is made or lost. LOUD=1 prints them. PART=1 = the other half.

class Ship extends Node3D:
	var entry := {}


var S: Node
var gen: Node
var world: Node
var errands: Node
var box: Node
var rng := RandomNumberGenerator.new()
var guarded := 0
var used := {}
var loud := OS.get_environment("LOUD") != ""


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func to_place(x: float, z: float) -> void:
	gen.terrain.stream_around(Vector2(x, z), 9)
	gen.stream_props(Vector2(x, z), 100000)
	player.global_position = Vector3(x, gen.terrain.terrain.height(x, z) + 0.6, z)
	player.velocity = Vector3.ZERO


func pick(n: int) -> void:
	for step in 4:
		if not box.is_open():
			return
		box.choose(n % maxi(box._choices.size(), 1))


## Does what the scene asks, the way a player would. False = stuck.
func play(s: Dictionary) -> bool:
	var sc: Dictionary = s.scene
	var before := [sc.id, int(s.n)]
	used[sc.do] = int(used.get(sc.do, 0)) + 1
	var who: Node3D = S._who(str(s.cast.get(sc.who, {}).get("id", ""))) if sc.who != "" else null
	if sc.night or sc.do == "sting":
		world.clock.minutes = floorf(world.clock.minutes / 1440.0) * 1440.0 + 22.0 * 60.0 + (1440.0 if world.clock.hour() > 22.0 else 0.0)
	match str(sc.do):
		"talk":
			var mine: Array = S.choices(who).filter(func(c: Dictionary) -> bool: return str(c.text).begins_with("About"))
			if mine.is_empty():
				return false
			mine[0].call.call()
			pick(rng.randi())
		"loot", "burn", "free":
			to_place(float(sc.x) + 60.0, float(sc.z))
			S.tick()
			await wait(2)
			S.tick()
			var guards: Array = S._guards.get(s.key, [])
			guarded += 1 if not guards.is_empty() else 0
			for n: Node3D in guards:
				n.give_up(player)
			to_place(float(sc.x) + 2.0, float(sc.z))
			if who:
				who.global_position = player.global_position + Vector3(0, 0, 2)
				who._set_active(true) if who.has_method("_set_active") else who.set_physics_process(true)
			for i in 3:
				S.tick()
				await wait(2)
			if sc.do == "burn":
				for n: Node3D in S._piles.get(s.key, []).duplicate():
					S.look(n)
				S.tick()
			elif is_instance_valid(S._clues.get(s.key)):
				S.look(S._clues[s.key])
			pick(0)
		"walk":
			var at: Array = gen.world.islands[gen.island_index(s.v.home)].towns[0].pos
			to_place(at[0], at[1])
			who.global_position = player.global_position + Vector3(2, 0, 0)
			S.tick()
			S.tick()
			pick(0)
		"chase":
			to_place(who.global_position.x + 5.0, who.global_position.z)
			who.set_physics_process(true)
			S._run[s.key] = {"t": 0.0 if rng.randf() < 0.6 else 60.0}
			who.global_position = player.global_position + (Vector3(1.5, 0, 0) if S._run[s.key].t == 0.0 else Vector3(30, 0, 0))
			S.tick()
			S.tick()
			pick(0)
		"sting":
			for pl: Dictionary in sc.places:
				to_place(float(pl.x) + 60.0, float(pl.z))
				S.tick()
				world.clock.minutes += 400.0 if world.clock.hour() < 21.0 and world.clock.hour() > 5.0 else 0.0
				for w: Dictionary in S._way.values():  # (whoever sets out for it has the time to get there)
					w.due = 0.0
				S.tick()
				to_place(float(pl.x) + 4.0, float(pl.z))
				S.tick()
			S.tick()
			pick(0)
		"search", "break", "dive":
			to_place(sc.x, sc.z)
			for i in 3:
				S.tick()
				await wait(2)
			var node: Variant = S._clues.get(s.key)
			if not is_instance_valid(node):
				return false
			S.look(node)
			if not box.is_open():
				S.look(node)
			pick(rng.randi())
		"tail":
			S._tails[s.key] = {"seen": 0}
			to_place(s.wild.x + 9.0, s.wild.z)
			who.global_position = Vector3(s.wild.x, player.global_position.y, s.wild.z)
			S.tick()
			S.tick()
			pick(0)
		"fight":
			to_place(who.global_position.x + 3.0, who.global_position.z)
			S.tick()
			who.give_up(player)
			world.clock.minutes += 2.0
			S.tick()
			S.tick()
			pick(0)
		"ambush":
			var at: Array = gen.world.islands[gen.island_index(s.v.home)].towns[0].pos
			to_place(at[0], at[1])
			if who:
				who.global_position = player.global_position + Vector3(4, 0, 4)
			world.clock.minutes += 50.0
			for i in 12:  # (the side they come from may be sea)
				S.tick()
				if S._party.has(s.key):
					break
				world.clock.minutes += 1.0
			if not S._party.has(s.key):
				return false
			for n: Node in gen.get_node("OrderShips/Raids").parties[S._party[s.key]].bodies:
				n.give_up(player)
			S.tick()
			S.tick()
			pick(0)
		"sea":
			if rng.randi() % 2 == 0 and not Story_().choices(s).is_empty():
				S._show(s, "\"Well?\"", null)
				pick(rng.randi())
			else:
				S.on_crew_beaten(int(s.crew.id))
				S.tick()
				pick(0)
		"sail":
			var at: Array = gen.world.islands[gen.island_index(s.v[sc.at])].towns[0].pos
			to_place(at[0], at[1])
			S.tick()
			S.tick()
			pick(0)
		"escort":
			var mine: Array = S.choices(who).filter(func(c: Dictionary) -> bool: return str(c.text).begins_with("Get your"))
			if mine.is_empty():
				return false
			mine[0].call.call()
			if not who.following:
				return false
			who.join_crew()  # (you go aboard, they after you)
			S.tick()
			errands.crew_ashore(player)
			var at: Array = gen.world.islands[gen.island_index(s.v[sc.to])].towns[0].pos
			to_place(at[0], at[1])
			S.tick()
			S.tick()
			pick(0)
		"wait", "moment":
			var at: Array = gen.world.islands[gen.island_index(s.v.home)].towns[0].pos
			to_place(at[0], at[1])
			world.clock.minutes += float(sc.hours) * 60.0 + 25.0
			S.tick()
			S.tick()
			pick(rng.randi())
	await wait(1)
	for w: Dictionary in S._way.values():
		w.due = 0.0
	return s.over or not player.stories.has(s.key) or [s.scene.id, int(s.n)] != before


func Story_() -> GDScript:
	return load("res://src/sim/story.gd")


func run() -> void:
	await wait(40)
	S = root.get_node("Errands").stories
	errands = root.get_node("Errands")
	gen = main.get_node("Generated")
	world = root.get_node("World")
	box = errands._box()
	player.health.maximum = 1000000
	player.health.current = 1000000
	player.coins = 3000
	player.set_physics_process(false)
	gen.set_process(false)  # (the world stands still: only the story moves)
	S.set_process(false)
	errands.set_process(false)
	var Wrongs: GDScript = load("res://src/view/wrongs.gd")
	var crews: Array = gen.order.Drawable(0.0, 0.0, 400000.0, world.clock.minutes, 200, -1).filter(func(e: Dictionary) -> bool: return e.kind == "pirate" and str(e.ship) != "" and int(e.members) > 6)
	check(crews.size() > 0, "there are crews (%d)" % crews.size())
	var isles: Array = gen.world.islands.filter(func(i: Dictionary) -> bool: return S._folk(i.name).size() >= 12 and not i.get("towns", []).is_empty())
	check(isles.size() >= 2, "there are towns (%d)" % isles.size())

	# nothing happened: nothing to tell
	for i: Dictionary in isles:
		gen.wrongs.erase(i.name)
	# real wrongs, one of each kind, on different islands
	var kinds := ["raid", "stolen", "cargo", "ruin", "sunk", "raid", "ruin", "cargo"]
	var made := 0
	var stuck: Array = []
	var ends: Array = []
	var lens: Array = []
	var coins0: float = gen.all_coins()
	var saved := false
	var part := int(OS.get_environment("PART"))  # (PART=1: the other half; run both side by side)
	for k in range(part * 8, part * 8 + 8):
		var home: Dictionary = isles[k % isles.size()]
		var crew: Dictionary = gen.order.CrewInfo(int(crews[k % crews.size()].id))
		if crew.is_empty() or str(crew.ship) == "":
			continue
		S.forget()
		gen.wrongs[home.name] = []
		player.stories_told.clear()
		var kind: String = kinds[k % kinds.size()]
		var yours: bool = k % 8 == 7
		if k % 4 == 3 and not yours:  # a killing instead, in a family that lives here
			var kin: Node = S._folk(home.name)[k]
			gen.get_node("Land").happened[home.name] = [{"event": "kill", "who": "Tom Marlow", "x": home.towns[0].pos[0] + 6.0, "z": home.towns[0].pos[1] + 6.0, "minutes": world.clock.minutes - 100.0, "you": false, "knows": [], "word": 0.5, "kin": [kin.id]}]
			kind = "kill"
		else:
			Wrongs.note(gen, home.name, {"kind": kind, "crew": -1 if yours else int(crew.id), "name": str(crew.name), "captain": str(crew.captain.name), "good": "timber", "from": "Far Key", "minutes": world.clock.minutes - 200.0 - k})
			kind = "yours" if yours else kind
		var sp: Array = S.sparks(home.name).filter(func(e: Dictionary) -> bool: return e.spark == kind)
		if sp.is_empty():
			check(false, "a %s on %s is something to tell" % [kind, home.name])
			continue
		var giver: Node = S._who(sp[0].giver)
		var s: Dictionary = S.offer(giver)
		if s.is_empty():
			print("   (no story: %s on %s)" % [kind, home.name])
			continue
		var ask: Array = errands.choices_for(giver).filter(func(c: Dictionary) -> bool: return str(c.text).begins_with("Something is"))
		check(ask.size() == 1, "%s, whom it befell, has it to tell: \"%s\"" % [giver.real_name, s.title])
		ask[0].call.call()
		box.choose(0)
		var key: String = s.key
		if not player.stories.has(key):
			check(false, "it begins")
			continue
		made += 1
		s = player.stories[key]
		var steps := 0
		while player.stories.has(key) and steps < 34:
			steps += 1
			if box.is_open():
				box.close()
			if loud:
				print("   [%s] %s" % [s.scene.id, S.goal(s)])
			S.markers()
			S.tracker()
			S.suspects(s)
			for n: Node in [giver]:
				S.ai_note(n)
			if steps == 2 and made == 1:  # it reads as a story: journal, HUD; a ship you hail knows of it only if it is theirs
				var pause: Node = root.get_node("Pause")
				pause.open()
				load("res://src/view/menu/pages/quests.gd").picked = "story:" + str(s.key)  # (the page tells the one you pick)
				pause._page("quests")
				var words: String = "\n".join(pause._root.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
				check(words.contains(str(s.log[0]).left(40)) and words.contains(tr("Who it could be")) and S.suspects(s).all(func(w: Array) -> bool: return words.contains(str(w[0]))), "the journal tells it, with everybody it could be")
				if loud:
					print(words)
				pause.close()
				check(S.tracker().title == s.title and S.tracker().text.contains("Part"), "the tracker tells one story: \"%s\"" % S.tracker().text.replace("\n", " / "))
				var q: Dictionary = errands.log.entry("story:" + key)
				check(q.kind == "story" and q.title == s.title and q.can_drop and q.text.contains(str(s.log[0]).left(30)), "and it is one entry of the quest log")
				var real: Dictionary = s.scene
				s.scene = {"do": "sea", "say": "x", "id": "parley", "who": ""}
				var ship := Ship.new()
				ship.entry = {"kind": "pirate", "id": int(s.crew.get("id", -5))}
				check(S.hail_choices(ship).size() == (0 if s.crew.is_empty() else 1), "the captain it is about can be asked over the rail")
				ship.entry.id = -99
				check(S.hail_choices(ship).is_empty(), "...no other")
				ship.free()
				s.scene = real
			if steps == 4 and not saved:  # half way: saved, loaded, and on the same way
				var was: Dictionary = s.duplicate(true)
				player.stories = S.clean(JSON.parse_string(JSON.stringify(player.save_state().stories)))
				S._clues.clear()
				check(player.stories.has(key), "a story half way survives a save")
				s = player.stories[key]
				var a: Dictionary = was.duplicate(true)
				var b: Dictionary = s.duplicate(true)
				Story_().done(a)
				Story_().done(b)
				check(str(Story_().next(a).id) == str(Story_().next(b).id) and a.scene.goal == b.scene.goal, "...and goes on the same way")
				saved = true
			var c0: float = gen.all_coins()
			var p0 := purses()
			var doing := "%s %s" % [s.scene.id, s.scene.do]
			var went := await play(s)
			if absf(gen.all_coins() - c0) > 1.0:
				print("   COINS %+.0f in %s, day %d" % [gen.all_coins() - c0, doing, world.clock.day()])
				var p1 := purses()
				print("      ", p1.keys().map(func(k: String) -> String: return "%s %+.0f" % [k, p1[k] - p0[k]]))
			if not went:
				var out: Array = S.gone(s)
				stuck.append("%s in %s (%s), out: %s" % [s.scene.get("id"), kind, s.truth, out])
				player.stories.erase(key)
				break
		lens.append(steps)
		if box.is_open():
			box.close()
		if player.stories_told.has(key):
			ends.append("%s (%s)" % [player.stories_told[key].end, kind])
			if loud:
				print("== %s\n%s\n" % [player.stories_told[key].title, "\n".join(player.stories_told[key].log)])
		for m: Array in player.story_moves.duplicate():
			to_place(0.0, 0.0)
			S._move_on()
		for n: Node in get_nodes_in_group("npc"):
			if n.out_of_it() and not n.dead:
				revive(n, n.global_position)
	print("did: ", used, "  watched places: ", guarded)
	print("ends: ", ends, "  steps: ", lens)
	check(guarded > 0 and used.get("free", 0) + used.get("loot", 0) + used.get("burn", 0) >= guarded, "guarded places are guarded (%d)" % guarded)
	check(made >= 6, "stories were played (%d)" % made)
	check(stuck.is_empty(), "none got stuck (%s)" % str(stuck))
	check(ends.size() == made - stuck.size(), "each came to an end (%d of %d)" % [ends.size(), made])
	check(absf(gen.all_coins() - coins0) < 1.0, "not a coin made or lost (%.1f)" % (gen.all_coins() - coins0))
	# three sawn coins: the story behind the stories
	player.stories.clear()
	player.stories_told.clear()
	player.story_halves = 3
	S.forget()
	var last: Array = []
	for i: Dictionary in isles:
		last.append_array(S.sparks(i.name).filter(func(e: Dictionary) -> bool: return e.spark == "payer" and not S.story_of(e).is_empty()))
	check(last.size() > 0 and str(S.story_of(last[0]).cast.culprit.id).begins_with("crew:"), "three sawn coins lead to the one who pays (%s)" % (str(S.story_of(last[0]).v.captain) if last.size() > 0 else "nobody"))
	# a tampered save
	check(S.clean({"x": 4, "y": {"spark": "raid", "scene": {"id": "nonsense"}}, 3: {}}).is_empty(), "a tampered save can't break them")


## Where the world's coins lie (to find a leak).
func purses() -> Dictionary:
	var out := {"crowd": gen.population.AllCoins(), "order": gen.order.AllCoins, "islands": 0.0, "people": 0.0, "lent": 0.0, "you": float(player.coins)}
	for r: Dictionary in gen.ledger.values():
		out.islands += gen.Books.purse(r) + float(r.get("estate", 0.0))
	for n: Variant in gen._people:
		if is_instance_valid(n):
			out.people += n.coins
	for n: Node in gen._lent():
		out.lent += n.coins
	return out
