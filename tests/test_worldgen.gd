extends "res://tests/test_base.gd"
## Phase 1.5 S7: world seed v0. Same seed = same world; islands don't overlap; people are valid, stand on
## their island, and hide their name until they introduce themselves; a save rebuilds its own world.

const WorldGen := preload("res://src/sim/worldgen.gd")
const Validate := preload("res://src/sim/validate.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var config := Data.load_json("res://data/worldgen.json")
	var a := WorldGen.generate(42, config)
	check(JSON.stringify(a) == JSON.stringify(WorldGen.generate(42, config)), "same seed = exactly the same world")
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
	var floating := people.filter(func(n: Node) -> bool: return not n.is_on_floor() or n.global_position.y < -1.0)
	check(not people.is_empty() and floating.is_empty(), "generated people stand on their islands (physics) %s" % str(floating.map(func(n: Node) -> String: return str(n.name))))
	var person: Node = people[0]
	var person_name := str(person.name)
	check(person.display_name == "Stranger" and person._label.text.begins_with("Stranger"), "you don't know a stranger's name yet")
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(person)
	check(person.display_name == person.real_name and box.get_node("Box/Label").text.contains(person.real_name), "talking to them: they introduce themselves (%s)" % person.real_name)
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
