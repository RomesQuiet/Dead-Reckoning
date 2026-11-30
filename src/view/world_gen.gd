extends "res://src/view/island_builder.gd"
## Node "Generated" in main.tscn: builds the seed's big islands (terrain_view.gd), their props and people
## (src/sim/worldgen.gd). SaveGame rebuilds it when a save has a different seed. People are named Gen_<n>.
## Plants and rocks grow per ground chunk (terrain_view.gd + src/sim/flora.gd), from each island's biome.
## Also keeps the sea under the player: the detailed water and the sea floor follow them, and a flat
## far sea reaches the horizon (the world is kilometres wide now).

const WorldGen := preload("res://src/sim/worldgen.gd")
const Save := preload("res://src/sim/save.gd")
const Living := preload("res://src/sim/living.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Factions := preload("res://src/sim/factions.gd")
const Word := preload("res://src/sim/word.gd")
const HazardsView := preload("res://src/view/hazards.gd")
const LIVING_EVERY := 10.0  ## real seconds between Living sim steps (= 10 game minutes)
const TerrainView := preload("res://src/view/terrain_view.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const PROP_RANGE := 120.0  ## metres: generated houses/trees further than this aren't drawn (dev Mac FPS)
const ACTIVE_RANGE := 200.0  ## generated people further than this are frozen + hidden (no ground loaded there)
const PEOPLE_RANGE := 90.0  ## metres: generated people further than this aren't drawn (and cast no shadow)
const FAR_SEA := 9000.0

@export var generate_start := true  ## the real game: a small generated start island at the origin (the test world: false)

var built_seed: int = -1
var world: Dictionary = {}  ## the last generate() result (islands, props, people)
var ledger: Dictionary = {}  ## region numbers per island id (src/sim/ledger.gd), saved by SaveGame
var politics: Dictionary = {}  ## factions (src/sim/factions.gd): {"factions": {id: ...}}, saved by SaveGame
var faction_config: Dictionary = Data.load_json("res://data/factions.json")
var known: Dictionary = {}  ## {island name: {rep, bounty, members}}: what each island knows of the player (src/sim/word.gd)
var _word_left := 0.0
var terrain: Node3D  ## terrain_view.gd
var hazards: Node3D  ## hazards.gd: the sea's reefs and squalls
var _people: Array = []
var _check_left := 0.0
var _far_sea: MeshInstance3D
var _living_left := LIVING_EVERY
var _living_minutes := -1.0
var _living_rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("world_gen")
	_make_far_sea()
	_make_storm_wall()
	build_seed(World.world_seed)


func build_seed(seed: int) -> void:
	for c in get_children():
		if c == _far_sea or c.name == "StormWall":
			continue
		remove_child(c)  # out of the tree (and its groups) at once, so a load right after sees only the new world
		c.queue_free()
	var config := Data.load_json("res://data/worldgen.json")
	world = WorldGen.generate(seed, config, generate_start)
	ledger = Ledger.create(world.islands, config, seed)
	politics = Factions.create(seed, world.islands, ledger, faction_config, config)
	_enlist(seed)
	_living_minutes = -1.0
	built_seed = seed
	terrain = TerrainView.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.setup(world.islands, config.biomes)
	hazards = HazardsView.new()
	hazards.name = "Hazards"
	hazards.islands = world.islands
	add_child(hazards)
	var before := get_child_count()
	build(world.props)
	for i in range(before, get_child_count()):  # houses, trees, docks: not drawn far away
		for m: MeshInstance3D in get_child(i).find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = PROP_RANGE
	_people = []
	for i in world.people.size():
		var person: Dictionary = world.people[i]
		var npc := CHARACTER.instantiate()
		npc.name = person.get("node", "Gen_%d" % i)  # start island people have fixed names (quests point at them)
		npc.stats = person
		npc.position = Vector3(person.home[0], float(person.get("home_y", 0.0)) + 0.3, person.home[1])
		add_child(npc)
		for g: GeometryInstance3D in npc.find_children("*", "GeometryInstance3D", true, false):  # towns are full now: the dev Mac's FPS
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.visibility_range_end = PEOPLE_RANGE
		_people.append(npc)
		_set_active(npc, false)  # wakes up once the ground under them is built
	if generate_start:
		_place_at_start()


## Some islanders serve whoever rules their island: navy sailors on the government's island, soldiers on a
## kingdom's, pirates in a crew's hideout (its thugs, plus one more). Decided before the bodies are made.
func _enlist(seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 77
	var island_control := {}
	for r: Dictionary in ledger.values():
		island_control[r.name] = r.control
	var enlisted := {}  # {island: how many serve there}
	var rebels_on := {}  # {island: true} once its secret rebel is chosen
	for person: Dictionary in world.people:
		var control: String = island_control.get(person.get("island", ""), "independent")
		if not politics.factions.has(control) or person.id.begins_with("start_"):
			continue
		var f: Dictionary = politics.factions[control]
		var serving: String = "navy" if f.kind == "government" else control
		var is_thug: bool = person.get("role") == "thug"
		var n: int = enlisted.get(person.island, 0)
		if f.kind == "government" and n == 1:  # the capital also has a World Government official (talk to them to join it)
			enlisted[person.island] = 2
			_serve(person, "government", "official of %s" % politics.factions.government.name, "official", 0.3, 0.2)
		elif (f.kind == "pirates" and is_thug) or n == 0 or (f.kind == "pirates" and rng.randf() < 0.3):
			enlisted[person.island] = n + 1
			var kind: Dictionary = faction_config.kinds[politics.factions[serving].kind]
			var label: String = "%s of %s" % [kind.member, politics.factions[serving].name] if f.kind != "government" else "navy sailor"
			_serve(person, serving, label, "pirate" if f.kind == "pirates" else "soldier", 0.6, 0.5 if f.kind != "pirates" else 0.7)
		elif f.kind in ["government", "kingdom"] and not rebels_on.has(person.island) and person.get("role") != "trader":
			# Under a crown or the government, someone is secretly with the rebels: no uniform, nobody can tell.
			# They tell you only once they count you as a friend (dialogue_box.gd) - nobody knows what nobody told them.
			rebels_on[person.island] = true
			person.faction = "rebels"
			person.faction_label = "with %s" % politics.factions.rebels.name
			person.secret = true


## Someone takes a faction's colours: what they're seen as, their job, and the nerve it takes.
func _serve(person: Dictionary, faction_id: String, label: String, role: String, bravery: float, aggression: float) -> void:
	person.faction = faction_id
	person.faction_label = label
	person.role = role
	person.produces = ""
	person.wage = 3
	person.traits.bravery = maxf(person.traits.bravery, bravery)
	person.traits.aggression = maxf(person.traits.aggression, aggression)


## Real game: solid ground on the start island, you standing in its little town, the boat at its dock.
func _place_at_start() -> void:
	terrain.stream_around(Vector2.ZERO, 999)
	var town: Dictionary = world.islands[0].towns[0]
	var player := get_parent().get_node_or_null("Player")
	if player:
		player.respawn_point = Vector3(town.pos[0] + 2.0, float(town.height) + 0.5, town.pos[1] + 2.0)
		player.global_position = player.respawn_point
	var boat := get_parent().get_node_or_null("Boat")
	var dock := find_child("StartDock", false, false)
	if player and boat and dock:
		player.moor_at_dock(boat, dock)
		boat.set("_start_transform", boat.global_transform)  # a wreck is towed back here


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_follow(player.global_position)
	_word_left -= delta
	if _word_left <= 0.0:
		refresh_known()
	_living_left -= delta
	if _living_left <= 0.0:
		_living_left = LIVING_EVERY
		live()
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = 0.5
	for npc in _people:  # untyped: a removed person is a freed object
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out and not npc.aboard:
			var near: bool = npc.global_position.distance_to(player.global_position) < ACTIVE_RANGE
			var ready: bool = terrain.ground_ready(npc.global_position.x, npc.global_position.z)
			if near and not ready and npc.following:  # crew/friends by you: stay in sight, held still until there's ground to stand on
				npc.set_physics_process(false)
				npc.visible = true
			else:
				_set_active(npc, near and ready)


## Everyone on every island lives on (src/sim/living.gd), near or far: frozen people catch up on their
## routine first (needs, wages, what they're doing), then meals, debts and meetings are worked out.
func live() -> void:
	var now: float = World.clock.minutes
	_living_rng.seed = hash([World.world_seed, int(now)])
	if _living_minutes < 0.0:
		_living_minutes = now
	var hours := (now - _living_minutes) / 60.0
	_living_minutes = now
	if hours <= 0.0:
		return
	var folk: Array = []
	for npc in _people:
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out and not npc.aboard:
			if not npc.is_physics_processing():
				npc._update_routine()  # frozen: no body to move, but the day still goes on
			folk.append(npc)
	var moves: Array = Ledger.step(ledger, hours / 24.0, now)
	Factions.step(politics, ledger, hours / 24.0, now, _living_rng, faction_config)
	for move: Dictionary in moves:
		_migrate_someone(move, now)
	var by_name := {}
	for r: Dictionary in ledger.values():
		by_name[r.name] = r
	for npc: Node in folk:
		var r := region_of(npc)
		npc.wage_factor = Ledger.wage_factor(r) if not r.is_empty() else 1.0
	Living.step(folk, now, hours, _living_rng, by_name, politics)


## When people leave an island (Ledger migration), sometimes one of them is someone the sim follows: they (and
## their family) really move: new home + work in the other island's town, a diary line. Only people far from
## you move (nobody vanishes in front of you), and never the start island's mentor/brute.
func _migrate_someone(move: Dictionary, now: float) -> void:
	var from: Dictionary = ledger[move.from]
	var to: Dictionary = ledger[move.to]
	if _living_rng.randf() > minf(0.15 * move.people, 0.6):
		return
	var movers := _people.filter(func(n: Node) -> bool:
		return is_instance_valid(n) and n.island == from.name and not n.is_physics_processing() and not n.following and not n.id.begins_with("start_"))
	if movers.is_empty():
		return
	var who: Node = movers[_living_rng.randi() % movers.size()]
	var group: Array = [who] + movers.filter(func(n: Node) -> bool: return n.id in who.family)
	var town: Dictionary = {}
	for isl: Dictionary in world.islands:
		if isl.name == to.name:
			town = isl.towns[0]
	if town.is_empty():
		return
	for k in group.size():
		var n: Node = group[k]
		var home := Vector2(town.pos[0], town.pos[1]) + Vector2.from_angle(_living_rng.randf() * TAU) * float(town.radius) * 0.4 + Vector2(1.6 * k, 0)
		var work := Vector2(town.pos[0], town.pos[1]) + Vector2.from_angle(_living_rng.randf() * TAU) * float(town.radius) * 0.8
		for s: Dictionary in n._routine:
			s.place = [home.x, home.y] if s.doing in ["sleep", "eat"] else [work.x, work.y]
		n.island = to.name
		n._home = Vector3(home.x, float(town.height), home.y)
		n.global_position = n._home + Vector3.UP * 0.3
		Living.write(n, now, "left %s for %s, looking for a better life" % [from.name, to.name])


## What every island knows of the player now (word travels). Called every 2 s and right after a deed.
func refresh_known() -> void:
	_word_left = 2.0
	var player := get_tree().get_first_node_in_group("player")
	if player == null or world.is_empty() or player.get("word") == null:
		return
	known = Word.update(player.word, world.islands, World.clock.minutes, float(World.config.get("word_km_per_day", 4.0)))


## What `island` (a name; "" = unknown) knows of the player: {rep: {faction: n}, bounty: {faction: coins}, members: [faction]}.
func known_at(island: String) -> Dictionary:
	return known.get(island, Word.known_empty())


## The island a point belongs to, or the nearest one at sea (its name).
func island_near(p: Vector3) -> String:
	var best := ""
	var best_d := INF
	for isl: Dictionary in world.get("islands", []):
		var d := Vector2(p.x - isl.pos[0], p.z - isl.pos[1]).length() - float(isl.radius)
		if d < best_d:
			best_d = d
			best = isl.name
	return best


## The island a point is ON (inside its shore radius), or "" at sea.
func island_on(p: Vector3) -> String:
	for isl: Dictionary in world.get("islands", []):
		if Vector2(p.x - isl.pos[0], p.z - isl.pos[1]).length() < float(isl.radius):
			return isl.name
	return ""


## Where a character's people are: their island, or (crew, travellers) the one they're nearest.
func island_of(npc: Node3D) -> String:
	return npc.island if npc.island != "" else island_near(npc.global_position)


func region_of(npc: Node) -> Dictionary:
	for r: Dictionary in ledger.values():
		if r.name == npc.island:
			return r
	return {}


## What someone tells you: their own day first; otherwise their island's news; traders also pass on
## what they've heard from other islands.
func news_for(npc: Node) -> String:
	var now: float = World.clock.minutes
	var own := Living.news_line(npc, now)
	if own != "":
		return own
	var r := region_of(npc)
	if r.is_empty():
		return ""
	if npc.role == "trader":
		var heard := Ledger.rumor_from_elsewhere(ledger, r.id, now, _news_delays(r.name))
		if heard != "":
			return heard
	return Ledger.talk_line(r, now)


## Game minutes for news from each island (by region id) to reach `here` by ship: traders only pass on what arrived.
func _news_delays(here: String) -> Dictionary:
	var at := Vector2.ZERO
	for isl: Dictionary in world.islands:
		if isl.name == here:
			at = Vector2(isl.pos[0], isl.pos[1])
	var out := {}
	var kmpd := float(World.config.get("word_km_per_day", 4.0))
	for i in world.islands.size():
		var isl: Dictionary = world.islands[i]
		out[isl.get("id", "gen_%d" % i)] = at.distance_to(Vector2(isl.pos[0], isl.pos[1])) / 1000.0 / kmpd * 1440.0
	return out


func ledger_state() -> Dictionary:
	return ledger.duplicate(true)


func politics_state() -> Dictionary:
	return politics.duplicate(true)


## Saved faction numbers, checked; factions not in this world are ignored.
func load_politics(data: Variant) -> void:
	if not data is Dictionary or not data.get("factions") is Dictionary:
		return
	for id: String in politics.factions:
		var saved: Variant = data.factions.get(id)
		if not saved is Dictionary:
			continue
		var f: Dictionary = politics.factions[id]
		f.strength = maxf(Save.number(saved.get("strength"), f.strength), 0.0)
		f.wealth = maxf(Save.number(saved.get("wealth"), f.wealth), 0.0)
		if saved.get("relations") is Dictionary:
			for other: String in f.relations:
				f.relations[other] = clampf(Save.number(saved.relations.get(other), f.relations[other]), -100.0, 100.0)


## Name + colour of whoever rules a region ("" = nobody).
func ruler_of(region: Dictionary) -> Dictionary:
	return politics.factions.get(region.get("control", ""), {})


## A save's numbers, checked (it's a file players can edit): unknown regions and bad values are ignored.
func load_ledger(data: Variant) -> void:
	if not data is Dictionary:
		return
	for id: String in ledger:
		var saved: Variant = data.get(id)
		if not saved is Dictionary:
			continue
		var r: Dictionary = ledger[id]
		r.population = maxi(int(Save.number(saved.get("population"), r.population)), 0)
		r.food = maxf(Save.number(saved.get("food"), r.food), 0.0)
		r.wealth = maxf(Save.number(saved.get("wealth"), r.wealth), 25.0)
		r.mood = clampf(Save.number(saved.get("mood"), r.mood), 0.0, 1.0)
		r.unrest = saved.get("unrest") == true
		r.control = saved.get("control") if saved.get("control") is String else r.control
		r.news = []
		for n: Variant in saved.get("news", []) if saved.get("news") is Array else []:
			if n is Dictionary and n.get("text") is String and n.get("kind") is String:
				r.news.append({"minutes": Save.number(n.get("minutes"), 0.0), "kind": n.kind, "text": n.text})


## Frozen people don't move; their day still runs in live() above.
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
	var wall := get_node_or_null("StormWall") as Node3D
	if wall:
		wall.visible = Vector2(p.x, p.z).length() > 3500.0  # from far inside it only showed as odd pale panels in the fog


## The barrier at the edge of the world: a dark wall of storm all round the sea (boat.gd pushes you back).
func _make_storm_wall() -> void:
	var wall := MeshInstance3D.new()
	wall.name = "StormWall"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 6000.0
	cyl.bottom_radius = 6000.0
	cyl.height = 600.0
	cyl.radial_segments = 128
	cyl.cap_top = false
	cyl.cap_bottom = false
	wall.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # seen from inside
	mat.albedo_color = Color(0.18, 0.2, 0.26, 0.7)
	wall.material_override = mat
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.position = Vector3(0, 250, 0)
	add_child(wall)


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
