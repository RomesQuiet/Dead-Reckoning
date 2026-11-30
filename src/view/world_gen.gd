extends "res://src/view/island_builder.gd"
## Node "Generated" in main.tscn: builds the seed's islands, props and people (src/sim/worldgen.gd).
## SaveGame rebuilds it when a save has a different seed. Generated people are named Gen_<n> (save keys).

const WorldGen := preload("res://src/sim/worldgen.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const PROP_RANGE := 90.0  ## metres: generated props further than this aren't drawn (dev Mac: 36 -> 42 FPS; 47 without the generated world)

var built_seed: int = -1
var world: Dictionary = {}  ## the last generate() result (islands, props, people)


func _ready() -> void:
	add_to_group("world_gen")
	build_seed(World.world_seed)


func build_seed(seed: int) -> void:
	for c in get_children():
		remove_child(c)  # out of the tree (and its groups) at once, so a load right after sees only the new world
		c.queue_free()
	world = WorldGen.generate(seed, Data.load_json("res://data/worldgen.json"))
	built_seed = seed
	build(world.props)
	for body in get_children():  # houses, trees, docks: not drawn far away (the island itself always is)
		if not str(body.name).begins_with("GenIsland"):
			for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_end = PROP_RANGE
	for i in world.people.size():
		var person: Dictionary = world.people[i]
		var npc := CHARACTER.instantiate()
		npc.name = "Gen_%d" % i
		npc.stats = person
		npc.position = Vector3(person.home[0], 0.2, person.home[1])
		add_child(npc)
