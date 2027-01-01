extends "res://tests/test_base.gd"
## Phase 1.5 S7: world seed v0. Same seed = same world; islands don't overlap; people are valid, stand on
## their island, and hide their name until they introduce themselves; a save rebuilds its own world.

const WorldGen := preload("res://src/sim/worldgen.gd")
const Validate := preload("res://src/sim/validate.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var sea := WorldGen.generate(11, preload("res://src/sim/data.gd").load_json("res://data/worldgen.json"), true)
	var wharves: Array = sea.props.filter(func(p: Dictionary) -> bool: return str(p.name).begins_with("GenWharf"))
	var water: RefCounted = preload("res://src/sim/terrain.gd").new(sea.islands)
	check(wharves.size() >= 10 and wharves.all(func(p: Dictionary) -> bool: return water.height(p.to[0], p.to[1]) < -0.4), "%d more docks round the islands, each reaching the sea" % wharves.size())
	var config := Data.load_json("res://data/worldgen.json")
	var a := WorldGen.generate(42, config)
	check(JSON.stringify(a) == JSON.stringify(WorldGen.generate(42, config)), "same seed = exactly the same world")
	var mismatched: Array[String] = []  # a woman's body has a woman's first name, and the other way round
	for person: Dictionary in a.people:
		var woman: bool = String(person.model).get_file().begins_with("Female")
		if (String(person.name).get_slice(" ", 0) in config.female_first_names) != woman:
			mismatched.append("%s (%s)" % [person.name, person.model.get_file()])
	check(mismatched.is_empty(), "first names match the body's sex %s" % str(mismatched.slice(0, 3)))
	var closest := 999.0
	for i in a.people.size():
		for j in range(i + 1, a.people.size()):
			if a.people[i].island == a.people[j].island:
				closest = minf(closest, Vector2(a.people[i].home[0], a.people[i].home[1]).distance_to(Vector2(a.people[j].home[0], a.people[j].home[1])))
	check(closest >= 0.9, "nobody's home spot overlaps another's (closest %.2f m; bodies are 0.8 m wide)" % closest)
	var different := 0
	for s in [1, 2, 3, 4, 5]:
		if JSON.stringify(WorldGen.generate(s, config).islands) != JSON.stringify(a.islands):
			different += 1
	check(different == 5, "different seeds = different worlds")

	var overlaps := 0
	var outside := 0
	var invalid: Array[String] = []
	var islands_total := 0
	for s in range(100, 130):  # many worlds: catch rare bad layouts
		var w := WorldGen.generate(s, config)
		var circles: Array = config.reserved.map(func(r: Array) -> Array: return [Vector2(r[0], r[1]), float(r[2])])
		for isl: Dictionary in w.islands:
			var p := Vector2(isl.pos[0], isl.pos[1])
			islands_total += 1
			if p.length() + isl.radius > config.world_radius:
				outside += 1
			for c: Array in circles:
				if p.distance_to(c[0]) < isl.radius + c[1]:
					overlaps += 1
			circles.append([p, isl.radius])
		for person: Dictionary in w.people:
			invalid += Validate.check_npc(person, person.name)
	check(islands_total >= 30 * 3, "every world gets at least 3 islands (%d over 30 seeds)" % islands_total)
	check(overlaps == 0 and outside == 0, "islands never overlap each other or the hand-made ones, and stay on the map")
	check(invalid.is_empty(), "every generated person is valid character data %s" % str(invalid.slice(0, 3)))

	# In the scene (data/world.json seed).
	var gen: Node = main.get_node("Generated")
	await wait(60)
	var people := gen.get_children().filter(func(n: Node) -> bool: return n.is_in_group("npc"))
	check(gen.world.islands.size() >= 3 and people.size() == gen.world.people.size(), "the scene builds the seed's islands and people (%d islands, %d people)" % [gen.world.islands.size(), people.size()])
	var cloths := {}  # islands of different cultures dress their people differently
	for isl_data: Dictionary in gen.world.islands:
		if isl_data.has("culture"):
			cloths[isl_data.culture] = gen.cloth_of(isl_data.name)
	check(cloths.size() >= 2 and cloths.values().size() == Array(cloths.values()).filter(func(c: String) -> bool: return c != "").size() and _distinct(cloths.values()), "each culture dresses its people in its own cloth tint %s" % str(cloths))
	# Go to the first island's town: the ground streams in, its people wake up and stand on it.
	var isl: Dictionary = gen.world.islands[0]
	var town: Dictionary = isl.towns[0]
	player.global_position = Vector3(town.pos[0], float(town.height) + 1.0, town.pos[1])
	gen.terrain.stream_around(Vector2(town.pos[0], town.pos[1]), 999)
	await wait(120)
	var at := Vector2(town.pos[0], town.pos[1])
	var locals := people.filter(func(n: Node) -> bool: return n.stats.island == isl.name and Vector2(n._home.x, n._home.z).distance_to(at) < float(town.radius) * 1.5)  # the town's own (hamlets have their own height)
	var others := people.filter(func(n: Node) -> bool: return n.stats.island == isl.name and not n in locals and n.is_physics_processing())
	for _k in 20:  # (someone may be mid-step down a kerb right now: give them a moment to land)
		if (others + locals).all(func(n: Node) -> bool: return n.is_on_floor()):
			break
		await wait(5)
	var floating := locals.filter(func(n: Node) -> bool: return not n.is_physics_processing() or not n.is_on_floor() or absf(n.global_position.y - gen.terrain.terrain.height(n.global_position.x, n.global_position.z)) > 1.5)
	check(others.all(func(n: Node) -> bool: return n.is_on_floor()), "awake hamlet folk stand on their own ground too (%d awake)" % others.size())
	check(gen.terrain.chunk_count() > 10, "ground chunks are built around you (%d)" % gen.terrain.chunk_count())
	check(player.is_on_floor() and absf(player.global_position.y - float(town.height)) < 0.5, "you stand on the town's flat ground (y=%.2f, town %.2f)" % [player.global_position.y, town.height])
	check(locals.is_empty() or floating.is_empty(), "the island's people wake up and stand in their town %s" % str(floating.map(func(n: Node) -> String: return "%s at=%s ground=%.2f town_ground=%.2f homeground=%.2f home=%s" % [n.name, n.global_position, gen.terrain.terrain.height(n.global_position.x, n.global_position.z), load("res://src/sim/town_plan.gd").ground_y(town, Vector2(n.global_position.x, n.global_position.z)), gen.terrain.terrain.height(n._home.x, n._home.z), n._home])))
	var far := people.filter(func(n: Node) -> bool: return n.global_position.distance_to(player.global_position) > 400.0)
	check(far.all(func(n: Node) -> bool: return not n.is_physics_processing() and not n.visible), "people on far islands are frozen and hidden (no ground there)")
	# Walk up a hill: the ground under you is the terrain's height, no holes between chunks.
	var hill := Vector2(isl.pos[0], isl.pos[1])
	gen.terrain.stream_around(hill, 999)
	player.global_position = Vector3(hill.x + 0.37, gen.terrain.terrain.height(hill.x + 0.37, hill.y + 0.61) + 1.0, hill.y + 0.61)
	await wait(90)
	var ground: float = gen.terrain.terrain.height(player.global_position.x, player.global_position.z)
	check(absf(player.global_position.y - ground) < 0.6, "standing in the island's middle: on the ground (y=%.2f, ground %.2f, peak %.0f m)" % [player.global_position.y, ground, isl.peak])
	var edge_x: float = floorf(hill.x / 64.0) * 64.0  # exactly on a chunk border
	player.global_position = Vector3(edge_x, gen.terrain.terrain.height(edge_x, hill.y + 5.0) + 1.0, hill.y + 5.0)
	await wait(90)
	check(player.global_position.y > gen.terrain.terrain.height(edge_x, hill.y + 5.0) - 0.6, "no hole on a chunk border")
	check(Vector2(isl.radius, 0).x * 2.0 >= 500.0, "islands are big: this one is %.1f km across" % (float(isl.radius) * 2.0 / 1000.0))
	var person: Node = people[0]
	var person_name := str(person.name)
	check(person.display_name == "Stranger" and not person._label.text.contains(person.real_name), "you don't know a stranger's name yet (nothing over their head: \"%s\")" % person._label.text)
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(person)
	check(person.display_name == person.real_name and box.last_line.contains(person.real_name), "talking to them: they introduce themselves (%s)" % person.real_name)
	box.close()

	# Save in this world, then load it from a different world: the saved world comes back.
	var saves: Node = root.get_node("SaveGame")
	var world: Node = root.get_node("World")
	var seed_before: int = world.world_seed
	var first_island: String = gen.world.islands[0].name
	saves.save_game()
	gen.build_seed(777)
	world.world_seed = 777
	check(gen.world.islands[0].name != first_island, "another seed builds another world")
	saves.load_game()
	await wait(2)
	check(world.world_seed == seed_before and gen.world.islands[0].name == first_island, "loading rebuilds the saved world")
	var again: Node = gen.get_node(person_name)
	check(again.display_name == again.real_name, "and remembers whose names you've learned")


func _distinct(a: Array) -> bool:
	return a.size() == a.reduce(func(seen: Dictionary, x: Variant) -> Dictionary: seen[x] = true; return seen, {}).size()
