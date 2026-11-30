extends "res://src/view/island_builder.gd"
## Node "Generated" in main.tscn: builds the seed's big islands (terrain_view.gd), their props and people
## (src/sim/worldgen.gd). SaveGame rebuilds it when a save has a different seed. People are named Gen_<n>.
## Also keeps the sea under the player: the detailed water and the sea floor follow them, and a flat
## far sea reaches the horizon (the world is kilometres wide now).

const WorldGen := preload("res://src/sim/worldgen.gd")
const TerrainView := preload("res://src/view/terrain_view.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const PROP_RANGE := 120.0  ## metres: generated houses/trees further than this aren't drawn (dev Mac FPS)
const ACTIVE_RANGE := 200.0  ## generated people further than this are frozen + hidden (no ground loaded there)
const FAR_SEA := 9000.0

var built_seed: int = -1
var world: Dictionary = {}  ## the last generate() result (islands, props, people)
var terrain: Node3D  ## terrain_view.gd
var _people: Array = []
var _check_left := 0.0
var _far_sea: MeshInstance3D


func _ready() -> void:
	add_to_group("world_gen")
	_make_far_sea()
	build_seed(World.world_seed)


func build_seed(seed: int) -> void:
	for c in get_children():
		if c == _far_sea:
			continue
		remove_child(c)  # out of the tree (and its groups) at once, so a load right after sees only the new world
		c.queue_free()
	world = WorldGen.generate(seed, Data.load_json("res://data/worldgen.json"))
	built_seed = seed
	terrain = TerrainView.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.setup(world.islands)
	var before := get_child_count()
	build(world.props)
	for i in range(before, get_child_count()):  # houses, trees, docks: not drawn far away
		for m: MeshInstance3D in get_child(i).find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = PROP_RANGE
	_people = []
	for i in world.people.size():
		var person: Dictionary = world.people[i]
		var npc := CHARACTER.instantiate()
		npc.name = "Gen_%d" % i
		npc.stats = person
		npc.position = Vector3(person.home[0], float(person.get("home_y", 0.0)) + 0.3, person.home[1])
		add_child(npc)
		_people.append(npc)
		_set_active(npc, false)  # wakes up once the ground under them is built


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_follow(player.global_position)
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = 0.5
	for npc in _people:  # untyped: a removed person is a freed object
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out:
			var near: bool = npc.global_position.distance_to(player.global_position) < ACTIVE_RANGE
			_set_active(npc, near and terrain.ground_ready(npc.global_position.x, npc.global_position.z))


## shortcut: frozen people don't live their day; the off-screen life is the Ledger/Living sim (M2.3).
func _set_active(npc: Node3D, on: bool) -> void:
	if npc.is_physics_processing() != on:
		npc.set_physics_process(on)
		npc.visible = on
		if on:
			npc.velocity = Vector3.ZERO


## Detailed water + sea floor stay under the player (snapped so the waves don't slide).
func _follow(p: Vector3) -> void:
	var main := get_parent()
	var water := main.get_node_or_null("Water") as Node3D
	if water:
		water.global_position = Vector3(snappedf(p.x, 4.0), water.global_position.y, snappedf(p.z, 4.0))
	var floor_body := main.get_node_or_null("SeaFloor") as Node3D
	if floor_body:
		floor_body.global_position = Vector3(snappedf(p.x, 10.0), floor_body.global_position.y, snappedf(p.z, 10.0))
	if _far_sea:
		_far_sea.global_position = Vector3(snappedf(p.x, 4.0), -0.4, snappedf(p.z, 4.0))


## A flat ring of sea from the edge of the detailed water to the horizon (same shader, no waves).
func _make_far_sea() -> void:
	var water := get_parent().get_node_or_null("Water") as MeshInstance3D
	if water == null:
		return
	var inner := 190.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 64
	for s in segments:
		var a := TAU * s / segments
		var b := TAU * (s + 1) / segments
		var p := [Vector3(cos(a) * inner, 0, sin(a) * inner), Vector3(cos(a) * FAR_SEA, 0, sin(a) * FAR_SEA),
			Vector3(cos(b) * inner, 0, sin(b) * inner), Vector3(cos(b) * FAR_SEA, 0, sin(b) * FAR_SEA)]
		for v: int in [0, 2, 1, 1, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p[v])
	_far_sea = MeshInstance3D.new()
	_far_sea.name = "FarSea"
	_far_sea.mesh = st.commit()
	var mat: ShaderMaterial = water.get_surface_override_material(0).duplicate()
	mat.set_shader_parameter("wave_height", 0.0)
	_far_sea.material_override = mat
	_far_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far_sea)
