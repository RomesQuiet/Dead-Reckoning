extends "res://src/view/island_builder.gd"
## Node "Generated" in main.tscn: builds the seed's big islands (terrain_view.gd), their props and people
## (src/sim/worldgen.gd). SaveGame rebuilds it when a save has a different seed. People are named Gen_<n>.
## Plants and rocks grow per ground chunk (terrain_view.gd + src/sim/flora.gd), from each island's biome.
## Also keeps the sea under the player: the detailed water and the sea floor follow them, and a flat
## far sea reaches the horizon (the world is kilometres wide now).

const Customs := preload("res://src/sim/customs.gd")
const Mirrors := preload("res://src/view/mirrors.gd")
const Spans := preload("res://src/sim/spans.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Save := preload("res://src/sim/save.gd")
const Living := preload("res://src/sim/living.gd")
const Routine := preload("res://src/sim/routine.gd")
const FarHouse := preload("res://src/view/far_house.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Factions := preload("res://src/sim/factions.gd")
const Word := preload("res://src/sim/word.gd")
const Traits := preload("res://src/sim/traits.gd")
const Market := preload("res://src/sim/market.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
const MerchantShip := preload("res://src/view/merchant_ship.gd")
const SHIP_SIGHT := 1500.0  ## merchant ships closer than this to you are drawn (the rest sail on as data)
const HazardsView := preload("res://src/view/hazards.gd")
var sky: Node3D
const AmbientShips := preload("res://src/view/ambient_ships.gd")
const Order := preload("res://src/sim/order.gd")
const Sites := preload("res://src/sim/sites.gd")
const SeaRoute := preload("res://src/sim/sea_route.gd")
const OrderShips := preload("res://src/view/order_ships.gd")
const LIVING_EVERY := 10.0  ## seconds at normal speed between Living sim steps (= 10 game minutes, at any speed)
const FAST_STEPS_USEC := 3000  ## time a frame may give those steps while time runs fast (one a frame would fall behind)
const TerrainView := preload("res://src/view/terrain_view.gd")
const Waves := preload("res://src/sim/waves.gd")
const Cloth := preload("res://src/view/cloth.gd")
const TerrainCache := preload("res://src/view/terrain_cache.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const PROP_RANGE := 120.0  ## metres: generated houses/trees further than this aren't drawn (dev Mac FPS)
const INDOOR_RANGE := 30.0  ## beds and chests: only seen through a door or from inside
const DETAIL_RANGE := 80.0  ## a house's trim, shutters and stones (merged apart): its walls and roof go to PROP_RANGE
const LANDMARK_RANGE := 2500.0  ## walls, towers and halls of Marine places: seen from the sea
const SMALL_PROP := 3.0  ## smaller than this (m): clutter, furniture, panes
const SMALL_PROP_RANGE := 70.0  ## each piece is its own draw call, and past this it is a few pixels
const ACTIVE_RANGE := 90.0  ## generated people further than this are frozen (and not drawn)
const ERRAND_RANGE := 200.0  ## ...except followers and body carriers
const PEOPLE_RANGE := 90.0  ## metres: generated people further than this aren't drawn (and cast no shadow)
const FAR_SEA := 9000.0
const BG_NEAR := 70.0  ## awake islanders within this of you get a body...
const BG_GONE := 110.0  ## ...and lose it beyond this (their state goes back into the population)
const CROWD_AHEAD := 25.0  ## metres in front of you that the crowd gathers round
const CROWD_APART := 7.0  ## metres between two who come in (they find each other for a chat within 12, pastime.gd)
const CROWD_LEFT := 30.0  ## a stranger further than this behind your back makes room for one ahead (nearer if it's empty there)
const CROWD_FAR := 55.0  ## metres from the camera where nobody notices one more
const ERRANDS := 45  ## % of strangers who have business in town, for each two hours of the day...
const ERRANDS_KNOWN := 30  ## ...and of the islanders with a name
const KEEP_THEIR_POST := ["trader", "soldier", "navigator", "hermit"]  ## (you look for them at their place)
const ERRAND_WALK := 90.0  ## metres they walk to the square for it; from further off they go a few streets on
var _crowd_at := Vector3.INF
var _crowd_open := 8  ## checks (half seconds) in which anyone may appear anywhere: you have only just come
const POPULATION_MAX := 1000000  ## all islands together: every island gets its Ledger head count (556k in a typical world: 2.5 GB, 11 s to make)
static var population_max := POPULATION_MAX  ## tests lower it (test_base: hundreds of world steps must stay quick)

@export var generate_start := true  ## the real game: a small generated start island at the origin (the test world: false)

var built_seed: int = -1
var world: Dictionary = {}  ## the last generate() result (islands, props, people)
var ledger: Dictionary = {}  ## region numbers per island id (src/sim/ledger.gd), saved by SaveGame
var politics: Dictionary = {}  ## factions (src/sim/factions.gd): {"factions": {id: ...}}, saved by SaveGame
var faction_config: Dictionary = Data.load_json("res://data/factions.json")
var population: RefCounted  ## everyone on every island as data (src/bridge/PopulationBridge.cs, Phase 1.7 C3)
var _row_moves: Array = []  ## the Ledger's migrations not yet done by the rows (the people's tick was busy)
var _born := {"seed": -1, "counts": {}}  ## each island's head count when its world was made: rows are always rebuilt from these (a grown Ledger would shift every row)
var _bg: Dictionary = {}  ## {population row: character}: the many who have a body right now (near you)
var _config: Dictionary = {}  ## data/worldgen.json, for making their bodies
var racks: Dictionary = {}  ## balls lying ready by the land guns somebody has fired: gun -> [balls, day] (land_gun.gd), saved
var lane_cargo: Dictionary = {}  ## what the traders of the lanes near you have aboard (ambient_ships.gd cargo_of), saved
var shipments: Array = []  ## ships at sea with cargo (ADR-001; src/sim/market.gd), saved
var _ports: Dictionary = {}  ## {region id: [x, z, radius]}: where each island's ships leave and land
var known: Dictionary = {}  ## {island name: {rep, bounty, members}}: what each island knows of the player (src/sim/word.gd)
var _word_left := 0.0
var terrain: Node3D  ## terrain_view.gd
var ambient: Node3D  ## ambient_ships.gd: the sea's traffic
var hazards: Node3D  ## hazards.gd: the sea's reefs and squalls
var order: RefCounted  ## the world order (ADR-005): every pirate crew and Marine unit (src/bridge/OrderBridge.cs), saved
var order_view: Node3D  ## order_ships.gd: the crews' and units' ships you can see
var router: RefCounted  ## sea_route.gd: wind-aware routes round the islands, for every ship
const Wrongs := preload("res://src/view/wrongs.gd")
var wrongs := {}  ## {island name: [what was done there, by whom, when]} (src/view/wrongs.gd; saved)
const TradePosts := preload("res://src/view/trade_posts.gd")
const Notices := preload("res://src/sim/notices.gd")
const Books := preload("res://src/sim/books.gd")
const Times := preload("res://src/sim/times.gd")
const PriceNews := preload("res://src/sim/price_news.gd")
var asked := {}  ## what things cost on every island, day by day: what word of it has reached another (saved)
const Hoards := preload("res://src/view/hoards.gd")
var hoards: Array = []  ## what lies hidden in the ground and in wrecks (src/view/hoards.gd; saved)
const Forts := preload("res://src/view/forts.gd")
var posts := {}  ## {Marine post: what its pay chest and stores hold} (src/view/forts.gd; saved)
const Chests := preload("res://src/view/chests.gd")
var chests := {}  ## {house: what its people keep in the chest} (src/view/chests.gd; saved)
const Arms := preload("res://src/view/arms.gd")
var arms := {}  ## {whose: {iron, timber}}: the weapons of crews, units and posts that aren't in somebody's hands (src/view/arms.gd; saved)
var shops := {}  ## {trader id: what they have on them, on their bench and in their store} (src/sim/shop.gd; saved)
var heirs := {}  ## {dead trader id: who has their store now} (src/view/heirs.gd; saved)
var empty_posts: Array = []  ## stores whose keeper is dead: somebody takes them over in a while
var notices := {}  ## {island name: [notices on its boards]} (src/sim/notices.gd; saved)
const Breakage := preload("res://src/view/breakage.gd")
var breakage: Node3D  ## breakage.gd: what broke, its pieces, felled trees, fires (what it writes down: `broken`)
var mail: Array = []  ## war news still at sea: {arrive, island (index), text}
var boards: Dictionary = {}  ## {island name: {stamp, posters}}: what its notice board shows
var _order_news_day := {}  ## {island index: [day, count]}: at most a few pieces of order news per island a day
var _people: Array = []
var _check_left := 0.0
var _far_sea: MeshInstance3D
var _living_left := LIVING_EVERY
var _living_minutes := -1.0
var _living_rng := RandomNumberGenerator.new()
const Voyages := preload("res://src/view/voyages.gd")
var _met_owed := 0.0  ## ...and those you have met (they live at any speed: law 9)
var _met_beat := 0.0  ## game hours since they last did while time runs fast
var _off := {}  ## {island name: rows it has to have fewer (more) than its Ledger's heads: people with a name who came (went, died)}
var _doors := {}  ## house name -> people given a door there since the world was made
var _folk_owed := 0.0  ## game hours the townspeople have still to live: not stepped while time runs fast
var _streets: Dictionary = {}  ## {town tag: [street path props]}: what street_at() looks through


func _ready() -> void:
	add_to_group("world_gen")
	get_node("/root/Settings").apply_scene(get_parent())  # the sun's shadows as you chose them
	_make_sea_mesh()
	_make_far_sea()
	_make_storm_wall()
	var wakes: MeshInstance3D = preload("res://src/view/wake.gd").new()
	wakes.name = "Wakes"
	add_child(wakes)
	var water_sim: Node = load("res://src/view/water_sim.gd").new()  # the real water round you (ripples, wakes, splashes)
	water_sim.name = "WaterSim"
	add_child(water_sim)
	var lee: Node = load("res://src/view/lee.gd").new()  # calm water behind the islands
	lee.name = "Lee"
	add_child(lee)
	var water_life: Node = load("res://src/view/water_life.gd").new()  # spray, wet people, seas over the rail
	water_life.name = "WaterLife"
	add_child(water_life)
	var spray: Node = load("res://src/view/spray.gd").new()  # drops and mist: surf, crests, bows, feet
	spray.name = "Spray"
	add_child(spray)
	var ship_life: Node = load("res://src/view/ship_life.gd").new()  # who is on each boat
	ship_life.name = "ShipLife"
	add_child(ship_life)
	var own_will: Node = load("res://src/view/own_will.gd").new()  # what people near you do because they want to
	own_will.name = "OwnWill"
	add_child(own_will)
	var batteries: Node = load("res://src/view/batteries.gd").new()  # the Marines at their own shore guns
	batteries.name = "Batteries"
	batteries.gen = self
	add_child(batteries)
	var wrecks: Node = load("res://src/view/wrecks.gd").new()  # what has gone down, on the sea floor
	wrecks.name = "Wrecks"
	add_child(wrecks)
	build_seed(World.world_seed)


func build_seed(seed: int) -> void:
	for c in get_children():
		if c == _far_sea or c.name in ["StormWall", "Wakes", "ShipLife", "OwnWill", "Batteries", "WaterSim", "Lee", "WaterLife", "Spray", "Wrecks"]:
			continue
		remove_child(c)  # out of the tree (and its groups) at once, so a load right after sees only the new world
		c.queue_free()
	_living_steps.clear()
	_loading("Charting the islands", 0.0)
	preload("res://src/view/props.gd").ask()
	var config := Data.load_json("res://data/worldgen.json")
	if OS.is_debug_build() and OS.get_environment("SMALL_WORLD") != "":  # (art probes: a world of a few islands loads in seconds)
		config.island_count = [int(OS.get_environment("SMALL_WORLD")), int(OS.get_environment("SMALL_WORLD"))]
	world = WorldGen.generate(seed, config, generate_start, func(f: float) -> void: _loading("Charting the islands", 0.18 * f))
	_streets = {}
	for prop: Dictionary in world.props:
		if prop.type == "path" and prop.has("town"):
			if not _streets.has(prop.town):
				_streets[prop.town] = []
			_streets[prop.town].append(prop)
	_loading("Counting the islanders", 0.19)
	ledger = Ledger.create(world.islands, config, seed)
	Market.set_spec(Data.load_json("res://data/goods.json"))
	for i in world.islands.size():  # what each island's land is good for (C4 markets)
		var rid: String = world.islands[i].get("id", "gen_%d" % i)
		if ledger.has(rid):
			ledger[rid].biome = world.islands[i].get("biome", "tropical")
		_ports[rid] = [world.islands[i].pos[0], world.islands[i].pos[1], float(world.islands[i].radius)]
	shipments = []
	lane_cargo = {}
	racks = {}
	lost_hands = {}
	Errands.quay.load_state([])
	Market.step(ledger, {}, 0.0, 0.0)  # every island's market opens with a normal stock
	politics = Factions.create(seed, world.islands, ledger, faction_config, config)
	_enlist(seed)
	TradePosts.plan(world)  # every trader their bench and store (ADR-020)
	shops = TradePosts.open(world, ledger, Errands.items)
	notices = {}
	_config = config
	_loading("Naming everyone in the world", 0.2)
	_build_population(seed)
	_loading("Raising pirate crews and the Marines", 0.2)
	_make_order(seed)
	_living_minutes = -1.0
	_folk_owed = 0.0
	built_seed = seed
	Waves.swell = float(posmod(seed, 628)) / 100.0
	_loading("Raising the mountains and digging the rivers", 0.25)
	TerrainCache.open(seed, WorldGen.BUILDER, world.islands)  # ground worked out before is not worked out again
	preload("res://src/view/building_cache.gd").open(seed, WorldGen.BUILDER, world.islands)  # houses worked out before (facade.gd): from memory or disk
	const Growth := preload("res://src/view/house_growth.gd")
	Growth.lands = world.islands.map(func(i: Dictionary) -> Array: return [Vector2(i.pos[0], i.pos[1]), float(i.radius), TerrainView.kind_of(i)])
	Growth.warm_houses()
	terrain = TerrainView.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.set_streets(_ground_marks())  # streets are painted on the ground (terrain.gdshader), not laid as flat objects
	terrain.setup(world.islands, config.biomes, func(f: float) -> void: _loading("Raising the mountains and digging the rivers", 0.25 + 0.1 * f))
	hazards = HazardsView.new()
	hazards.name = "Hazards"
	hazards.islands = world.islands
	add_child(hazards)
	_loading("Charting the sea lanes", 0.35)
	var ground: RefCounted = terrain.terrain
	router = SeaRoute.new(world.islands, func(p: Vector2) -> bool: return ground.height(p.x, p.y) > -1.6, Data.load_json("res://data/boats/sloop.json").polar)
	router.climate_seed = int(seed)  # routes read the wind and current of each place and time (sea_climate.gd)
	ambient = AmbientShips.new()
	ambient.name = "Traffic"
	ambient.setup(seed, world.islands)
	add_child(ambient)
	var grass := preload("res://src/view/grass_view.gd").new()
	grass.name = "Grass"
	grass.setup(terrain, _ground_marks())
	add_child(grass)
	var dressing := preload("res://src/view/dressing_view.gd").new()  # what fills yards, walls and wild land, and real stones in the streets
	dressing.name = "Dressing"
	dressing.setup(terrain, grass, world.props)
	add_child(dressing)
	dressing.warm()
	var imp := preload("res://src/view/impostor.gd").new()  # pictures of the trees for the far forests
	imp.name = "Impostors"
	add_child(imp)
	var doors := preload("res://src/view/door_swing.gd").new()  # house doors open as people walk up
	doors.name = "Doors"
	add_child(doors)
	var masonry := preload("res://src/view/masonry_view.gd").new()  # real bricks and stones on the walls near you
	masonry.name = "Masonry"
	add_child(masonry)
	var air := preload("res://src/view/ambience_view.gd").new()
	air.name = "Ambience"
	for extra: Array in [["Places", preload("res://src/view/places_view.gd")], ["Birds", preload("res://src/view/birds_view.gd")], ["Hideouts", preload("res://src/view/hideouts.gd")], ["Land", preload("res://src/view/land.gd")], ["Feast", preload("res://src/view/feast.gd")], ["TradePosts", preload("res://src/view/trade_posts.gd")], ["NoticeLife", preload("res://src/view/notice_life.gd")]]:  # what makes one island unlike the next
		var node: Node = extra[1].new()
		node.name = extra[0]
		node.gen = self
		add_child(node)
	add_child(air)
	breakage = Breakage.new()
	breakage.gen = self
	add_child(breakage)
	sky = SkyView.new()
	sky.name = "Sky"
	add_child(sky)
	order_view = OrderShips.new()
	order_view.name = "OrderShips"
	add_child(order_view)
	preload("res://src/view/props.gd").warm()
	preload("res://src/view/rock_maker.gd").warm()
	preload("res://src/view/tree_maker.gd").warm()
	_loading("Building the towns", 0.4)
	for p: Dictionary in world.props:
		if p.type == "store" or p.get("own", false):  # (set down on the real ground)
			p.y = terrain.terrain.height(p.pos[0], p.pos[1])
			world.posts[p.trader]["store_at" if p.type == "store" else "bench_at"][1] = p.y
	_build_props(_index_props(world.props))  # docks, shipyards, notice boards: everywhere, always (fast travel, yards)
	_loading("Waking the townsfolk", 0.5)
	_people = []
	_bg = {}
	_off = {}
	_doors = {}
	for i in world.people.size():
		if i % 40 == 0:
			_loading("Waking the townsfolk", 0.5 + 0.02 * i / world.people.size())
		var person: Dictionary = world.people[i]
		var npc := CHARACTER.instantiate()
		npc.name = person.get("node", "Gen_%d" % i)  # start island people have fixed names (quests point at them)
		npc.defer_model = true  # their 3D person is made when you come near (_set_active)
		npc.far_people_range = PEOPLE_RANGE
		npc.stats = person
		npc.stats.cloth = cloth_of(person.island)
		if person.get("stroll", false) and not person.has("node") and person.routine.size() > 1:
			var work: Array = person.routine[1].place
			npc.errands = _errands(person.name, person.role, Vector2(work[0], work[1]), ERRANDS_KNOWN)
		npc.position = Vector3(person.home[0], float(person.get("home_y", 0.0)) + 0.3, person.home[1])
		add_child(npc)
		for g: GeometryInstance3D in npc.find_children("*", "GeometryInstance3D", true, false):  # towns are full now: the dev Mac's FPS
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.visibility_range_end = PEOPLE_RANGE
		_people.append(npc)
		_set_active(npc, false)  # wakes up once the ground under them is built...
		npc.remove_meta("frozen_at")  # ...where their day has brought them by then
	_await_people(0.52, 0.7)  # the longest wait (a million people, made on all cores): counted on the bar
	if generate_start:
		_place_at_start()
	if DisplayServer.get_name() == "headless":  # (nothing is drawn: no shaders to compile)
		var loading := get_node_or_null("/root/Loading")
		if loading:
			loading.done()
	else:  # compile every shader now, behind the loading screen (it says done once it has: shader_warmup.gd)
		# ...and run one minute of the world's day now too: the first step compiles the C# simulation (Ledger, Living,
		# Factions, Order, Market), which was a 100-170 ms stall 15 s into play (2026-12-17 stutter pass)
		if not SaveGame.continue_after_load:  # (a save still to come: that would age the people it is about to fill in)
			warm_day()
		var warm := preload("res://src/view/shader_warmup.gd").new()
		warm.name = "ShaderWarmup"
		add_child(warm)


## Towns are built round you, not everywhere (2026-12-06 performance pass): a city world had 13,500 buildings =
## 220k nodes = 1 GB of RAM. Props sit in PROP_CELL-metre cells; cells within PROPS_LOAD of you are built (nearest
## first, a few ms a frame; your own cell at once), cells beyond PROPS_UNLOAD are freed. The builder is
## deterministic (no randomness), so a cell built again is the same as before. ALWAYS_BUILT types stay everywhere.
const PROP_CELL := 128.0
const PROPS_LOAD := 420.0
const PROPS_UNLOAD := 600.0
const PROPS_MS := 3.0  ## milliseconds a frame for building and taking away (it was 30 a frame, whatever they cost: 0.4 s freezes on the way into a town)
const PROPS_MS_COVERED := 40.0  ## ...behind the arrival screen
const ALL_AT_ONCE := 1000  ## a budget this big (tests, probes) builds everything near in this call
const PROPS_RESCAN := 8.0  ## metres you move before the cells are looked through again
const ALWAYS_BUILT := ["dock", "shipyard", "board", "island"]
var _prop_cells := {}  ## Vector2i -> [prop dicts]
var _built_cells := {}  ## Vector2i -> [nodes]
var _building: Array = []  ## [cell, next prop index]: the cell being built a few props a frame
var _props_settled_at := Vector2(INF, INF)
var _walls_task := -1  ## the walls of the houses in _building, worked out on worker threads
var _leaving: Array = []  ## houses behind you, taken away a few at a time


## Sorts props into cells; returns the ones built everywhere.
func _index_props(props: Array) -> Array:
	_walls_done()
	if _half:
		_half.free()
		_half = null
	_trades = {}
	_prop_cells = {}
	_built_cells = {}
	_building = []
	_props_settled_at = Vector2(INF, INF)
	var always: Array = []
	for p: Dictionary in props:
		if p.type in ALWAYS_BUILT or p.has("site"):  # Marine places are landmarks: there from far off
			always.append(p)
			continue
		var at := Vector2(p.pos[0], p.pos[1]) if p.has("pos") else (Vector2(p.from[0], p.from[1]) + Vector2(p.to[0], p.to[1])) / 2.0
		var key := Vector2i(floori(at.x / PROP_CELL), floori(at.y / PROP_CELL))
		if _prop_cells.has(key):
			_prop_cells[key].append(p)
		else:
			_prop_cells[key] = [p]
	return always


## Builds props as children (not drawn beyond PROP_RANGE, like before) and returns their nodes.
func _build_props(props: Array) -> Array:
	return _place_props(_make_props(props), props)


func _make_props(props: Array) -> Node3D:
	var aside := Node3D.new()  # built and merged out of the scene, then moved in whole (island_builder.into)
	into = aside
	rooms_later = true
	build(props)
	rooms_later = false
	into = null
	return aside


func _place_props(aside: Node3D, props: Array) -> Array:
	var made: Array = []
	var houses := {}
	for p: Dictionary in props:
		if p.type == "house":
			houses[str(p.get("name", ""))] = as_it_stands(p)
	for n: Node in aside.get_children():
		if broken.has(str(n.name)) and breakage:
			breakage.restore(n)
		merge_boxes(n)
		aside.remove_child(n)
		add_child(n)
		made.append(n)
		_set_ranges(n, str(n.name).begins_with("Marine"))
		if n.has_meta("half"):  # a house: one plain box + roof casts its shadow, not its dozens of pieces (2026-12-14)
			_shadow_proxy(n)
			FarHouse.ask(n, _arrays, houses.get(str(n.name), {}))
		if n.has_meta("room"):
			_bare.append(n)
	aside.free()
	return made


var _half: Node3D = null  ## a prop built and not yet put in its place (a house is spread over two frames)
var _bare: Array = []  ## houses whose room isn't furnished yet
var _bare_wait := 0


## Rooms are furnished when you come within FURNISH of them, one a frame (they are only drawn from INDOOR_RANGE, 30 m):
## the towns round you were full of tables nobody could see. `all`: every one of them, now.
const FURNISH := 60.0
func _furnish(center: Vector2, all := false) -> void:
	_bare_wait -= 1
	if _bare.is_empty() or (_bare_wait > 0 and not all):
		return
	var best := -1
	var best_d := FURNISH * FURNISH
	for i in range(_bare.size() - 1, -1, -1):
		var h: Variant = _bare[i]  # (untyped: it may have been taken away)
		if not is_instance_valid(h):
			_bare.remove_at(i)
			best -= 1
			continue
		if all:
			_furnish_one(h)
			continue
		var d := Vector2(h.global_position.x, h.global_position.z).distance_squared_to(center)
		if d < best_d:
			best_d = d
			best = i
	if all:
		_bare.clear()
	elif best >= 0:
		var t := Spans.start()
		_furnish_one(_bare[best])
		Spans.add("furnish", t)
		_bare.remove_at(best)
	else:
		_bare_wait = 15


func _furnish_one(house: Node3D) -> void:
	(house.get_meta("room") as Callable).call()
	house.remove_meta("room")
	var room := house.get_node("Inside")
	if broken.has(str(house.name)) and breakage:
		breakage.restore(house, room)
	merge_boxes(room)
	_set_ranges(room, false)


## From how far each piece is drawn, and whether it casts a shadow.
func _set_ranges(n: Node, landmark: bool) -> void:
	for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):  # street signs' labels too
		var small := m is MeshInstance3D and m.material_override != SkyView.glass() and m.material_override != SkyView.window_glow() and (m.global_transform * m.get_aabb()).get_longest_axis_size() < SMALL_PROP
		var parent := str(m.get_parent().name)
		var indoors := parent.begins_with("Bed") or parent.begins_with("Chest") or parent.begins_with("Inside")
		m.visibility_range_end = INDOOR_RANGE if indoors else SMALL_PROP_RANGE if small else LANDMARK_RANGE if landmark else DETAIL_RANGE if m.has_meta("fine") else PROP_RANGE
		if (landmark or str(n.name).begins_with("Wall")) and not (small or indoors or m.has_meta("fine")):
			m.layers = 1 | Mirrors.IN  # (in the picture the windows and puddles mirror)
		if small or indoors:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # a shadow is another draw call
		if m.material_override == SkyView.window_glow():  # the lamplight behind a window: not drawn by day (sky.gd _show_panes)
			m.add_to_group("night_pane")
			m.visible = SkyView.panes_lit


## True when the buildings round this point are in place (or there are none): people wait for them, like for ground.
func props_ready(x: float, z: float) -> bool:
	var at := Vector2i(floori(x / PROP_CELL), floori(z / PROP_CELL))
	for dx in range(-1, 2):  # the cells round it too: a house filed under the next cell can stand right here
		for dz in range(-1, 2):
			var key := at + Vector2i(dx, dz)
			if _prop_cells.has(key) and (not _built_cells.has(key) or (_building.size() > 0 and _building[0] == key)):
				return false
	return true


## Ground AND buildings ready under a point.
func ground_ready(x: float, z: float) -> bool:
	return terrain.ground_ready(x, z) and props_ready(x, z)


func prop_cells_built() -> int:
	return _built_cells.size()


## The trade of the town a house stands in: by its land, by the sea or not, and by its own dice.
const TRADES_OF := {"tropical": ["weavers", "gardeners", "potters"], "temperate": ["woodcutters", "gardeners", "beekeepers", "herders"], "autumn": ["woodcutters", "beekeepers", "smiths"], "snowy": ["woodcutters", "herders", "smiths"], "desert": ["potters", "weavers"],
	"volcanic": ["smiths", "potters"], "swamp": ["healers", "woodcutters"], "savanna": ["herders", "potters", "weavers"], "highland": ["herders", "smiths", "weavers"], "blossom": ["gardeners", "beekeepers", "weavers"], "badlands": ["smiths", "potters"], "jungle": ["healers", "gardeners", "woodcutters"]}
var _trades := {}  ## town -> trade


func _trade_of(body: Node3D, house_name: String) -> String:
	var town := StreetProps.town_of(house_name)
	if not _trades.has(town):
		var at := body.position
		var i := island_index(island_near(at)) if not world.is_empty() else -1
		var fit: Array = TRADES_OF.get(str(world.islands[i].get("biome", "")), ["gardeners"]).duplicate() if i >= 0 else ["gardeners"]
		if i >= 0 and terrain and terrain.terrain:
			for k in 8:  # the sea in sight: they live from it
				if terrain.terrain.height(at.x + cos(k * TAU / 8.0) * 130.0, at.z + sin(k * TAU / 8.0) * 130.0) < -0.4:
					fit += ["fishers", "fishers", "fishers", "chandlers"]
					break
		_trades[town] = str(fit[posmod(hash(town + "/trade/" + str(World.world_seed)), fit.size())])
	return _trades[town]


func _exit_tree() -> void:
	_walls_done()
	if population:
		population.Tidy()  # (what .NET still held at the very end crashed the closing program now and then)
	if _half:
		_half.free()
		_half = null


## Waits for the walls being worked out (normally they are ready long before).
func _walls_done() -> void:
	if _walls_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_walls_task)
	_walls_task = -1


var _busy := false  ## this frame already built or took away much: the houses in one piece (FarHouse.tick) wait for a quieter one
var _busy_frames := 0  ## ...but not for ever


## The arrival screen is up: nobody sees a long frame.
func _covered() -> bool:
	return terrain != null and terrain._arrival_left > 0.0


## Builds/frees town cells round `center`, for PROPS_MS of this frame (`budget` >= ALL_AT_ONCE: everything near, now).
func stream_props(center: Vector2, budget: int) -> void:
	var began := Time.get_ticks_usec()
	var most := (PROPS_MS_COVERED if _covered() else PROPS_MS) * 1000.0
	while not _leaving.is_empty() and (budget >= ALL_AT_ONCE or Time.get_ticks_usec() - began < most * 0.5):
		var n: Variant = _leaving.pop_back()
		if is_instance_valid(n):
			var t := Spans.start()
			var what: String = n.name if Spans.on else &""
			remove_child(n)
			n.free()
			Spans.add("gone " + what, t)
	while _stream_cell(center, budget >= ALL_AT_ONCE, began + int(most)):
		pass
	# One big job a frame (2026-12-28): a house, a room and a joined house in the same frame were 14-25 ms together.
	var full := budget < ALL_AT_ONCE and not _covered() and Time.get_ticks_usec() - began > 1500
	_busy_frames = _busy_frames + 1 if full else 0
	if not full or _busy_frames % 6 == 1:
		_furnish(center, budget >= ALL_AT_ONCE)
	_busy = budget < ALL_AT_ONCE and not _covered() and Time.get_ticks_usec() - began > 1500 and _busy_frames % 3 != 2


## One cell's turn: chooses the nearest one missing, or goes on with the one begun. True = go on with the next.
func _stream_cell(center: Vector2, at_once: bool, until: int) -> bool:
	var mine := Vector2i(floori(center.x / PROP_CELL), floori(center.y / PROP_CELL))
	at_once = at_once or (_prop_cells.has(mine) and (not _built_cells.has(mine) or (not _building.is_empty() and _building[0] == mine)))  # never stand in a town that isn't there
	if _building.is_empty() and center.distance_to(_props_settled_at) < PROPS_RESCAN:
		return false
	if _building.is_empty():
		for key: Vector2i in _built_cells.keys():
			if _cell_center(key).distance_to(center) > PROPS_UNLOAD * TerrainView.wide():
				for n: Variant in _built_cells[key]:
					if is_instance_valid(n):
						_leaving.append(n)
				_built_cells.erase(key)
		var best := INF
		var best_key := Vector2i.ZERO
		var r := int(ceil(PROPS_LOAD * TerrainView.wide() / PROP_CELL))
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var key := mine + Vector2i(dx, dz)
				if not _prop_cells.has(key) or _built_cells.has(key):
					continue
				var d := _cell_center(key).distance_to(center)
				if d <= PROPS_LOAD * TerrainView.wide() and d < best:
					best = d
					best_key = key
		if best == INF:
			_props_settled_at = center
			return false
		_built_cells[best_key] = []
		_building = [best_key, 0]
		var houses: Array = _prop_cells[best_key].filter(func(p: Dictionary) -> bool: return p.type == "house")
		if not houses.is_empty():
			var work := func(i: int) -> void: walls_ahead(houses[i])
			_walls_task = WorkerThreadPool.add_group_task(work, houses.size(), 3, true, "walls of a town")  # (before the distant hills, which are low priority)
	if _walls_task >= 0 and not at_once and not WorkerThreadPool.is_group_task_completed(_walls_task):
		return false
	_walls_done()
	var key: Vector2i = _building[0]
	var list: Array = _prop_cells[key]
	while _building[1] < list.size():
		if not at_once and Time.get_ticks_usec() > until:
			return false
		var p: Dictionary = list[_building[1]]
		var alone: bool = p.type == "house" and not at_once and not _covered()  # a house can't be cut: each half gets a frame of its own
		if _half == null:
			if alone and Time.get_ticks_usec() - (until - int(PROPS_MS * 1000.0)) > 1000:
				return false
			var t0 := Spans.start()
			_half = _make_props([p])
			Spans.add("make " + str(p.type), t0)
			if alone or (not at_once and Time.get_ticks_usec() > until):
				return false
		var t1 := Spans.start()
		_built_cells[key].append_array(_place_props(_half, [p]))
		Spans.add("place " + str(p.type), t1)
		_half = null
		_building[1] += 1
		if alone:
			return false
	_building = []
	_props_settled_at = Vector2(INF, INF)
	return at_once or Time.get_ticks_usec() < until


func _cell_center(key: Vector2i) -> Vector2:
	return Vector2((key.x + 0.5) * PROP_CELL, (key.y + 0.5) * PROP_CELL)


## The world order (ADR-005): every crew and Marine unit, from this world's islands and people. The pirate factions
## are the sea rulers; the HQ stands on the World Government's island. Then the Marine bases, fortresses, HQ and
## the shipyards get their spots (flattened before the terrain is built: src/sim/sites.gd).
func _make_order(seed: int) -> void:
	var isl: Array = []
	var index := {}
	for i in world.islands.size():
		var w: Dictionary = world.islands[i]
		var rid: String = w.get("id", "gen_%d" % i)
		index[rid] = i
		var r: Dictionary = ledger.get(rid, {})
		var control: String = r.get("control", "")
		var kingdom: bool = politics.factions.has(control) and politics.factions[control].kind == "kingdom"
		isl.append({"id": rid, "name": w.name, "x": float(w.pos[0]), "z": float(w.pos[1]), "radius": float(w.radius),
			"population": int(float(r.get("population", 0)) * float(_born.get("scale", 1.0))), "kingdom": kingdom, "control": control})
	var rulers: Array = []
	var hq := 0
	for fid: String in politics.factions:
		var f: Dictionary = politics.factions[fid]
		if f.kind == "pirates":
			rulers.append({"faction": fid, "home": index.get(f.home, 0), "name": f.name, "leader": f.get("leader", "")})
		elif f.kind == "government":
			hq = index.get(f.home, 0)
	order = Order.make(seed, isl, rulers, _config, hq, World.clock.minutes)
	world.props += Sites.make(seed, world.islands, order.Sites(), Order.cfg(), preload("res://src/sim/terrain.gd").new(world.islands))
	wrongs = {}
	arms = {}
	chests = {}
	posts = {}
	hoards = []
	asked = {}
	Hoards.forget()
	Forts.forget()
	ruins = {}
	broken = {}
	preload("res://src/sim/flora.gd").gone = {}
	var with_yard: Array = []
	var houses: Array = []
	for i in world.islands.size():
		if world.islands[i].get("sites", []).any(func(s: Dictionary) -> bool: return s.kind == "shipyard"):
			with_yard.append(i)
		houses.append(world.islands[i].get("towns", []).reduce(func(n: int, t: Dictionary) -> int: return n + int(t.get("houses", 0)), 0))
	order.OpenHarbours(with_yard, houses, ledger)  # ADR-009: fleets, purses, what is on the stocks
	_order_news_day = {}


## What is on a shipyard's slip now, from the world's books (ADR-009, csharp/Sim/Harbour.cs): {ship ("" = nothing), label,
## length, share of the work done, for, owner, short (the good it waits for), days left, queue, stock (timber, 0..1)}.
func yard(_yard_name: String, island: int) -> Dictionary:
	var out := {"ship": "", "label": "", "length": 0.0, "share": 0.0, "for": "", "owner": "", "short": "", "days": 0.0, "queue": 0, "stock": 0.0, "island": island}
	var h: Dictionary = order.Haven(island) if order and island >= 0 else {}
	if h.is_empty():
		return out
	var region: Dictionary = ledger.get(world.islands[island].get("id", "gen_%d" % island), {})
	var normal := maxf(float(region.get("population", 0)) * 0.15 * 15.0, 1.0)  # (data/goods.json: what an island keeps in store)
	out.stock = clampf(float(region.get("market", {}).get("timber", normal)) / normal, 0.0, 1.0)
	if h.stocks.is_empty():
		return out
	var b: Dictionary = h.stocks[0]
	var ship := Order.ship(b.ship)
	out.merge({"ship": b.ship, "label": ship.label, "length": float(ship.length), "share": float(b.share), "for": b["for"], "owner": b.owner, "short": b.short, "days": float(b.days), "queue": h.stocks.size() - 1}, true)
	return out


## Order news (battles, deaths, promotions, new crews) goes up as island news where it happened: a few a day each.
func _order_news(news: Array) -> void:
	var by_index := {}
	for i in world.islands.size():
		by_index[i] = world.islands[i].get("id", "gen_%d" % i)
	news.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ["war", "battle", "order"].find(a.kind) < ["war", "battle", "order"].find(b.kind))
	for n: Dictionary in news:
		var i := int(n.island)
		var day := int(float(n.minutes) / 1440.0)
		var seen: Array = _order_news_day.get(i, [-1, 0])
		if seen[0] != day:
			seen = [day, 0]
		if seen[1] >= 3 and n.kind != "war":
			continue
		seen[1] += 1
		_order_news_day[i] = seen
		var r: Dictionary = ledger.get(by_index.get(i, ""), {})
		if not r.is_empty():
			r.news.append({"minutes": n.minutes, "kind": n.kind, "text": n.text})
		if n.kind == "war" and i >= 0 and i < world.islands.size():  # big news sails to every other island
			var from := Vector2(world.islands[i].pos[0], world.islands[i].pos[1])
			for j in world.islands.size():
				if j != i:
					var km := from.distance_to(Vector2(world.islands[j].pos[0], world.islands[j].pos[1])) / 1000.0
					mail.append({"arrive": float(n.minutes) + km / float(World.config.word_km_per_day) * 1440.0, "island": j, "text": n.text})


## Mail that has reached its island by now goes into that island's news.
func deliver_mail(now: float) -> void:
	var at_sea: Array = []
	for m: Dictionary in mail:
		if float(m.arrive) > now:
			at_sea.append(m)
			continue
		var r: Dictionary = ledger.get(world.islands[int(m.island)].get("id", "gen_%d" % int(m.island)), {})
		if not r.is_empty():
			r.news.append({"minutes": m.arrive, "kind": "war", "text": m.text})
	mail = at_sea


## The wanted posters on an island's board. They are redrawn only after news reached the island since the last time.
# shortcut: redrawn when next read, so it shows the bounties of that day; redraw on arrival if that ever matters.
func board_posters(island_name: String) -> Array:
	var i := island_index(island_name)
	if i < 0 or order == null:
		return []
	var newest := 0.0
	for n: Dictionary in ledger.get(world.islands[i].get("id", "gen_%d" % i), {}).get("news", []):
		newest = maxf(newest, float(n.minutes))
	if not boards.has(island_name) or newest > float(boards[island_name].stamp):
		var posters: Array = []
		for c: Dictionary in order.KnownAt(i, World.clock.minutes, 12):
			if not c.corsair:
				posters.append({"title": c.captain.title, "name": c.name, "tier": c.tier_label, "bounty": c.bounty, "id": int(c.id)})
		boards[island_name] = {"stamp": newest, "posters": posters}
	return boards[island_name].posters


## The island's index in world.islands (-1 = none), by name.
func island_index(island_name: String) -> int:
	for i in world.islands.size():
		if world.islands[i].name == island_name:
			return i
	return -1


## Save: the whole order (a zipped string from C#) and the shipyards' work.
func order_state(later := false) -> Dictionary:
	if later and order:
		order.SaveSoon()
	return {"text": order.Save() if order and not later else "", "ruins": ruins.duplicate(true), "broken": broken.duplicate(true), "wrongs": wrongs.duplicate(true), "boards": boards.duplicate(true), "mail": mail.duplicate(true), "happened": get_node("Land").save_state() if has_node("Land") else {}}


func load_order(data: Variant) -> void:
	if not data is Dictionary or order == null:
		return
	if data.get("text") is String and data.text != "" and not order.Load(data.text):
		push_warning("save: the world order didn't load (kept the world's own)")
	mail = []
	for m: Variant in (data.mail if data.get("mail") is Array else []):
		if m is Dictionary and m.get("text") is String and (m.get("arrive") is float or m.get("arrive") is int) \
				and (m.get("island") is float or m.get("island") is int) and int(m.island) >= 0 and int(m.island) < world.islands.size():
			mail.append(m.duplicate())
	boards = {}
	if data.get("boards") is Dictionary:
		for k: Variant in data.boards:
			var b: Variant = data.boards[k]
			if k is String and b is Dictionary and b.get("posters") is Array and (b.get("stamp") is float or b.get("stamp") is int):
				boards[k] = {"stamp": float(b.stamp), "posters": b.posters.filter(func(c: Variant) -> bool: return c is Dictionary and c.has_all(["title", "name", "tier", "bounty"]))}
	wrongs = Wrongs.clean(data.get("wrongs"))
	if has_node("Land"):
		get_node("Land").load_state(data.get("happened"))
	var was := ruins
	ruins = {}
	for k: Variant in (data.ruins if data.get("ruins") is Dictionary else {}):
		if k is String and (data.ruins[k] is float or data.ruins[k] is int) and int(data.ruins[k]) < world.islands.size():
			ruins[k] = int(data.ruins[k])
	for k: String in was.merged(ruins):
		if was.has(k) != ruins.has(k):
			_rebuild(k)
	var before := broken
	broken = Breakage.clean(data.get("broken"), world.islands.size())
	if breakage:
		breakage.changed(before)
	for n: Node in get_tree().get_nodes_in_group("order_ship"):
		n.queue_free()


## Waits for the crowd to be made, moving the bar by the people counted so far.
func _await_people(from: float, to: float) -> void:
	while population != null and population.Making:
		_loading("Naming everyone in the world", lerpf(from, to, population.Progress))
		OS.delay_msec(60)


## Loading screen step (autoload Loading; absent in --script tests that run without it).
func _loading(text: String, share: float) -> void:
	var loading := get_node_or_null("/root/Loading")
	if loading:
		loading.step(text, share)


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
	terrain.fill_around(Vector2.ZERO, func(f: float) -> void: _loading("Going ashore", 0.7 + 0.16 * f))
	var town: Dictionary = world.islands[0].towns[0]
	var player := get_parent().get_node_or_null("Player")
	if player:
		player.respawn_point = Vector3(town.pos[0] + 2.0, float(town.height) + 0.5, town.pos[1] + 2.0)
		player.global_position = player.respawn_point
	var boat := get_parent().get_node_or_null("Boat")
	var dock := find_child("StartDock", false, false)
	if player and boat and dock:
		boat.global_position = (dock.get_meta("from") as Vector3).lerp(dock.get_meta("to"), 0.85)  # the dock's outer end: halfway out the sea floor still shelves up to the beach (the hull sat in the sand)
		player.moor_at_dock(boat, dock)


var people_builds := 0  ## times the people were made (tests: Continue makes them once)
var _fresh_people := false  ## just made and nothing has lived with them yet: a load can use them as they are


## Everyone on every island, as data: the Ledger's head counts (scaled to POPULATION_MAX) living in each island's
## settlements, with the island's mix of jobs. Same seed = the same people.
func _build_population(seed: int) -> void:
	people_builds += 1
	_fresh_people = true
	if population:
		population.Finish()
	population = load("res://src/bridge/PopulationBridge.cs").new()
	if _born.seed != seed:  # build_seed calls this first, with a fresh Ledger
		_born = {"seed": seed, "counts": {}}
		for id: String in ledger:
			_born.counts[id] = int(ledger[id].population)
	var total := 0
	for id: String in _born.counts:
		total += int(_born.counts[id])
	var scale := minf(1.0, float(population_max) / maxf(float(total), 1.0))
	_born.scale = scale  # (live(): the Ledger's head counts x this = the rows each island should have)
	var islands: Array = []
	for i in world.islands.size():
		var isl: Dictionary = world.islands[i]
		var roles: Array = _config.start.roles if isl.get("template") == "start" else _config.templates.get(isl.template, _config.templates.village).town.roles
		var settlements: Array = []
		for t: Dictionary in isl.towns:
			settlements.append({"x": t.pos[0], "z": t.pos[1], "r": float(t.radius), "h": float(t.height) + float(t.get("crown", [0, 0, 0.0])[2]) + 1.6, "spots": t.get("spots", [])})
		islands.append({"name": isl.name, "count": int(float(_born.counts.get(isl.get("id", "gen_%d" % i), 0)) * scale), "roles": roles, "settlements": settlements})
	var roles := {}
	for role: String in _config.roles:
		var c: Dictionary = _config.roles[role]
		roles[role] = {"traits": c.traits, "coins": c.coins, "wage": float(c.wage), "produces": c.get("produces", "")}
	population.Build(seed, {"islands": islands, "roles": roles, "first_names": _config.first_names, "female_first_names": _config.get("female_first_names", []), "last_names": _config.last_names,
		"models": _config.models, "colors": _config.colors, "trait_names": Traits.ALL, "family_chance": float(_config.family_chance)})


## Bodies for the many near you, and back into the population when you've gone (never while their tick runs).
## Nobody appears or vanishes while you could see it (2026-12-25): they step in out of your sight or far down the street,
## and once every place is taken, strangers behind your back make room for those ahead. Only when you have just arrived
## may anyone appear anywhere: they were there all along.
func _stream_people(p: Vector3) -> void:
	if population == null or population.Busy:
		return
	var player := get_tree().get_first_node_in_group("player")
	var cam := get_viewport().get_camera_3d()
	if p.distance_to(_crowd_at) > 40.0 or not ground_ready(p.x, p.z):
		_crowd_open = 8
	_crowd_open -= 1
	_crowd_at = p
	var most: int = Settings.CROWDS.get(Settings.values.get("crowds", "normal"), 16)
	var here := PackedVector2Array()  # where they stand: a newcomer keeps some distance
	var ahead := 0
	var gone := 0
	var left: Array = []  # [metres, row] of strangers who have been out of your sight for a while and won't be missed
	for row: int in _bg.keys():
		var n: Variant = _bg[row]  # (untyped: it may be freed)
		if not is_instance_valid(n):
			_bg.erase(row)
			continue
		if n.has_meta("on_ship"):
			continue  # at sea: src/view/ship_life.gd looks after them (they don't count)
		var with_you: bool = n.following or n.aboard or n.knocked_out or pins.has(n.id) or (player and (n.id in player.crew or (not player.job.is_empty() and player.job.boss == n)))
		var far: float = n.global_position.distance_to(p)
		if not with_you and far > BG_GONE:
			if gone < 2 or _crowd_open > 5:  # (two a round: ten at once were 15 ms)
				var t := Spans.start()
				_despawn(row)
				Spans.add("despawn", t)
				gone += 1
			continue
		here.append(Vector2(n.global_position.x, n.global_position.z))
		var unseen: int = 0 if cam == null or cam.is_position_in_frustum(n.global_position + Vector3.UP) else int(n.get_meta("unseen", 0)) + 1
		n.set_meta("unseen", unseen)
		if unseen == 0:
			ahead += 1
		elif unseen > 6 and not with_you and not n.met() and n.action == "idle" and is_zero_approx(n.memory.opinion_of("player")):
			left.append([far, row])
	left.sort()  # (nearest first: the furthest go from the end)
	while here.size() > most and not left.is_empty():  # turned down in the settings
		_despawn(left.pop_back()[1])
		here.remove_at(here.size() - 1)
	var room := mini(CROWD_PER_CHECK, most - here.size())
	var enough := CROWD_LEFT if ahead >= most * 0.6 else CROWD_LEFT * 0.4  # how far behind you somebody must be to go
	if room <= 0 and (left.is_empty() or left[-1][0] < enough):
		return
	var way := Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized() * CROWD_AHEAD if cam else Vector3.ZERO
	var t1 := Spans.start()
	var them: Array = population.Nearby(p.x + way.x, p.z + way.z, BG_NEAR, 40, CROWD_APART, here)  # [row, where they are now]
	Spans.add("nearby", t1)
	for one: Array in them:
		if one[2]:  # somebody you met (law 4): a stranger behind you makes room for them, and if there is none, one more it is
			if _crowd_open <= 0 and population.Whereabouts(one[0], World.clock.minutes).doing != "sleep" and not _out_of_sight(one[1], cam):
				continue
			if room <= 0 and not left.is_empty():
				_despawn(left.pop_back()[1])
			_waking.push_front(one)
			room -= 1
			continue
		if _crowd_open <= 0 and not _out_of_sight(one[1], cam):
			continue
		if room <= 0:  # every place is taken: the stranger furthest behind you gives theirs up
			if left.is_empty() or left[-1][0] < enough:
				break
			_despawn(left.pop_back()[1])
		_waking.append(one)
		room -= 1
		if room <= -CROWD_PER_CHECK:
			break


## Would you notice somebody appearing there? Not beside or behind you, not behind a wall, not far down the street.
func _out_of_sight(at: Vector2, cam: Camera3D) -> bool:
	if cam == null:
		return true
	var head := Vector3(at.x, terrain.terrain.height_fast(at.x, at.y) + 1.4, at.y)
	if not cam.is_position_in_frustum(head) or cam.global_position.distance_to(head) > CROWD_FAR:
		return true
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, head, 1 | 128)).is_empty()


## How people live on `island_name` (src/sim/customs.gd), {} = nobody's island.
func ways_of(island_name: String) -> Dictionary:
	var i := island_index(island_name)
	return Customs.of(int(world.seed), world.islands[i]) if i >= 0 else {}


## The culture of `island_name` ("" = none): how its people look and dress (src/view/people/looks.gd).
func culture_of(island_name: String) -> String:
	for isl: Dictionary in world.islands:
		if isl.name == island_name:
			return String(isl.get("culture", ""))
	return ""


## How people dress on `island_name` (its culture's "cloth" tint, "" = untinted).
func cloth_of(island_name: String) -> String:
	for isl: Dictionary in world.islands:
		if isl.name == island_name:
			return String(_config.get("cultures", {}).get(isl.get("culture", ""), {}).get("cloth", ""))
	return ""


## Business in town (2026-12-25): two hours here and there round the square, its stalls, benches and fountain, or, from far
## off it, a few streets on. So people walk through the streets and the middle of a town is alive. `who` decides (a
## stranger's row and the day: come back within the hour and the same person is at the same thing). [routine slots]
func _errands(who: Variant, role: String, work: Vector2, share: int) -> Array:
	var town := town_at(Vector3(work.x, 0.0, work.y))
	if town.is_empty() or town.get("kind", "") != "town" or role in KEEP_THEIR_POST:
		return []
	var middle := Vector2(town.pos[0], town.pos[1])
	var streets: Array = town.get("spots", [])
	var out: Array = []
	for from: int in [8, 10, 13, 15, 17, 19]:
		var h := absi(hash([who, from]))
		if h % 100 >= share:
			continue
		h /= 100
		var to := Vector2.INF
		if middle.distance_to(work) < ERRAND_WALK:
			var side := Vector2.from_angle(h % 628 / 100.0) * (2.0 + h % 7)
			to = middle + (side if side.distance_to(Vector2(4.2, 4.2)) > 3.6 else -side)  # (the fountain stands there: worldgen.gd _square)
		elif not streets.is_empty():
			for k in 24:
				var s: Array = streets[(h + k * 7919) % streets.size()]
				var walk := work.distance_to(Vector2(s[0], s[1]))
				if walk > 20.0 and walk < ERRAND_WALK * 0.75:
					to = Vector2(s[0], s[1])
					break
		if to.is_finite():
			out.append({"from": from, "to": from + 2, "place": [to.x, to.y]})
	return out


var _feasts := {}  ## island name -> its town, on its feast day (worked out once a day)
var _feast_day := -1


## Their place on the square while the feast lasts (src/sim/customs.gd), {} = no feast, or not for them. Three in four go.
func feast_place(npc: Node3D) -> Dictionary:
	var now: float = World.clock.minutes
	var day := int(now / 1440.0)
	if day != _feast_day:
		_feast_day = day
		_feasts = {}
		for isl: Dictionary in world.get("islands", []):
			if not isl.get("towns", []).is_empty() and Customs.days_to(ways_of(str(isl.name)), day) == 0:
				_feasts[str(isl.name)] = isl.towns[0]
	if not _feasts.has(npc.island) or npc.role in KEEP_THEIR_POST or npc.role == "soldier" or fmod(now, 1440.0) < 16.0 * 60.0:
		return {}
	var h := absi(hash([npc.id, day, "feast"]))
	var town: Dictionary = _feasts[npc.island]
	var middle := Vector2(town.pos[0], town.pos[1])
	if h % 100 >= 75 or middle.distance_to(Vector2(npc.global_position.x, npc.global_position.z)) > ERRAND_WALK * 1.5:
		return {}
	h /= 100
	var side := Vector2.from_angle(h % 628 / 100.0) * (2.5 + h % 60 / 10.0)
	var at := middle + (side if side.distance_to(Vector2(4.2, 4.2)) > 3.6 else -side)
	return {"place": [at.x, at.y]}


## A body for one of the many. Without `at`: where they are now, if there's open ground and you wouldn't see them appear.
func _spawn(row: int, at: Vector3 = Vector3.INF) -> Node3D:
	var info: Dictionary = population.Person(row)
	var errands := _errands([row, World.clock.day()], info.role, Vector2(info.work[0], info.work[1]), ERRANDS)
	var abed: bool = info.doing == "sleep" and at == Vector3.INF
	if at == Vector3.INF:
		var now := Routine.slot(errands, World.clock.hour()) if _crowd_open > 0 else {}  # (just arrived: they're at it already)
		at = _free_spot(Vector2(now.place[0], now.place[1]) if now else Vector2(info.at[0], info.at[1]))
		if at == Vector3.INF or (_crowd_open <= 0 and not abed and not _out_of_sight(Vector2(at.x, at.z), get_viewport().get_camera_3d())):
			return null  # try again later
	var npc := CHARACTER.instantiate()
	npc.name = "Bg_%d" % row
	npc.stats = WorldGen.background_stats(_config, info)
	npc.errands = errands
	for slot: Dictionary in npc.stats.routine:  # (some work in one village and live in the next: too far to walk, so they stay about here)
		if Vector2(slot.place[0], slot.place[1]).distance_to(Vector2(at.x, at.z)) > 250.0:
			slot.place = [at.x, at.z]
	npc.stats.cloth = cloth_of(info.island)
	npc.position = at
	npc.set_meta("row", row)
	add_child(npc)
	for g: GeometryInstance3D in npc.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = PEOPLE_RANGE
	var state: Dictionary = info.state.duplicate(true)
	state.position = Save.vec_to(at)
	npc.load_state(state)
	population.Bind(row, npc)
	World.met_people.erase(info.id)  # here in person again
	if abed:
		npc.doing = "sleep"
		npc.put_to_bed()
	_notable_arrives(row, npc, String(state.get("notable_goal", "")) if state.get("notable", false) else "")
	_bg[row] = npc
	_people.append(npc)
	return npc


## A notable you meet again acts on their goal (ADR-003): repay = a gift; revenge / collect = they come for you.
func _notable_arrives(row: int, npc: Node, goal: String) -> void:
	npc.set_meta("goal", goal)
	var saves := get_node("/root/SaveGame")
	match goal:
		"repay":
			var player := get_tree().get_first_node_in_group("player")
			var gift := int(clampf(npc.coins * 0.25, 300.0, 20000.0))
			if player and npc.coins >= gift:
				npc.coins -= gift
				player.coins += gift
				npc.say_line(tr("I never forgot what you did for me. Take this."), 6.0)
				saves.say(tr("%s found you to repay you: +%d coins.") % [npc.real_name, gift])
				population.SetGoal(row, "")
				npc.set_meta("goal", "")
		"revenge", "collect":
			npc.memory.remember("came_for_revenge" if goal == "revenge" else "came_to_collect", "player", -40.0)
			npc.say_line(tr("There you are. I've been looking for you.") if goal == "revenge" else tr("You owe me, and I've come to collect."), 6.0)
			saves.say(tr("%s tracked you down. They haven't forgotten.") % npc.real_name)


## Somebody a quest, a story or an errand of yours is about: their body stays in the world, they move to no other island and are not forgotten
## (src/view/quest_log.gd keeps this up to date).
var pins := {}


func pin(npc_id: String, on: bool) -> void:
	if on:
		pins[npc_id] = true
	else:
		pins.erase(npc_id)


func pinned(npc_id: String) -> bool:
	return pins.has(npc_id)


## People of an island by a name you were told, without a body too: [{id, name, role, home, home_y, work, row}].
func people_named(island: String, called: String, most := 6) -> Array:
	if population == null:
		return []
	return Array(population.Named(island, called, most)).map(func(row: int) -> Dictionary: return population.Person(row))


func _despawn(row: int) -> void:
	var n: Node = _bg[row]
	load("res://src/view/deeds.gd")._give_back(n)
	if not n.dead:
		Arms.back(self, n)  # (what the ship gave them stays with the ship)
	if n.dead:  # (off a ship, out of the sea: whatever way a dead one leaves the world, once: law 1)
		count_dead(n)
	if n.get_meta("goal", "") in ["revenge", "collect"] and n.has_meta("beaten"):  # beaten again: they give it up
		n.memory.remember("lost_to_newcomer_again", "player", -5.0)
		population.SetGoal(row, "")
	if not n.met():  # (a stranger keeps nothing: what was on them goes back to the stores it came out of)
		n.Bag.close(n)
	Errands.known.parted(n)  # (you've met them: the map keeps where you last saw them)
	population.Unbind(row, n.save_state())
	if n.dead:
		population.Die(row)  # (any way a dead one's body leaves the world: they never come back)
	_bg.erase(row)
	_people.erase(n)
	remove_child(n)
	n.queue_free()


## A death the town now knows of: it's news there, one head fewer; a face from the crowd leaves for good.
func buried(npc: Node) -> void:
	var r := region_of(npc)
	if not r.is_empty():
		r.news.append({"minutes": World.clock.minutes, "kind": "death", "text": ("%s was lost to the sea." if npc.has_meta("sea") else "%s was found dead.") % npc.real_name})
	count_dead(npc)
	Heirs.vacant(self, npc)
	var row: int = npc.get_meta("row", -1)
	if _bg.get(row) == npc:
		_despawn(row)
	elif stands_in(npc):
		npc.queue_free()  # (People with a name of their own keep their node, unseen)


var lost_hands: Dictionary = {}  ## which of a crew's or unit's own people are dead or taken: "p<id>" / "m<id>" -> [no] (naval.gd crewman), saved


func hand_lost(npc: Node) -> void:
	if npc.has_meta("hand_of"):
		var of: Array = npc.get_meta("hand_of")
		(lost_hands.get_or_add(of[0], []) as Array).append(int(of[1]))


## A body that stands for a crew or a unit: a landing party, a squad, a hired hand. Nobody's neighbour, and never saved as a person.
func stands_in(npc: Node) -> bool:
	return not npc in _people and (npc.has_meta("purse_of") or npc.has_meta("deckhand") or npc.has_meta("crew_counted") or str(npc.name).begins_with("Marine_") or str(npc.name).begins_with("Shore_") or str(npc.name).begins_with("Deckhand"))


const Heirs := preload("res://src/view/heirs.gd")


## One dead, once: out of the island's head count (a crew's or a unit's man is out of the order's books already), and what they had on
## them stays where they are buried, or lies on the sea floor. (Before their row is closed: else the crowd got the coins as well.)
func count_dead(npc: Node) -> void:
	if npc.has_meta("counted"):
		return
	npc.set_meta("counted", true)
	var home := _regions_by_name().get(npc.island if npc.island != "" else npc.home_island, {}) as Dictionary
	var here := _regions_by_name().get(island_near(npc.global_position), {}) as Dictionary
	npc.remove_meta("purse_of")
	Arms.with_the_dead(self, npc, here)
	npc.Bag.close(npc)
	if npc.coins > 0.0:
		if npc.has_meta("sea") or here.is_empty():
			if order:
				order.Sink(npc.coins)
		else:
			Books.give(here, npc.coins)
	npc.coins = 0.0
	var on: String = str(npc.get_meta("settled_on", crew_home_now.get(int(npc.get_meta("crew_was", -1)), "")))  # (off a crew's book, and among this island's heads since)
	if on != "":
		var r: Dictionary = _regions_by_name().get(on, {})
		if not r.is_empty():
			Books.people(r, int(r.population) - 1)
	elif npc.has_meta("head_off"):
		pass  # (HouseRuined took them off already)
	elif not npc.has_meta("crew_counted") and not home.is_empty() and (npc in _people or int(npc.get_meta("row", -1)) >= 0):
		Books.people(home, int(home.population) - 1)
		if int(npc.get_meta("row", -1)) < 0:
			_off[home.name] = int(_off.get(home.name, 0)) - 1  # (no row of the crowd dies for them)


var crew_home_now := {}  ## crew id -> the island whose people its living are now (crew_beaten)


## You beat a pirate crew: it is broken. Its dead fell one by one; whoever lives is put ashore, on the island they were off.
## unit: the Marines who did it, not you (-1 = you).
func crew_beaten(id: int, where: String, captured := false, unit := -1) -> void:
	var left: Dictionary = order.CrewBeaten(id, World.clock.minutes, where, captured) if unit < 0 else order.CrewTaken(id, unit, World.clock.minutes)
	var i := int(left.island)
	if i < 0 or i >= world.islands.size():
		return
	var r: Dictionary = ledger.get(world.islands[i].get("id", "gen_%d" % i), {})
	Arms.ended(self, id, {} if where.contains("sunk") else r)
	if int(left.people) <= 0:
		return
	if not r.is_empty():
		Books.people(r, int(r.population) + int(left.people))
		crew_home_now[id] = str(world.islands[i].name)


## Their family hears that they are in the ground (who did it, only those know who saw it).
func kin_mourn(npc: Node) -> void:
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if n.id in npc.family and not n.dead and not n.memory.has_about("lost_my_family", npc.id):
			n.memory.remember("lost_my_family", npc.id, 12.0)
			Living.write(n, World.clock.minutes, "buried %s" % npc.real_name)


## Open ground near `xz` for a body: not on a roof or in a wall, not on top of someone. INF if none (or no ground yet).
func _free_spot(xz: Vector2) -> Vector3:
	if not ground_ready(xz.x, xz.y):
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	var walker: Node = get_tree().get_first_node_in_group("npc")  # (the map of walkable ground is the walkers' own)
	for k in 9:
		var at: Vector2 = xz + (Vector2.ZERO if k == 0 else Vector2.from_angle(k * 0.785) * 2.5)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 400.0, at.y), Vector3(at.x, -50.0, at.y), 1))
		if hit.is_empty() or hit.position.y < 0.2:
			continue  # no ground, or the sea
		if hit.position.y > maxf(terrain.terrain.height(at.x, at.y), 0.0) + 2.5:
			continue  # a roof, a tower, a mast: solid for climbers since 2026-12-10, no place to be set down on
		var c: Node = hit.collider
		if c.is_in_group("building") or (c.get_parent() and c.get_parent().is_in_group("building")):
			continue
		if walker and (walker._is_blocked_shared(at) or range(8).filter(func(d: int) -> bool: return not walker._is_blocked_shared(at + Vector2.from_angle(d * PI / 4.0) * 1.3)).size() < 3):
			continue  # on top of a basket, or in a corner between things that they could not walk out of
		var spot: Vector3 = hit.position + Vector3.UP * 0.3
		if get_tree().get_nodes_in_group("npc").all(func(n: Node3D) -> bool: return n.global_position.distance_to(spot) > 1.2):
			return spot
	return Vector3.INF


## The merchant ships you can see: one node per shipment at sea within sight (robbed ones are gone).
## The merchant ships you can see: one node per shipment at sea within sight (robbed ones are gone). A ship that has arrived ties up in the
## harbour and lies there for some hours; the island's next cargo goes aboard whoever lies there, and she sails out with it. None appears or
## vanishes where you could see it (ADR-023).
func _sync_ships(p: Vector3) -> void:
	var drawn := {}
	var lying: Array = []
	for n: Node in get_tree().get_nodes_in_group("merchant_ship"):
		if n.is_queued_for_deletion():
			continue
		drawn[n.ship.id] = n
		if not n.port.is_empty():
			lying.append(n)
	var wanted := {}
	for ship: Dictionary in shipments:
		if ship.robbed:
			continue
		var at := Market.where(ship, World.clock.minutes)
		if at.distance_to(Vector2(p.x, p.z)) < SHIP_SIGHT:
			wanted[ship.id] = ship
	var open := Sight.just_arrived(p)
	for id: Variant in drawn:
		var n: Node3D = drawn[id]
		if wanted.has(id) or Naval.boarding(n):  # (she arrives when you are off her deck)
			continue
		if n.port.is_empty() and not n.ship.robbed and not shipments.any(func(s: Dictionary) -> bool: return s.id == id) and float(n.ship.arrive) <= World.clock.minutes:
			var i := _island_of(str(n.ship.to))
			if i >= 0 and world.islands[i].has("dock"):
				n.tie_up(order_view.anchor(i, "dock", hash(id)), order_view._out(i), str(n.ship.to))
				continue
		if not n.port.is_empty() and World.clock.minutes - float(n.port.since) < IN_PORT and n.global_position.distance_to(p) < SHIP_SIGHT * 1.3:
			continue
		if not Sight.watched(n, n.global_position):
			n.queue_free()
	for id: String in wanted:
		if drawn.has(id):
			continue
		var ready: Array = lying.filter(func(n: Node3D) -> bool: return n.port.island == wanted[id].from and not n.is_queued_for_deletion() and not Naval.boarding(n) and World.clock.minutes - float(n.port.since) > 60.0)
		if not ready.is_empty():
			ready[0].cast_off(wanted[id])
			lying.erase(ready[0])
			continue
		var at := Market.where(wanted[id], World.clock.minutes)
		if not open and Sight.watched(self, Vector3(at.x, 0.0, at.y)):
			continue
		var s := MerchantShip.new()
		s.name = "MerchantShip"
		s.ship = wanted[id]
		s.add_to_group("merchant_ship")
		add_child(s)


const Sight := preload("res://src/view/sight.gd")
const IN_PORT := 300.0  ## game minutes a trader lies in the harbour before she has to go (or is gone once you look away)


func _island_of(id: String) -> int:
	for i in world.islands.size():
		if world.islands[i].get("id", "gen_%d" % i) == id:
			return i
	return -1


## What the weather of each kind of land does to houses and stones (climate.gdshaderinc): [snow, moss, dust].
const CLIMATES := {"tropical": [0.0, 0.45, 0.15], "temperate": [0.0, 0.45, 0.1], "autumn": [0.0, 0.5, 0.1], "snowy": [1.0, 0.2, 0.0], "desert": [0.0, 0.0, 0.9], "volcanic": [0.0, 0.15, 0.8],
	"swamp": [0.0, 1.0, 0.2], "savanna": [0.0, 0.0, 0.7], "highland": [0.0, 0.65, 0.05], "blossom": [0.0, 0.4, 0.1], "badlands": [0.0, 0.0, 1.0], "jungle": [0.0, 1.0, 0.0]}
var _climate_wait := 0.0


func _tell_climate(at: Vector2, delta: float) -> void:
	_climate_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _climate_wait > 0.0:
		return
	_climate_wait = 0.4
	var best := INF
	var isl := {}
	for i: Dictionary in world.get("islands", []):
		var d := at.distance_to(Vector2(i.pos[0], i.pos[1])) - float(i.radius)
		if d < best:
			best = d
			isl = i
	if isl.is_empty():
		return
	var w: Array = CLIMATES.get(TerrainView.kind_of(isl), [0.0, 0.3, 0.1])
	var me := get_tree().get_first_node_in_group("player")
	RenderingServer.global_shader_parameter_set("climate", Vector4(w[0], w[1], w[2], 0.0 if me and me.indoors else 1.0))
	var c: Dictionary = _config.biomes.get(isl.get("biome", ""), {}).get("colors", {})
	var soil := Color(str(c.get("wet", "#8a7658"))).lerp(Color(str(c.get("sand", "#a08a66"))), 0.35).srgb_to_linear() if isl.get("biome", "") != "badlands" else Color("#96604a").srgb_to_linear()
	RenderingServer.global_shader_parameter_set("climate_soil", Vector4(soil.r, soil.g, soil.b, 1.0))


## The ships at sea from a save (checked: a file players can edit).
func load_shipments(data: Variant) -> void:
	shipments = []
	for v: Variant in data if data is Array else []:
		if v is Dictionary and v.get("id") is String and v.get("good") is String and v.get("from") is String and v.get("to") is String \
				and ["amount", "depart", "arrive", "fx", "fz", "tx", "tz"].all(func(k: String) -> bool: return v.get(k) is float or v.get(k) is int):
			var ship: Dictionary = v.duplicate()
			ship.robbed = v.get("robbed") == true
			shipments.append(ship)
	for n: Node in get_tree().get_nodes_in_group("merchant_ship"):
		n.queue_free()


## Save: the people who remember you (and anyone with a body that must stay: your crew, whoever follows you).
## Autosave: is nothing of the world being worked out right now / are its two big parts read / here they are.
func save_ready() -> bool:
	return (population == null or not population.Busy) and (order == null or order.DayDone)


func save_done() -> bool:
	return (population == null or population.BlobDone) and (order == null or order.SaveDone)


func save_take(data: Dictionary) -> void:
	if order:
		data.order.text = order.SaveTake()
	if population:
		data.population.blob = population.BlobTake()
		data.population.crowd = population.CrowdTake()


func population_state(later := false) -> Dictionary:
	if population == null:
		return {}
	var bodies := {}
	var keep: Array = []
	for row: int in _bg:
		var n: Variant = _bg[row]
		if is_instance_valid(n):
			bodies[row] = n.save_state()
			if n.following or n.aboard or n.knocked_out or pins.has(n.id) or n.id in get_tree().get_first_node_in_group("player").crew:  # (one told to wait somewhere is still of your crew)
				keep.append(row)
	var must := keep.duplicate()
	for b: Node in get_tree().get_nodes_in_group("boat"):  # (still aboard a ship: boat.gd makes them again)
		for r: Array in b.souls:
			if is_instance_valid(r[0]) and bodies.has(int(r[0].get_meta("row", -1))):
				must.append(int(r[0].get_meta("row")))
	if later:
		var out := {"off": _off.duplicate(), "rows": population.SaveState(bodies, must), "keep": keep}
		population.BlobSoon(bodies)
		return out
	return {"off": _off.duplicate(), "rows": population.SaveState(bodies, must), "keep": keep, "crowd": population.CrowdState(), "blob": population.SaveBlob(bodies)}  # ("blob" = the known people, binary: SaveGame writes it beside the save)


func load_population(data: Variant, blob: PackedByteArray = PackedByteArray()) -> void:
	for row: int in _bg.keys():
		var n: Variant = _bg[row]
		_people.erase(n)
		if is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	_bg = {}
	if not _fresh_people:  # (Continue built this world a moment ago: making a million people again took 17 s)
		_build_population(World.world_seed)  # everyone as the seed made them...
		_await_people(0.3, 0.8)
	_fresh_people = false
	if not data is Dictionary:
		return
	_off = {}
	for nm: Variant in data.off if data.get("off") is Dictionary else {}:
		if nm is String and (data.off[nm] is int or data.off[nm] is float):
			_off[nm] = int(data.off[nm])
	if data.get("crowd") is Dictionary:
		population.LoadCrowd(data.crowd)  # ...each island's crowd and the strangers' job changes (ADR-003)...
	if blob.size() > 0 and not population.LoadBlob(blob):
		push_warning("save: the people file is damaged (the crowd was kept as the seed made it)")
	if data.get("rows") is Array:
		population.LoadState(data.rows)  # ...then the ones who matter as they were
	for row: Variant in data.get("keep", []) if data.get("keep") is Array else []:
		if (row is int or row is float) and int(row) >= 0 and int(row) < population.Count:
			var saved: Dictionary = population.Person(int(row)).state
			_spawn(int(row), Save.vec_from(saved.get("position"), Vector3.INF))  # their body loads its own state next (save_game.gd)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	_fresh_people = false  # (from here on people get bodies, move and earn)
	_follow(player.global_position)
	_sea(player.global_position, delta)
	stream_props(Vector2(player.global_position.x, player.global_position.z), 0)
	if not _busy:
		var t0 := Spans.start()
		FarHouse.tick()
		Spans.add("far house", t0)
	if _sea_mat == null and get_parent().has_node("Water"):
		var sea := get_parent().get_node("Water") as MeshInstance3D
		_sea_mat = (sea.material_override if sea.material_override else sea.get_active_material(0)) as ShaderMaterial
		sea.layers = 1 | Mirrors.IN
	var eye := get_viewport().get_camera_3d()
	if eye:
		preload("res://src/view/hull_water.gd").tick(get_tree(), _sea_mat, eye.global_position)
	_word_left -= delta / maxf(Engine.time_scale, 1.0)
	if _word_left <= 0.0:
		refresh_known()
	if not _resting.is_empty():
		var tired: Variant = _resting.pop_back()
		if is_instance_valid(tired) and tired.is_inside_tree() and not tired.knocked_out and not tired.aboard and not tired.has_meta("on_ship"):
			var t1 := Spans.start()
			_set_active(tired, false)
			Spans.add("asleep", t1)
	else:
		var t2 := Spans.start()
		_wake_next()
		Spans.add("wake", t2)
	_living_left -= delta
	if _living_left <= 0.0 and (_living_steps.is_empty() or Engine.time_scale <= 1.0):  # (fast: the last one first, forcing it through is a hitch)
		_living_left = LIVING_EVERY
		live(true)
	var until := Time.get_ticks_usec() + (FAST_STEPS_USEC if Engine.time_scale > 1.0 else 0)
	while not _living_steps.is_empty() and (order == null or order.DayDone):  # (the world's day in small steps, one a frame: at once it was a hitch every 10 s)
		var t3 := Spans.start()
		_living_steps.pop_front().call()
		Spans.add("life, %d left" % _living_steps.size() if Spans.on else "", t3)
		if Time.get_ticks_usec() >= until:
			break
	# Twice a second, in four frames one after the other (all in one was a hitch of up to 14 ms in a big town).
	_check_left -= delta / maxf(Engine.time_scale, 1.0)
	if _check_left <= 0.0:
		_check_left = 0.5
		_check_step = 0
		var t4 := Spans.start()
		_sync_ships(player.global_position)
		Spans.add("ships", t4)
		return
	if _check_step > 2:
		return
	_check_step += 1
	if _check_step == 1:
		var t5 := Spans.start()
		_fly_flags(player)
		Spans.add("flags", t5)
		return
	if _check_step == 3:
		var t6 := Spans.start()
		_stream_people(player.global_position)  # (the crowd after the people with names)
		Spans.add("crowd", t6)
		return
	_resting.clear()
	_waking.clear()  # (whoever still should wake is found again below)
	# (ADR-005: the sea rulers' ships are drawn by OrderShips now; Naval.pirates_tick stays for the old tests)
	for npc in _people:  # untyped: a removed person is a freed object
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out and not npc.aboard:
			var errand: bool = npc.following or npc.fetching != null or npc.has_meta("go_find") or npc.has_meta("wanted_by")  # they must keep walking while you move on
			var near: bool = npc.global_position.distance_to(player.global_position) < (ERRAND_RANGE if errand else ACTIVE_RANGE)
			if not near and not npc.is_physics_processing():
				continue  # far off and frozen, as nearly everybody is: nothing to decide
			var ready: bool = ground_ready(npc.global_position.x, npc.global_position.z)
			if npc.get_meta("row", -1) >= 0 and not ready and not npc.following:
				continue  # one of the many: they wait for their ground in _stream_people
			if npc.has_meta("on_ship") or npc.has_meta("voyage"):
				continue  # carried by their ship
			if near and not ready and npc.following:  # crew/friends by you: stay in sight, held still until there's ground to stand on
				npc.set_physics_process(false)
				npc.visible = true
			elif not (near and ready):
				if _crowd_open > 5:
					_set_active(npc, false)
				elif npc.is_physics_processing():
					_resting.append(npc)  # (one a frame: a whole street going to sleep at once was 15 ms)
			elif not npc.is_physics_processing():
				_waking.append(npc)
	var here: Vector3 = player.global_position
	_waking.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))


var _sea_mat: ShaderMaterial = null
var _resting: Array = []  ## people left behind who go to sleep, one a frame
var _check_step := 9  ## how far the half-second round is


## Everyone on every island lives on (src/sim/living.gd), near or far: frozen people catch up on their
## routine first (needs, wages, what they're doing), then meals, debts and meetings are worked out.
var _living_steps: Array[Callable] = []  ## what is left of the last heartbeat (live(true)), in order


## `sliced`: the people's part is spread over the next frames (the game); tests call it plain and get it all at once.
func _on_ground(body: Node3D, local: Vector3) -> Vector3:
	var at := body.transform * local
	return Vector3(local.x, terrain.terrain.height(at.x, at.z) - body.position.y, local.z) if terrain and terrain.terrain.island_at(at.x, at.z) != -1 else local


func live(sliced: bool = false) -> void:
	finish_live()  # (a very slow frame rate)
	_fresh_people = false
	var now: float = World.clock.minutes
	_living_rng.seed = hash([World.world_seed, int(now)])
	if _living_minutes < 0.0:
		_living_minutes = now
	var hours := (now - _living_minutes) / 60.0
	_living_minutes = now
	if hours <= 0.0:
		return
	var moves: Array = []
	_living_steps = [func() -> void: moves.append_array(Ledger.step(ledger, hours / 24.0, now)),
		func() -> void: Factions.step(politics, ledger, hours / 24.0, now, _living_rng, faction_config),
		func() -> void: _live_order(now, sliced),
		func() -> void: _live_moves(moves, now),
		func() -> void: _live_market(now, hours),
		func() -> void: get_node("TradePosts").day(World.clock.day()),
		func() -> void: get_node("NoticeLife").step(now)]
	# Fast-forward (developer, 2026-12-29): only the books and the sea (ledger, markets, ships, crews, captains); the townspeople
	# live the hours they are owed at the first beat at usual speed.
	_folk_owed += hours
	_met_owed += hours
	_living_steps.push_front(func() -> void: Voyages.tick(self, now))
	if Engine.time_scale <= 1.0:
		var folk := _folk_owed
		var met := _met_owed
		_folk_owed = 0.0
		_met_owed = 0.0
		_living_steps.insert(5, func() -> void: _live_people(now, folk, met))
		_living_steps.append(func() -> void: _live_crowd(now, folk))
	elif _met_owed >= 1.0:  # (law 9, 2026-12-31: whoever you have met lives on at any speed, an hour at a time)
		var met := _met_owed
		_met_owed = 0.0
		_living_steps.append(func() -> void: _live_met(now, met))
	_living_steps.append(func() -> void: Errands.known.beat(self))
	if not sliced:
		finish_live()


## One minute of the world's day at once (behind the loading screen, to compile the C# simulation).
func warm_day() -> void:
	_living_minutes = World.clock.minutes - 1.0
	live(false)


## What is left of the last heartbeat, at once (before the next one, before saving).
func finish_live() -> void:
	while not _living_steps.is_empty():
		_living_steps.pop_front().call()


var landed: Array = []  ## cargoes put ashore lately, for the porters (not saved)


func _isle_name(id: String) -> String:
	for i in world.islands.size():
		if world.islands[i].get("id", "gen_%d" % i) == id:
			return str(world.islands[i].name)
	return ""


func _live_market(now: float, hours: float) -> void:
	if population:
		var due: Array = shipments.filter(func(s: Dictionary) -> bool: return float(s.arrive) <= now and not s.robbed)
		for s: Dictionary in due:  # (what is landed gets carried up to the market: shore_life.gd)
			landed.append({"to": s.to, "good": s.good, "amount": s.amount, "minutes": now, "loads": clampi(int(s.amount) / 5, 2, 8), "from_name": _isle_name(s.from)})
		landed = landed.slice(-40)
		Market.step(ledger, bytes_to_var(population.SharesPacked()), hours / 24.0, now, shipments, _ports)  # the markets (C4), ships at sea (ADR-001)
		Naval.rob_passing(self, now, _living_rng)  # pirates take ships passing their hideouts, near you or not, however fast time runs (ADR-002)


## The world order's day, and what of it reaches you.
func _live_order(now: float, sliced := false) -> void:
	if order:  # the world order's day (ADR-005): deaths, recruits, bounties, battles, hunts, promotions
		var me := get_tree().get_first_node_in_group("player")
		var honour: float = me.reputation.get("navy", 0.0) if me else 0.0
		var marine: bool = me != null and "navy" in me.member_of
		if me:
			order.PlayerName = me.player_name
			if order.PlayerPost != me.marine_post:
				order.PlayerPost = me.marine_post  # (takes command of a unit of that post)
		if order.BeginDay(now, _living_rng.state, honour, marine, ledger, shipments, _region_near(me)) and sliced:
			_living_steps.push_front(_live_day.bind(now))  # (the day is worked out on another thread: up to 0.1 s at midnight)
			return
	_live_day(now)


## ...once it is done (_process waits for it, and the rest of the heartbeat with it; finish_live() waits inside EndDay).
func _live_day(now: float) -> void:
	if order:
		var me := get_tree().get_first_node_in_group("player")
		_order_news(order.EndDay(ledger))
		_shelled()
		_mend()
		Arms.tidy(self)
		Hoards.morning(self)
		Chests.morning(self)
		PriceNews.note(asked, World.clock.day(), ledger, Errands.goods.keys())
		for w: Dictionary in order.TakeWrongs():
			Wrongs.note(self, world.islands[int(w.island)].name, w)
		if order.Souls <= 0 and not World.emptied:
			World.emptied = true
			SaveGame.announce(tr("Nobody is left"), tr("There is not a living soul on any island or ship but you. No one will come."))
		deliver_mail(now)
		if me:
			me.hear_news()
		if me:
			me.new_post(order.PlayerPost)
			for g: Dictionary in order.TakeEarned():
				var isl: Dictionary = world.islands[int(g.island)]
				me.unit_report(String(isl.name), Vector3(isl.pos[0], 0.0, isl.pos[1]), float(g.honour))
		for s: Dictionary in order.Seized():  # a sea ruler took an island from another: its flag changes
			var region: String = world.islands[int(s.island)].get("id", "gen_%d" % int(s.island))
			if ledger.has(region):
				ledger[region].control = String(s.faction)
		if me:
			me.marine_pay(now)
			if me.marine_order == "escort" and order.PlayerUnit >= 0:
				order.Station(island_index(island_near(me.global_position)))


## The island whose waters you are in ("" = the open sea): what happens there happens before your eyes, not in the books.
func _region_near(me: Node3D) -> String:
	if me == null:
		return ""
	for i in world.islands.size():
		var w: Dictionary = world.islands[i]
		if Vector2(me.global_position.x - w.pos[0], me.global_position.z - w.pos[1]).length() < float(w.radius) + 1500.0:
			return w.get("id", "gen_%d" % i)
	return ""


## Something struck a house (or a shipyard) with this much `damage` (1 = 20 kJ: src/sim/strength.gd SHOT_J): it leaves a hole where
## it went in, enough of it brings down a front, then all of it, on whoever is in it (ADR-009, ADR-023). `at`, `way`: where and which way.
func struck(body: Node, damage: float, by_player: bool, at := Vector3.INF, way := Vector3.ZERO, kind := "cannon", by := "") -> void:
	var nm := str(body.name)
	var i := island_index(island_near(body.global_position))
	if i < 0 or order == null:
		return
	var page: Dictionary = broken.get_or_add(nm, {"i": i, "t": World.clock.minutes, "parts": {}})
	page.t = World.clock.minutes
	if body.is_in_group("shipyard"):
		page.parts.slip = float(page.parts.get("slip", 0.0)) + damage * Breakage.Strength.SHOT_J
		if page.parts.slip > 140.0 * Breakage.Strength.SHOT_J and order.WreckStocks(i) != "":
			page.parts.erase("slip")
			if breakage:
				breakage.burst("wood", body.global_position + Vector3.UP * 2.0, Vector3(2.0, 1.5, 6.0), way, 12, 0)
			SaveGame.say(tr("The ship on the slip is matchwood."))
			_blamed(i, -20.0, by_player)
		return
	var half: Variant = body.get_meta("half", null)
	if half == null or body.has_meta("ruin"):
		return
	var stands: float = clampf(half.x * half.y * half.z * 1.6, 60.0, 420.0)
	var had := float(page.parts.get("house", 0.0)) / Breakage.Strength.SHOT_J
	page.parts.house = (had + damage) * Breakage.Strength.SHOT_J
	if had + damage < stands:
		if at.is_finite() and kind == "cannon" and damage > 3.0 and breakage:
			breakage.hole(body, at, way, had < stands * 0.6 and had + damage >= stands * 0.6)
		return
	broken.erase(nm)
	ruins[nm] = i
	var rid: String = world.islands[i].get("id", "gen_%d" % i)
	var dead := 0
	var under: int = breakage.collapse(body, half, way, by) if breakage else 0  # (those really in it; they are off the head count by their own deaths)
	if not nm.begins_with("Marine") and ledger.has(rid):
		dead = order.HouseRuined(i, ledger[rid], under)
		_under_it(body, maxi(dead - under, 0), by_player)
		ledger[rid].news.append({"minutes": World.clock.minutes, "kind": "battle", "text": "Cannon brought down a house on %s; %d were killed in it." % [world.islands[i].name, dead] if dead > 0 else "Cannon brought down a house on %s." % world.islands[i].name})
	var where: Vector3 = body.global_position
	if by_player and dead > 0:
		Wrongs.note(self, world.islands[i].name, {"kind": "ruin", "crew": -1, "name": "you", "minutes": World.clock.minutes})
	_rebuild(nm)
	load("res://src/view/happenings.gd").tell("ruin", where, "", by_player)
	_blamed(i, -25.0 - dead * 5.0, by_player)


## You broke something of theirs: the law hears of it if somebody saw you.
func _blamed_if_seen(at: Vector3, much: float, by: String) -> void:
	if by != "player":
		return
	var isl := island_on(at)
	if isl == "":
		return
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_squared_to(at) < 900.0 and not n.knocked_out and not n.following and n.sees_you():
			_blamed(island_index(isl), much, true)
			return


## The prop as it stands now: a house with the holes that were shot in it.
func as_it_stands(p: Dictionary) -> Dictionary:
	var holes: Array = broken.get(str(p.get("name", "")), {}).get("holes", [])
	if p.type != "house" or holes.is_empty():
		return p
	var out := p.duplicate()
	out.holes = holes
	return out


## [the prop of that name, its cell (null = always built)], [] = none.
func prop_called(nm: String) -> Array:
	for key: Vector2i in _prop_cells:
		for p: Dictionary in _prop_cells[key]:
			if p.get("name", "") == nm:
				return [p, key]
	for p: Dictionary in world.props:
		if p.get("name", "") == nm:
			return [p, null]
	return []


## The prop made anew (`aside`, from _make_props) goes in the place of the old one.
func put_instead(nm: String, p: Dictionary, key: Variant, aside: Node3D) -> void:
	if key != null and not _built_cells.has(key):
		aside.free()  # (you are far away by now: it is made when you come back)
		return
	var old := get_node_or_null(nm)
	if old:
		if key != null:
			_built_cells[key].erase(old)
		remove_child(old)
		old.queue_free()
	var made := _place_props(aside, [p])
	if key != null:
		_built_cells[key].append_array(made)
	if not made.is_empty():
		_floor_gone(made[0].global_position)


## Something people stand on was built anew (a hole in a dock, a house that fell in): whoever and whatever rests about there falls, if there
## is nothing under them any more.
func _floor_gone(at: Vector3) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.global_position.distance_squared_to(at) < 3600.0:
			n._rest_at = Vector3.INF
	for n: Variant in Errands.bodies.lying:
		if is_instance_valid(n) and n.global_position.distance_squared_to(at) < 3600.0 and not n.has_meta("borne") and not n.has_meta("on_ship"):
			Errands.bodies.let_fall(n)
	var me := get_tree().get_first_node_in_group("player")
	for d: Dictionary in me.dropped if me else []:
		var was := Vector3(d.x, d.y, d.z)
		if was.distance_squared_to(at) < 3600.0:
			var under := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(was + Vector3.UP * 0.5, was + Vector3.DOWN * 40.0, 1))
			if not under.is_empty() and under.position.y < was.y - 0.3:
				d.y = under.position.y
				preload("res://src/view/drops.gd").moved(me, int(d.no))


func _blamed(i: int, much: float, by_player: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var law: String = Errands.law_of(world.islands[i].name)
	if by_player and player and law != "":
		player.change_reputation(law, much)


## The prop called `nm` is made again if it stands (it became a ruin, or was mended).
func _rebuild(nm: String) -> void:
	for key: Vector2i in _prop_cells:
		for p: Dictionary in _prop_cells[key]:
			if p.get("name", "") != nm:
				continue
			if _built_cells.has(key):
				var list: Array = _built_cells[key]
				for n: Variant in list.duplicate():
					if is_instance_valid(n) and str(n.name) == nm:
						list.erase(n)
						remove_child(n)
						n.queue_free()
						var made := _build_props([p])
						list.append_array(made)
						if not made.is_empty():
							_floor_gone(made[0].global_position)
			return
	var old := get_node_or_null(nm)  # (a Marine place: always there, filed in no cell)
	for p: Dictionary in world.props:
		if old and p.get("name", "") == nm:
			remove_child(old)
			old.queue_free()
			_build_props([p])
			return


var _mended := {}  ## island index -> houses built again that you would have seen spring up: they stand once you look away


## Houses the islands have built again.
func _mend() -> void:
	if breakage:
		breakage.mend_day(World.clock.minutes)
	if ruins.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	for i in world.islands.size():
		var n: int = order.TakeMended(i) + int(_mended.get(i, 0))
		for nm: String in ruins.keys():
			if n > 0 and ruins[nm] == i and not nm.begins_with("Marine"):
				var at := get_node_or_null(nm) as Node3D
				if at and not _out_of_sight(Vector2(at.global_position.x, at.global_position.z), cam):
					continue
				n -= 1
				ruins.erase(nm)
				_rebuild(nm)
		_mended[i] = n


## Houses that raiders' guns brought down while you were away (csharp/Sim/Harbour.cs Shell): which ones, by the town's dice.
func _shelled() -> void:
	for i in world.islands.size():
		var n: int = order.TakeShelled(i)
		if n <= 0:
			continue
		var isl: Dictionary = world.islands[i]
		var there: Array = world.props.filter(func(p: Dictionary) -> bool: return p.type == "house" and p.has("pos") and str(p.get("name", "")).begins_with("GenHouse") and not ruins.has(p.name) \
			and Vector2(p.pos[0] - isl.pos[0], p.pos[1] - isl.pos[1]).length() < float(isl.radius))
		for k in mini(n, there.size()):
			var p: Dictionary = there[posmod(hash([World.world_seed, World.clock.day(), i, k]), there.size())]
			var at := get_node_or_null(str(p.name)) as Node3D
			if ruins.has(p.name) or at and not _out_of_sight(Vector2(at.global_position.x, at.global_position.z), get_viewport().get_camera_3d()):
				continue
			ruins[str(p.name)] = i
			_rebuild(str(p.name))


## Those who left an island for a better one, those with a name and the many.
## Somebody with a name moves to another island for good: a home and a place of work there; the head counts follow.
func settle(n: Node, island: String, now: float) -> void:
	var town: Dictionary = {}
	for isl: Dictionary in world.islands:
		if isl.name == island and not isl.get("towns", []).is_empty():
			town = isl.towns[0]
	if town.is_empty() or n.island == island:
		return
	var from: String = n.island if n.island != "" else str(n.home_island)
	if island_near(n.global_position) != island:  # they aren't there: they have to sail there (law 3)
		Voyages.start(self, n, island, now, "left %s for %s, looking for a better life" % [from, island])
		return
	var row: int = n.get_meta("row", -1)
	if row >= 0:  # one of the crowd (you brought them here): their row lives here from now on, and will be here after a load
		population.Finish()
		population.MoveTo(row, island)
		for r: Dictionary in ledger.values():
			if r.name == from or r.name == island:
				Books.people(r, int(r.population) + (1 if r.name == island else -1))
	else:
		heads(from, island)
	new_home(n, island)
	if row >= 0:
		population.SetHome(row, n._stats.home[0], n._stats.home[1], n._stats.home_y)
	n.home_island = island
	Living.write(n, now, "came to live on %s" % island)


## One person with a name fewer on one island's books and one more on another's; its purse stays what it was, and no row of the crowd goes for it.
func heads(from: String, to: String) -> void:
	for r: Dictionary in ledger.values():
		if r.name == from or r.name == to:
			var one := 1 if r.name == to else -1
			Books.people(r, int(r.population) + one)
			_off[r.name] = int(_off.get(r.name, 0)) + one


## A house to live in on an island (its emptiest, in its first town) and a place of work there: everything that says where they live.
func new_home(n: Node, island: String, k := 0) -> void:
	var i := island_index(island)
	if i < 0 or world.islands[i].get("towns", []).is_empty():
		return
	var town: Dictionary = world.islands[i].towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	var spots: Array = town.get("spots", [])
	var h := absi(hash([n.id, island, k]))
	var work := c + Vector2.from_angle(h % 628 / 100.0) * float(town.radius) * 0.6
	if not spots.is_empty():
		work = Vector2(spots[h % spots.size()][0], spots[h % spots.size()][1])
	var best := {}
	for p: Dictionary in _houses_round(c, float(town.radius) + 10.0):
		if best.is_empty() or _living_in(p) < _living_in(best):
			best = p
	var home := work
	var y := preload("res://src/sim/town_plan.gd").ground_y(town, home)
	if not best.is_empty():
		home = WorldGen.door_spot(best, _living_in(best))
		_doors[best.name] = int(_doors.get(best.name, 0)) + 1
		y = float(best.get("y", y))
	n._stats.home = [home.x, home.y]
	n._stats.home_y = y
	for s: Dictionary in n._routine:
		s.place = [home.x, home.y] if s.doing in ["sleep", "eat"] else [work.x, work.y]
	n.island = island
	n._home = Vector3(home.x, y, home.y)


func _living_in(house: Dictionary) -> int:
	return int(house.get("_residents", 0)) + int(_doors.get(house.name, 0))


## Houses people live in within r of a point (out of the world's plan, built or not).
func _houses_round(c: Vector2, r: float) -> Array:
	var out: Array = []
	var a := Vector2i(floori((c.x - r) / PROP_CELL), floori((c.y - r) / PROP_CELL))
	var b := Vector2i(floori((c.x + r) / PROP_CELL), floori((c.y + r) / PROP_CELL))
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			for p: Dictionary in _prop_cells.get(Vector2i(x, z), []):
				if p.type == "house" and not p.get("for_sale", false) and not p.has("site") and not ruins.has(p.name) and Vector2(p.pos[0], p.pos[1]).distance_to(c) <= r:
					out.append(p)
	return out


## The house whose door is nearest to a point, {} = none within r.
func house_near(at: Vector2, r: float) -> Dictionary:
	var best := {}
	for p: Dictionary in _houses_round(at, r + 12.0):
		var d: float = WorldGen.door_spot(p, 0).distance_to(at)
		if d < r:
			r = d
			best = p
	return best


## Where a person is now, body or no body (src/view/known.gd whereabouts).
func whereabouts(id: String) -> Dictionary:
	return Errands.known.whereabouts(id)


## A door for one of the crowd you have met (their home was a street corner): that of the house nearest to it. {at, y, house}
func door_near(at: Vector2) -> Dictionary:
	var h := house_near(at, 70.0)
	if h.is_empty():
		return {}
	var slot := _living_in(h)
	_doors[h.name] = int(_doors.get(h.name, 0)) + 1
	return {"at": WorldGen.door_spot(h, slot), "y": float(h.get("y", 0.0)), "house": h.name}


## A thing of the world's plan by its name, near a point ({} = none).
func prop_named(nm: String, at: Vector2) -> Dictionary:
	var c := Vector2i(floori(at.x / PROP_CELL), floori(at.y / PROP_CELL))
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			for p: Dictionary in _prop_cells.get(c + Vector2i(x, z), []):
				if p.get("name", "") == nm:
					return p
	for p: Dictionary in world.get("props", []):
		if p.get("name", "") == nm:
			return p
	return {}


## Who was in a house that came down: those who live there and were at home, up to `dead` of them (law 7: it is they who die, not
## somebody at the other end of the island); the others there find another roof.
func _under_it(house: Node3D, dead: int, by_player: bool) -> void:
	var at := Vector2(house.global_position.x, house.global_position.z)
	var island := island_near(house.global_position)
	var gone := 0
	for n: Variant in _people.duplicate():
		if not is_instance_valid(n) or n.dead or n.aboard or n.has_meta("voyage") or not n._stats.get("home") is Array or Vector2(n._stats.home[0], n._stats.home[1]).distance_to(at) > 10.5 or str(n.id).begins_with("start_"):
			continue
		var there: bool = n.doing in ["sleep", "eat"] and (not n.is_physics_processing() or get("breakage") == null and Vector2(n.global_position.x, n.global_position.z).distance_to(at) < 9.0)  # (whoever is awake there falls under the beams: breakage.gd)
		if there and gone < dead:
			gone += 1
			n.set_meta("head_off", true)
			if n.get_meta("row", -1) < 0:
				_off[island] = int(_off.get(island, 0)) - 1
			_slay(n, "player" if by_player else "cannon")
		elif n.get_meta("row", -1) < 0:
			new_home(n, island)
	population.Finish()
	for r: Array in population.HomesNear(at.x, at.y, 10.5):
		if _bg.has(r[0]):
			continue
		if r[1] and gone < dead:
			gone += 1
			Errands.known.died(str(population.Person(r[0]).id), true)
			population.Die(r[0])


func _slay(n: Node, by: String) -> void:
	n.health.current = 0
	if n.has_method("_die"):
		n.call("_die", by)
		return
	n.knocked_out = true
	n.kill(by)


func _live_moves(moves: Array, now: float) -> void:
	for move: Dictionary in moves:
		_migrate_someone(move, now)
	if population:  # the Ledger's head counts are real rows: strangers move with its migrations, are born and die with it
		var scale: float = _born.get("scale", 1.0)
		for move: Dictionary in moves:
			_row_moves.append([ledger[move.from].name, ledger[move.to].name, int(round(float(move.people) * scale))])
		# (never wait for the people's tick: what is owed is done next time, the counts catch up. While time runs fast that tick rests, and
		# FollowSoon would work through the last beat's moves right here, up to 0.1 s: they pile up until you slow down, 2026-12-29)
		if not population.Busy and Engine.time_scale <= 1.0:
			var sailed: Dictionary = population.TakeHeads()  # (those who went by themselves: a notable on your trail, a passenger)
			var targets := {}
			for r: Dictionary in ledger.values():
				if sailed.has(r.name):
					Books.people(r, int(r.population) + int(round(float(sailed[r.name]) / scale)))
				targets[r.name] = maxi(int(float(r.population) * scale) - int(_off.get(r.name, 0)), 0)
			population.FollowSoon(_row_moves, targets, now)
			_row_moves = []


## The day of everyone with a name (and of the strangers who have a body now): some islands to a step, those steps next.
func _live_people(now: float, hours: float, met_hours := -1.0) -> void:
	var by_name := _regions_by_name()
	var groups := {}
	var met: Array = []  # (those you know have lived part of these hours already, while time ran fast)
	for npc in _people:
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out and not npc.aboard and not npc.has_meta("voyage"):
			if met_hours >= 0.0 and absf(met_hours - hours) > 0.01 and npc.met():
				met.append(npc)
				continue
			if not groups.has(npc.island):
				groups[npc.island] = []
			groups[npc.island].append(npc)
	var steps: Array[Callable] = []
	var batch: Array = []
	for isl: String in groups:
		batch.append_array(groups[isl])
		if batch.size() >= 20:
			steps.append_array(_live_in_two(batch, now, hours, by_name))
			batch = []
	if not batch.is_empty():
		steps.append_array(_live_in_two(batch, now, hours, by_name))
	if not met.is_empty() and met_hours > 0.0:
		steps.append_array(_live_in_two(met, now, met_hours, by_name))
	_living_steps = steps + _living_steps


## First where their hours have brought them, a frame later their meals, debts and meetings (both at once was a hitch).
func _live_in_two(batch: Array, now: float, hours: float, by_name: Dictionary) -> Array[Callable]:
	return [_live_hours.bind(batch, by_name), _live_batch.bind(batch, now, hours, by_name)]


## Time runs fast and the crowd's hours wait: only those you have met, with a name or out of the crowd.
func _live_met(now: float, hours: float) -> void:
	var met: Array = _people.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and not n.knocked_out and not n.aboard and not n.has_meta("voyage") and n.met())
	if not met.is_empty():
		for s: Callable in _live_in_two(met, now, hours, _regions_by_name()):
			s.call()
	if population and population.MetCount > 0:
		take_dues()
		population.TickMet(now, _living_rng.state, var_to_bytes(ledger.values()))


func _live_hours(batch: Array, by_name: Dictionary) -> void:
	batch = batch.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree())  # (someone may have left since)
	var wage := {}
	for npc: Node in batch:
		if not wage.has(npc.island):
			wage[npc.island] = Ledger.wage_factor(by_name[npc.island]) if by_name.has(npc.island) else 1.0
		npc.wage_factor = float(wage[npc.island])
		if not npc.is_physics_processing() or World.clock.minutes - npc._last_minutes > 90.0:
			npc._update_routine()  # frozen: no body to move, but the day still goes on


func _live_batch(batch: Array, now: float, hours: float, by_name: Dictionary) -> void:
	batch = batch.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree())
	for n: Node in batch:  # wages, out of their island's purse (ADR-021)
		if n.wage_due > 0.0 and by_name.has(n.island):
			n.coins += float(Books.take(by_name[n.island], n.wage_due))
			n.wage_due = 0.0
	var told: Array = Living.step(batch, now, hours, _living_rng, by_name, politics)
	for n: Node in batch:
		n.worked_hours = -1.0
	for e: Dictionary in told:
		if e.get("kind", "") == "fight":
			for n: Node in batch:
				if n.id in [e.winner, e.loser] and n.met() and not n.is_physics_processing():
					n.bruise(0.4 if n.id == e.loser else 0.15)


func _regions_by_name() -> Dictionary:
	var by_name := {}
	for r: Dictionary in ledger.values():
		by_name[r.name] = r
	return by_name


## Pirates off your screen, where you were seen, and the many: their day runs on its own thread from here.
func _live_crowd(now: float, hours: float) -> void:
	if population:
		take_dues()
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player:  # notables (ADR-003): where you were seen; their news (from the last tick) goes up on the boards. Before the tick starts: it's busy after
			var here := island_near(player.global_position)
			if here != "":
				population.PlayerSeen(here, now)
			for n: Dictionary in population.TakeNews():
				for r: Dictionary in ledger.values():
					if r.name == n.island:
						r.news.append({"minutes": n.minutes, "kind": "notable", "text": n.text})
		population.Tick(now, hours, _living_rng.state, var_to_bytes(ledger.values()))  # the many, on their own thread (no frame waits for them)


## What the people's last tick, on its own thread, took out of the islands' purses or paid in.
func take_dues() -> void:
	if population == null or population.Busy:
		return
	var dues: Dictionary = population.TakeDues()
	if not dues.is_empty():
		for r: Dictionary in ledger.values():
			if dues.has(r.name):
				Books.give(r, dues[r.name])


## Bodies that stand for a crew or a unit (a landing party, a squad, hands on a deck) are no people of the books: what is in their
## pockets is lent out of the purse they live from, and goes back into it with them. whose: a crew's id, "navy", or an island's name.
func lend(npc: Node3D, whose: Variant, coins: float) -> void:
	npc.coins = 0.0
	if order == null:
		return
	npc.set_meta("purse_of", whose)
	if whose is int:
		npc.coins = order.CrewPays(whose, coins)
	elif whose == "navy":
		npc.coins = order.Spend(coins)
	else:
		npc.coins = float(Books.take(_regions_by_name().get(whose, {}), coins))


func hand_back(npc: Node3D) -> void:
	Arms.back(self, npc)
	if order == null or not npc.has_meta("purse_of"):
		return
	_give_to(npc.get_meta("purse_of"), npc.coins)
	npc.coins = 0.0
	npc.remove_meta("purse_of")


func _give_to(whose: Variant, coins: float) -> void:
	if coins <= 0.0:
		return
	if (whose is int or whose is float) and not order.CrewInfo(int(whose)).is_empty():
		order.GivePurse(int(whose), coins, "", 0.0)
	elif whose is String and whose == "navy":
		order.Bank(coins)
	elif whose is String and _regions_by_name().has(whose):
		Books.give(_regions_by_name()[whose], coins)
	else:
		order.Sink(coins)  # (that crew is no more)


func _lent() -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.has_meta("purse_of") and not n in _people)


## Every coin there is, wherever it lies (tests: it never changes, ADR-021).
func all_coins() -> float:
	finish_live()
	population.Finish()
	take_dues()
	var sum: float = population.AllCoins() + order.AllCoins + Chests.coins(self) + Hoards.coins(self)
	for r: Dictionary in ledger.values():
		sum += Books.purse(r) + float(r.get("estate", 0.0))
	for f: Dictionary in politics.factions.values():
		sum += float(f.wealth)
	for b: Dictionary in posts.values():
		sum += float(b.coins)
	for n: Variant in _people:  # (the street crowd is among them: counted twice until 2026-12-30)
		if is_instance_valid(n):
			sum += n.coins
	for isl: String in notices:
		for n: Dictionary in notices[isl]:
			if n.state in ["open", "taken"] and n.kind != "wanted":
				sum += float(n.sum) if n.kind == "lost" else float(n.pay)
	for n: Node in _lent():
		sum += n.coins
	var me_ := get_tree().get_first_node_in_group("player")
	if me_:
		for m: Dictionary in me_.maps:  # (of an older save)
			sum += float(m.get("coins", 0))
		for a: Dictionary in me_.asks.values():
			if a.kind == "debt":
				sum += float(a.get("held", 0))
	for b: Node in get_tree().get_nodes_in_group("boat"):
		sum += float(b.chest)
	var me := get_tree().get_first_node_in_group("player")
	return sum + (float(me.coins) if me else 0.0)


## When people leave an island (Ledger migration), sometimes one of them is someone the sim follows: they (and
## their family) really move: new home + work in the other island's town, a diary line. Only people far from
## you move (nobody vanishes in front of you), and never the start island's mentor/brute.
func _migrate_someone(move: Dictionary, now: float) -> void:
	var from: Dictionary = ledger[move.from]
	var to: Dictionary = ledger[move.to]
	if _living_rng.randf() > minf(0.15 * move.people, 0.6):
		return
	var pinned: Dictionary = Errands.known.pins()
	var movers := _people.filter(func(n: Variant) -> bool:
		return is_instance_valid(n) and n.island == from.name and not n.is_physics_processing() and not n.following and not n.knocked_out and not n.dead and not n.gone and not n.aboard and n.get_meta("row", -1) < 0 and not pinned.has(n.id) and not pins.has(n.id) and not n.family.any(func(k: Variant) -> bool: return pins.has(str(k))) and not n.has_meta("on_ship") and not n.id.begins_with("start_") and n.role != "trader")  # (a trader has a bench and a store here)
	if movers.is_empty():
		return
	var who: Node = movers[_living_rng.randi() % movers.size()]
	var group: Array = [who] + movers.filter(func(n: Node) -> bool: return n.id in who.family)
	var i := island_index(to.name)
	if i < 0 or world.islands[i].get("towns", []).is_empty():
		return
	for n: Node in group:
		Voyages.start(self, n, to.name, now, "left %s for %s, looking for a better life" % [from.name, to.name])


var _heard := 0  ## what refresh_known() last worked with (a hash)


## What every island knows of the player now (word travels). Called every 2 s and right after a deed.
func refresh_known() -> void:
	_word_left = 2.0
	var player := get_tree().get_first_node_in_group("player")
	if player == null or world.is_empty() or player.get("word") == null:
		return
	var heard := hash([player.word, World.world_seed, world.islands.size()])
	if heard == _heard and player.word.deeds.is_empty() and not known.is_empty():
		return  # (nothing on its way: every island knows what it knew)
	_heard = heard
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


## The street (and district) you're on, as its signs name it: "Tar Lane, Harbour Quarter", or "" off the streets.
func street_at(p: Vector3) -> String:
	var at := Vector2(p.x, p.z)
	for isl: Dictionary in world.get("islands", []):
		if at.distance_to(Vector2(isl.pos[0], isl.pos[1])) > float(isl.radius):
			continue
		for town: Dictionary in isl.get("towns", []):
			var c := Vector2(town.pos[0], town.pos[1])
			if at.distance_to(c) > float(town.radius) + 10.0:
				continue
			var best := ""
			var best_d := INF
			for prop: Dictionary in _streets.get(town.get("streets_key", ""), []):
				var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(prop.from[0], prop.from[1]), Vector2(prop.to[0], prop.to[1])))
				if d < float(prop.width) / 2.0 + 2.5 and d < best_d:  # (front doors are a step off the street)
					best_d = d
					best = prop.street
			var district := TownPlan.district_at(town.get("districts", []), c, at)
			if best != "":
				return best + (", " + district if district != "" else "")
			if at.distance_to(c) < float(_config.towns.square_radius) and town.get("kind", "town") == "town":
				var square: Array = town.get("streets", []).filter(func(n: String) -> bool: return n.ends_with("Square") or n.ends_with("Plaza"))
				return (square[0] if not square.is_empty() else tr("Town square")) + (", " + district if district != "" else "")
	return ""


## The settlement a point is in (town, village, hamlet: its dict in world.islands[*].towns), or {}.
func town_at(p: Vector3) -> Dictionary:
	var at := Vector2(p.x, p.z)
	for isl: Dictionary in world.get("islands", []):
		if at.distance_to(Vector2(isl.pos[0], isl.pos[1])) > float(isl.radius):
			continue
		for town: Dictionary in isl.get("towns", []):
			if at.distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) + 10.0:
				return town
	return {}


## How a local tells you where a spot is: its street (they know their town's streets, the signs name them) and
## the town if it's another one, or a compass side and distance from `from` when it's off the streets.
func directions(from: Vector3, to: Vector3) -> String:
	var street := street_at(to)
	var town := town_at(to)
	if street != "":
		var other: bool = town.get("name", "") != "" and town.get("name", "") != town_at(from).get("name", "")
		return (tr("on %s") % street) + ((" " + tr("in %s") % town.name) if other else "")
	var d := Vector2(to.x - from.x, to.z - from.z)
	var near: String = get_node("Land").by(island_index(island_near(to)), to) if has_node("Land") else ""  # (people steer by what stands there)
	return tr("about %d metres %s of here") % [int(round(d.length() / 10.0)) * 10, WorldGen.compass(d)] + (", " + near if near != "" else "")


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


var _times := {}  ## island name -> [when it was worked out (ms), words]


## How things stand on an island, in its people's words (src/sim/times.gd): worked out anew every few seconds at most.
func times_of(island: String) -> Array:
	var ms := Time.get_ticks_msec()
	if not _times.has(island) or ms - int(_times[island][0]) > 8000:
		var r: Dictionary = _regions_by_name().get(island, {})
		var prices := {}
		for g: String in (Errands.goods if r.has("market") else {}):
			prices[g] = Market.price(r, g)
		_times[island] = [ms, Times.of(r, prices, Errands.goods, World.clock.minutes)]
	return _times[island][1]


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
## What word has brought to `here` of the prices on `there`: {prices: {good: price}, days: how old it is}.
func heard_prices(here: String, there: String) -> Dictionary:
	if asked.is_empty():
		PriceNews.note(asked, World.clock.day(), ledger, Errands.goods.keys())
	var i := island_index(there)
	if i < 0:
		return {}
	var id: String = world.islands[i].get("id", "gen_%d" % i)
	return PriceNews.of(asked, id, World.clock.day(), float(_news_delays(here).get(id, 0.0)))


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


## What traders have and what hangs on the boards (ADR-020).
func trade_state() -> Dictionary:
	var lent: Array = _lent().map(func(n: Node) -> Array: return [n.get_meta("purse_of"), n.coins])  # (those bodies are made anew: their coins go home)
	return {"shops": shops.duplicate(true), "notices": notices.duplicate(true), "lent": lent, "arms": Arms.save_state(self), "chests": chests.duplicate(true), "posts": posts.duplicate(true), "hoards": hoards.duplicate(true), "asked": asked.duplicate(true), "heirs": Heirs.save_state(self),
		"lost_hands": lost_hands.duplicate(true), "lanes": lane_cargo.duplicate(true), "racks": racks.duplicate(true), "afloat": Flotsam.save_state(get_tree()), "quay": Errands.quay.save_state()}


func load_trade(data: Variant) -> void:
	notices = {}
	if not data is Dictionary:
		return  # (an older save: the counters as the world began)
	if data.get("shops") is Dictionary:
		shops = TradePosts.Shop.clean(data.shops, Errands.items)  # (whoever has none in the save gets a new one from TradePosts.of)
	notices = Notices.clean(data.get("notices"))
	Heirs.load_state(self, data.get("heirs"))
	_load_matter(data)
	asked = PriceNews.clean(data.get("asked"))
	hoards = Hoards.clean(data.get("hoards"))
	Hoards.forget()
	posts = Forts.clean(data.get("posts"))
	Forts.forget()
	chests = Chests.clean_pages(data.get("chests"))
	arms = Arms.clean(data.get("arms"))
	for l: Variant in data.get("lent", []) if data.get("lent") is Array else []:
		if l is Array and l.size() == 2 and (l[1] is float or l[1] is int):
			_give_to(l[0], minf(float(l[1]), 100000.0))
	get_node("NoticeLife")._hour.clear()


const Flotsam := preload("res://src/view/flotsam.gd")


## Goods under way from a save: the lanes' loads, shot by the land guns, what floats, what is being carried to or from your ship.
func _load_matter(data: Dictionary) -> void:
	lane_cargo = {}
	for id: Variant in data.lanes if data.get("lanes") is Dictionary else {}:
		var c: Variant = data.lanes[id]
		if id is String and c is Dictionary and ["id", "from", "to", "src", "good"].all(func(k: String) -> bool: return c.get(k) is String) and ["amount", "until", "hull"].all(func(k: String) -> bool: return c.get(k) is float or c.get(k) is int) \
				and ledger.has(c.to) and ledger.has(c.src) and c.good in ["timber", "iron", "cloth"]:
			lane_cargo[id] = c.merged({"robbed": false, "depart": 0.0, "arrive": 1.0, "fx": 0.0, "fz": 0.0, "tx": 0.0, "tz": 0.0})
			lane_cargo[id].amount = clampf(float(c.amount), 0.0, 1000.0)
	if has_node("Traffic"):
		get_node("Traffic").forget()
	lost_hands = {}
	for k: Variant in data.lost_hands if data.get("lost_hands") is Dictionary else {}:
		if k is String and data.lost_hands[k] is Array and not (k.begins_with("p") and order.CrewInfo(int(k.substr(1))).is_empty()):  # (a crew that is no more needs no list)
			lost_hands[k] = data.lost_hands[k].filter(func(v: Variant) -> bool: return v is float or v is int).map(func(v: Variant) -> int: return int(v))
	racks = {}
	for k: Variant in data.racks if data.get("racks") is Dictionary else {}:
		var r: Variant = data.racks[k]
		if k is String and r is Array and r.size() == 2 and r.all(func(v: Variant) -> bool: return v is float or v is int):
			racks[k] = [clampi(int(r[0]), 0, 1000), int(r[1])]
	Flotsam.load_state(get_tree(), data.get("afloat"))
	Errands.quay.load_state(data.get("quay"))


## Every unit of goods there is, wherever it lies: {good: units} (tests: nobody's deed changes it; only what is made, used up, eaten and
## built does, and that is the day's work of Ledger, Market and Harbour). Goods already worked into a hull or a house are not in it, nor the
## weapons in people's hands.
func all_goods() -> Dictionary:
	finish_live()
	population.Finish()
	var out := {}
	var add := func(g: String, n: float) -> void: out[g] = float(out.get(g, 0.0)) + n
	var all := func(d: Dictionary) -> void:
		for g: String in d:
			add.call(g, float(d[g]))
	for r: Dictionary in ledger.values():
		all.call(r.get("market", {}))
		add.call("food", float(r.food))
	for s: Dictionary in shipments + lane_cargo.values():
		add.call(s.good, float(s.amount))
	if order:
		all.call(order.AllGoods())
	for b: Node in get_tree().get_nodes_in_group("boat"):
		all.call(b.matter())
	for s: Dictionary in shops.values():
		all.call(TradePosts.Shop.holds(s, Errands.items))
	all.call(Flotsam.goods(get_tree()))
	all.call(Errands.quay.goods())
	for b: Node in get_tree().get_nodes_in_group("cannonball"):
		add.call("iron", b.iron if not b.is_queued_for_deletion() else 0.0)
	for k: String in racks:
		add.call("iron", float(racks[k][0]) / 10.0)
	all.call(Arms.holds(self))
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if not n.bag.is_empty() and not n.is_queued_for_deletion():
			for e: Array in n.Bag.matters(n):
				add.call(e[0], float(e[1]))
	for post: Dictionary in posts.values():
		add.call("food", float(post.food))
		add.call("timber", float(post.timber))
	var me := get_tree().get_first_node_in_group("player")
	if me:
		for things: Dictionary in [me.bag] + me.stash.values():
			for id: String in things:
				_add_item(add, id, int(things[id]))
		for d: Dictionary in me.dropped:
			_add_item(add, str(d.id), int(d.n))
		for v: Dictionary in me.voyages:
			all.call(v.cargo)
		for s: Dictionary in me.stories.values():  # (what a crew stacked up for itself)
			if s.get("scene") is Dictionary and s.scene.get("stock") is Dictionary:
				all.call(s.scene.stock)
	return out


func _add_item(add: Callable, id: String, n: int) -> void:
	var it: Dictionary = Errands.items.items.get(id, {})
	if it.get("kind", "") == "food" or it.has("good"):
		var m: Array = TradePosts.Shop.matter(Errands.items, id)
		add.call(m[0], float(m[1]) * n / float(it.get("pack", 1)))


func ledger_state() -> Dictionary:
	var out := ledger.duplicate(true)
	# (bodies that are made anew after a load: what they have in their bags lies in the stores again)
	var aboard := {}
	for b: Node in get_tree().get_nodes_in_group("boat"):  # (whoever is on a ship's deck is saved with her, bag and all)
		for s: Array in b.souls:
			if is_instance_valid(s[0]):
				aboard[s[0]] = true
	for n: Node in get_tree().get_nodes_in_group("npc"):  # (a blade lent out of an island's iron)
		if str(n.get_meta("arms_of", "")).begins_with("@") and n.weapon != "" and not n.is_queued_for_deletion():
			var m: Array = TradePosts.Shop.matter(Errands.items, n.weapon)
			for r: Dictionary in out.values():
				if r.name == str(n.get_meta("arms_of")).substr(1):
					Books.store(r, m[0], float(m[1]))
	preload("res://src/view/npcs/bag.gd").into_saved(out, get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.bag_from != "" and not aboard.has(n) and (n.has_meta("purse_of") or not n.met() and int(n.get_meta("row", -1)) >= 0 and not (n.following or n.aboard or n.knocked_out or pins.has(n.id)))))
	return out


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
	_living_steps.clear()  # (of the world before)
	_living_minutes = World.clock.minutes  # (the save has lived till then already)
	_folk_owed = 0.0
	_met_owed = 0.0
	_row_moves = []
	if not data is Dictionary:
		return
	for id: String in ledger:
		var saved: Variant = data.get(id)
		if not saved is Dictionary:
			continue
		var r: Dictionary = ledger[id]
		r.population = maxi(int(Save.number(saved.get("population"), r.population)), 0)
		r.food = maxf(Save.number(saved.get("food"), r.food), 0.0)
		r.wealth = Save.number(saved.get("wealth"), r.wealth)
		r.estate = Save.number(saved.get("estate"), 0.0)
		r.room = maxf(Save.number(saved.get("room"), r.get("room", float(r.population) * 1.3)), 10.0)
		for k: String in ["births", "leaving"]:  # (parts of people still to come or go)
			if saved.get(k) is float or saved.get(k) is int:
				r[k] = float(saved[k])
			else:
				r.erase(k)
		r.mood = clampf(Save.number(saved.get("mood"), r.mood), 0.0, 1.0)
		r.unrest = saved.get("unrest") == true
		r.control = saved.get("control") if saved.get("control") is String else r.control
		if saved.get("market") is Dictionary:  # C4: the island's stock of each good
			r.market = {}
			for g: Variant in saved.market:
				if g is String and (saved.market[g] is float or saved.market[g] is int):
					r.market[g] = maxf(float(saved.market[g]), 0.0)
		r.news = []
		for n: Variant in saved.get("news", []) if saved.get("news") is Array else []:
			if n is Dictionary and n.get("text") is String and n.get("kind") is String:
				r.news.append({"minutes": Save.number(n.get("minutes"), 0.0), "kind": n.kind, "text": n.text})


## People who should be up by now, nearest first, then rows of the crowd: one a frame. (Until 2026-12-25 two a second:
## a town filled up before your eyes. A body costs ~2 ms here, one of the crowd ~4: it is sewn on a worker thread.)
var _waking: Array = []
const CROWD_PER_CHECK := 4  ## strangers called at each check (twice a second)


func _wake_next() -> void:
	while not _waking.is_empty():
		if _waking[0] is Array:  # one of the crowd: [row, where they are]
			if not population.Busy:
				_spawn(_waking.pop_front()[0])
			return
		var npc: Variant = _waking.pop_front()  # (untyped: it may be freed)
		if is_instance_valid(npc) and npc.is_inside_tree() and not npc.knocked_out and not npc.aboard:
			_catch_up(npc)
			_set_active(npc, true)
			return


## Someone nobody has watched for a while is where their day has brought them, not where they stood when you left (or, on
## the first day, at their front door): a town doesn't set off for work because you come round the corner.
func _catch_up(npc: Node3D) -> void:
	if World.clock.minutes - float(npc.get_meta("frozen_at", -INF)) < 20.0 or npc.doing == "" or npc.following or npc.has_meta("on_ship"):
		return
	npc._update_routine()
	var there: Vector3 = npc._home
	var day := Routine.where(npc._routine, npc.errands, World.clock.hour())  # (or on the way there: nobody jumps from door to workplace)
	if not day.is_empty() and not npc.has_meta("outing"):
		var g: float = terrain.terrain.height(day.at.x, day.at.y) if terrain else 0.0
		there = Vector3(day.at.x, g if g > 0.5 else npc._home.y, day.at.y)
	if npc.doing == "sleep" and (_crowd_open > 0 or _out_of_sight(Vector2(npc.global_position.x, npc.global_position.z), get_viewport().get_camera_3d())):
		var was := npc.global_position
		npc.global_position = npc._home
		if npc.put_to_bed():
			return
		npc.global_position = was
	if Vector2(there.x - npc.global_position.x, there.z - npc.global_position.z).length() < 3.0:
		return
	var cam := get_viewport().get_camera_3d()
	if _crowd_open <= 0 and not (_out_of_sight(Vector2(npc.global_position.x, npc.global_position.z), cam) and _out_of_sight(Vector2(there.x, there.z), cam)):
		return
	var at := _free_spot(Vector2(there.x, there.z))
	if at != Vector3.INF:
		npc.global_position = at


## You have slept (or the night has gone by some other way) with your eyes shut: everybody near you is where the clock has them now.
func morning_has_come() -> void:
	_crowd_open = 8
	for npc in _people:
		if is_instance_valid(npc) and npc.is_inside_tree() and npc.is_physics_processing() and not npc.knocked_out and not npc.following and not npc.has_meta("on_ship"):
			npc.pastime.stop(npc)
			npc._night = {}
			npc._abed = false
			npc.set_meta("frozen_at", -INF)
			_catch_up(npc)


## Frozen people don't move; their day still runs in live() above.
func _set_active(npc: Node3D, on: bool) -> void:
	if npc.is_physics_processing() != on:
		if on and npc.has_method("ensure_model"):
			npc.ensure_model()
		npc.set_physics_process(on)
		npc.visible = on
		if on:
			npc.velocity = Vector3.ZERO
			var ground: float = terrain.terrain.height(npc.global_position.x, npc.global_position.z)
			if npc.global_position.y < ground - 0.5:  # (a body made with another spot's height can start inside a hill)
				npc.global_position.y = ground + 0.3
		elif npc.has_method("drop_model"):
			npc.set_meta("frozen_at", World.clock.minutes)
			npc.drop_model()  # frozen far away: the heavy 3D person goes (its name, memory, routine stay)


## Detailed water + sea floor stay under the player (snapped so the waves don't slide).
func _follow(p: Vector3) -> void:
	var main := get_parent()
	var water := main.get_node_or_null("Water") as Node3D
	if water:  # round the camera (its rings are finest in the middle), not snapped: the waves are drawn in world space
		var cam := get_viewport().get_camera_3d()
		var c := cam.global_position if cam else p
		water.global_position = Vector3(c.x, water.global_position.y, c.z)
	var floor_body := main.get_node_or_null("SeaFloor") as Node3D
	if floor_body:
		floor_body.global_position = Vector3(snappedf(p.x, 10.0), floor_body.global_position.y, snappedf(p.z, 10.0))
	if _far_sea:
		var eye := get_viewport().get_camera_3d()  # (round the camera, as the near sea is: round you, a gap opened between them)
		var at := eye.global_position if eye else p
		_far_sea.global_position = Vector3(at.x, -0.44, at.z)  # (exactly round the camera: in steps of 4 m it left a gap to the near sea, a row of white dashes; a hair lower: it lies under the near sea's rim)
	var wall := get_node_or_null("StormWall") as Node3D
	if wall:
		wall.visible = Vector2(p.x, p.z).length() > 48000.0  # from far inside it only showed as odd pale panels in the fog


## The state of the sea round you (rough in a wind and far from land, calm in harbour), and the waves' phase for
## the water shader (ships read the same waves: floating.gd).
var _shelter_left := 0.0
var _open_water := 0.3
var _open_sea := -1.0  ## the sea out there, before the land takes any of it away (lee.gd)


func _sea(p: Vector3, delta: float) -> void:
	_shelter_left -= delta / maxf(Engine.time_scale, 1.0)
	if _shelter_left <= 0.0 and world.has("islands"):
		_shelter_left = 0.5
		var gap := INF
		for isl: Dictionary in world.islands:
			gap = minf(gap, Vector2(p.x, p.z).distance_to(Vector2(isl.pos[0], isl.pos[1])) - float(isl.radius))
		_open_water = lerpf(0.2 if Waves.lee_new.is_empty() else 0.45, 1.0, smoothstep(40.0, 600.0, gap))
		var hz := get_tree().get_first_node_in_group("hazards")
		if hz and not hz.squall_at(Vector2(p.x, p.z)).is_empty():
			_open_water += 0.6
	# Sea state: a fresh wind = 1; a gale from a storm piles it up to ~6 (a 10 m sea, crest to trough) in open water.
	# The sea answers to the MEAN wind (no gusts) and slowly, the way a real swell builds over minutes: it used to follow
	# every gust within a second, so the waves swelled and shrank like breathing (developer, 2026-12-13).
	var want: float = _open_water * (lerpf(0.2, 1.1, World.mean_wind.length()) + World.storm * 4.8)
	var rate := 0.015 + 0.06 * World.storm  # ~1 minute from a light sea to a fresh one; a storm builds faster
	if _open_sea < 0.0:
		_open_sea = Waves.state / Waves.lee_here
	_open_sea = lerpf(_open_sea, want, 1.0 - exp(-delta * rate * 3.0))
	Waves.state = _open_sea * Waves.lee_here if Waves.locked_state < 0.0 else Waves.locked_state  # (behind an island it lies down as you sail in, not a minute later)
	Waves.follow(Vector2(p.x, p.z), World.mean_wind, World.current, delta)  # the swell runs with the wind and rears up against a current
	# surf on the beaches (surf.gdshaderinc): there is always some, more in a wind, a lot in a storm
	RenderingServer.global_shader_parameter_set("surf", clampf(0.35 + 0.55 * World.mean_wind.length() + World.storm * 1.2, 0.2, 2.0))
	Cloth.blow(World.wind, delta, p)
	_tell_climate(Vector2(p.x, p.z), delta)
	var water := get_parent().get_node_or_null("Water") as MeshInstance3D
	if water:
		var mat := water.get_surface_override_material(0) as ShaderMaterial
		if mat:
			mat.set_shader_parameter("waves", Waves.uniforms())
			_small_waves(mat, delta)
			if _sea_quality != str(Settings.values.get("water", "high")):
				_make_sea_mesh()


## The film of the wind's small waves (csharp/Sim/FineWaves.cs), worked out behind the loading screen, and the way they run: when the
## wind has turned they fade over to the new way (turned round, they would swing like a carpet).
static var _film: Texture2DArray = null
static var _lace: ImageTexture = null
var _way := INF
var _way_was := 0.0
var _way_over := 1.0


func _film_of(mat: ShaderMaterial) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _film == null:
		_film = Texture2DArray.new()
		_film.create_from_images(Waves._sea.TheFilm())
		_lace = ImageTexture.create_from_image(Waves._sea.Lace())
	mat.set_shader_parameter("film", _film)
	mat.set_shader_parameter("lace_tex", _lace)


func _small_waves(mat: ShaderMaterial, delta: float) -> void:
	if mat.get_shader_parameter("film") == null:
		_film_of(mat)
	if World.wind.length() > 0.03 and _way_over >= 1.0 and absf(wrapf(World.mean_wind.angle() - _way, -PI, PI)) > 0.22:
		_way_was = _way if _way < INF else World.mean_wind.angle()
		_way = World.mean_wind.angle()
		_way_over = 0.0
	_way_over = minf(_way_over + delta / 6.0, 1.0)
	var way := _way if _way < INF else 0.0
	RenderingServer.global_shader_parameter_set("sea_way", Vector4(cos(way), sin(way), _way_was, 1.0 - smoothstep(0.0, 1.0, _way_over)))


## The near sea's mesh, as fine as Settings "water" asks (src/view/sea_mesh.gd).
var _sea_quality := ""


func _make_sea_mesh() -> void:
	var water := get_parent().get_node_or_null("Water") as MeshInstance3D
	if water == null:
		return
	_sea_quality = str(Settings.values.get("water", "high"))
	var SeaMesh := preload("res://src/view/sea_mesh.gd")
	var spec: Array = SeaMesh.spec_for(_sea_quality)
	water.mesh = SeaMesh.make(float(spec[0]), int(spec[1]))
	water.extra_cull_margin = 16.0
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (water casts no shadow: drawing it again for the sun cost a third of the frame)


## The barrier at the edge of the world: a dark wall of storm all round the sea (boat.gd pushes you back).
func _make_storm_wall() -> void:
	var wall := MeshInstance3D.new()
	wall.name = "StormWall"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 100500.0
	cyl.bottom_radius = 100500.0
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
	var inner := 182.0  # (under the rim of the near sea, sea_mesh.gd RADIUS 190)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 64
	for s in segments:
		var a := TAU * s / segments
		var b := TAU * (s + 1) / segments
		var p := [Vector3(cos(a) * inner, 0, sin(a) * inner), Vector3(cos(a) * FAR_SEA, 0, sin(a) * FAR_SEA),
			Vector3(cos(b) * inner, 0, sin(b) * inner), Vector3(cos(b) * FAR_SEA, 0, sin(b) * FAR_SEA)]
		for v: int in [0, 1, 2, 1, 3, 2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p[v])
	_far_sea = MeshInstance3D.new()
	_far_sea.layers = 1 | Mirrors.IN
	_far_sea.name = "FarSea"
	_far_sea.mesh = st.commit()
	var mat: ShaderMaterial = water.get_surface_override_material(0).duplicate()
	_film_of(mat)
	mat.set_shader_parameter("far_ring", true)  # (no big waves: on huge triangles they smeared into bright streaks)
	_far_sea.material_override = mat
	_far_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far_sea)


# --- Flags (2026-12-06, developer: "recognizing ship and land by flags, seed generated"): src/sim/flags.gd designs ---
const Flags := preload("res://src/sim/flags.gd")
const FLAG_RANGE := 700.0  ## ships/poles within this get their flag hung (and re-checked: islands change hands)
var _flag_tex := {}  ## key -> ImageTexture (one per flag in the world)


## Whose flag an island flies: its ruler's (Ledger control), or its own when nobody rules it.
func flag_key_of_island(island_name: String) -> String:
	for r: Dictionary in ledger.values():
		if r.name == island_name and politics.get("factions", {}).has(String(r.get("control", ""))):
			return "faction:" + String(r.control)
	return "island:" + island_name


## Whose flag a ship flies: its faction's; a free pirate crew its own; anyone else (merchants, fishers) its home port's.
func flag_key_of_ship(s: Node) -> String:
	var e: Variant = s.get("entry")
	if e is Dictionary and e.get("kind") == "pirate" and String(e.get("faction", "")) == "":
		return "crew:%s" % str(e.get("id"))
	var f: String = s.crew_faction() if s.has_method("crew_faction") else ""
	if politics.get("factions", {}).has(f):
		return "faction:" + f
	return flag_key_of_island(s.crew_home() if s.has_method("crew_home") else "")


func flag_design(key: String) -> Dictionary:
	var id := key.get_slice(":", 1)
	var me := get_tree().get_first_node_in_group("player")
	if key.begins_with("player:") and me and not me.own_flag.is_empty():
		return me.own_flag
	if key.begins_with("faction:") and politics.get("factions", {}).has(id):
		var f: Dictionary = politics.factions[id]
		return Flags.design(World.world_seed, key, String(f.get("kind", "island")), String(f.get("color", "")))
	return Flags.design(World.world_seed, key, "crew" if key.begins_with("crew:") else "island")


## What the flag is called once you know it.
func flag_name(key: String) -> String:
	var id := key.get_slice(":", 1)
	if key.begins_with("player:"):
		return tr("Your flag")
	if key.begins_with("faction:") and politics.get("factions", {}).has(id):
		return String(politics.factions[id].get("name", id))
	if key.begins_with("crew:") and order:
		return String(order.CrewInfo(int(id)).get("name", tr("a pirate crew")))
	return tr("%s (island)") % id


func flag_texture(key: String) -> ImageTexture:
	if not _flag_tex.has(key):
		_flag_tex[key] = ImageTexture.create_from_image(Flags.image(flag_design(key)))
	return _flag_tex[key]


## Hang `key`'s flag at height `top` on `node` (replaces the one there): a 3:2 cloth along the node's length (z).
func fly_flag(node: Node3D, key: String, top: float, width: float) -> void:
	var cloth: MeshInstance3D = node.get_node_or_null("Flag")
	if cloth == null:
		cloth = MeshInstance3D.new()
		cloth.name = "Flag"
		var q := QuadMesh.new()
		q.size = Vector2(width, width / 1.5)
		q.subdivide_width = 14
		q.subdivide_depth = 4
		cloth.mesh = q
		cloth.extra_cull_margin = width * 1.5  # (the wind lays it out well away from where the quad is)
		cloth.rotation.y = PI / 2.0  # (a quad faces +z: turned, it streams back along the hull)
		cloth.position = Vector3(0, top - width / 3.0, width / 2.0)
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(cloth)
	var m := Cloth.material(Cloth.FLAG, flag_texture(key))
	m.set_shader_parameter("width", (cloth.mesh as QuadMesh).size.x)
	cloth.material_override = m
	node.set_meta("flying", key)


## Every ship and pole near you flies the right flag (called twice a second).
func _fly_flags(player: Node3D) -> void:
	var at := player.global_position
	for s: Node3D in get_tree().get_nodes_in_group("hull"):
		if s.is_in_group("boat"):
			_fly_own(s, player)
		elif s.global_position.distance_to(at) < FLAG_RANGE:
			var key := flag_key_of_ship(s)
			if s.get_meta("flying", "") != key:
				_hang(s, key, s.hit_radius() if s.has_method("hit_radius") else 6.0)
	for pole: Node3D in get_tree().get_nodes_in_group("flagpole"):
		if pole.global_position.distance_to(at) < FLAG_RANGE:
			var k := String(pole.get_meta("flag_key", ""))
			var key := k if k != "" else flag_key_of_island(island_on(pole.global_position))
			if pole.get_meta("flying", "") != key:
				var h := float(pole.get_meta("top", 7.0))
				fly_flag(pole, key, h, clampf(h * 0.28, 1.6, 8.0))
	var here := island_on(at)  # standing on an island: its people tell you whose flag that is
	if here != "" and player.has_method("learn_flag"):
		player.learn_flag(flag_key_of_island(here))


## ADR-007: your boat flies what you sail under (nothing for a nobody), at the size of the ship you have now.
func _fly_own(boat: Node3D, player: Node3D) -> void:
	var key: String = player.flag_key() if player.has_method("flag_key") else ""
	var r: float = boat.hit_radius()
	var now := "%s|%.1f" % [key, r]
	if boat.get_meta("own_flag", "") == now:
		return
	var old := boat.get_node_or_null("Flag")
	if old:
		boat.remove_child(old)
		old.queue_free()
	boat.remove_meta("flying")
	boat.set_meta("own_flag", now)
	if key != "":
		_hang(boat, key, r)


## From the top of the mast, streaming aft. The flags that came with the ship's model are taken down.
func _hang(ship: Node3D, key: String, r: float) -> void:
	var width := clampf(r * 0.35, 1.2, 5.0)
	if ship.has_node("Flag"):
		fly_flag(ship, key, 0.0, width)  # (already hung: only repaint)
		return
	for part: Node3D in ship.find_children("flag*", "MeshInstance3D", true, false):
		part.hide()
	var mast := mast_top(ship)
	fly_flag(ship, key, mast.y, width)
	ship.get_node("Flag").position += Vector3(mast.x, 0.0, mast.z)


## The highest point of a ship's visible model, in the ship's own space (its mainmast's top).
func mast_top(ship: Node3D) -> Vector3:
	var best := Vector3(0, -INF, 0)
	var to_ship := ship.global_transform.affine_inverse()
	var model := ship.get_node_or_null("Model")
	if model == null:
		model = ship.get_node_or_null("Hull0")  # (a fleet's flagship)
	var hull := model if model == null or "motion" in model else model.get_node_or_null("Model")
	if hull and "motion" in hull:  # measured as if she lay level (floating.gd then moves the flag with her)
		to_ship = (hull.motion as Transform3D).affine_inverse() * to_ship
	if hull and hull.has_meta("top"):  # (a ship of ours knows)
		return to_ship * hull.global_transform * (hull.get_meta("top") as Vector3)
	for m: MeshInstance3D in (model if model else ship).find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var xf := to_ship * m.global_transform
		for v: Vector3 in m.mesh.get_faces():
			var at := xf * v
			if at.y > best.y:
				best = at
	return best if best.y > -INF else Vector3(0, 6.0, 0)


## The flag of the ship you can see best: nearest one in view within FLAG_SIGHT (null = none).
const FLAG_SIGHT := 450.0
func flag_in_view(at: Vector3, cam: Camera3D) -> Node3D:
	var best: Node3D = null
	for s: Node3D in get_tree().get_nodes_in_group("hull"):
		var d := s.global_position.distance_to(at)
		if d < FLAG_SIGHT and s.has_meta("flying") and (cam == null or cam.is_position_in_frustum(s.global_position)) \
				and (best == null or d < best.global_position.distance_to(at)) and not s.is_in_group("boat"):
			best = s
	return best


## A house's shadow from two plain shapes (walls + roof) instead of every plank, tile row and shutter: the shadow map
## draws each piece again per split, and towns were the biggest cost of the frame (2026-12-14, speed pass).
## (One metre big and stretched by the node: one mesh for every house, which the engine draws in one go.)
static var _unit_prism: PrismMesh
func _shadow_proxy(house: Node3D) -> void:
	for m: GeometryInstance3D in house.find_children("*", "GeometryInstance3D", true, false):
		if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half: Vector3 = house.get_meta("half")
	var walls := MeshInstance3D.new()
	walls.name = "ShadowProxy"
	var top := house.get_node_or_null("Top")
	var flat: bool = top == null or top.find_child("Roof", false, false) == null
	var high := half.y * 2.0 - (0.75 if flat else 0.1)  # (under a flat roof, or its own shadow blackens it from 50 m on)
	walls.mesh = unit_box()
	walls.scale = Vector3(half.x * 2.0 - 0.16, high, half.z * 2.0 - 0.16)
	walls.position = Vector3(0, high / 2.0, 0)
	walls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	walls.visibility_range_end = PROP_RANGE
	house.add_child(walls)
	if not flat:  # pitched roofs only (a flat one is in the box already)
		var rise := clampf(minf(half.x, half.z) * 0.65, 1.5, 4.2)
		var roof := MeshInstance3D.new()
		roof.name = "ShadowProxyRoof"
		if _unit_prism == null:
			_unit_prism = PrismMesh.new()
			_unit_prism.size = Vector3.ONE
		roof.mesh = _unit_prism
		roof.scale = Vector3(half.x * 2.0 + 1.0, rise, half.z * 2.0 + 1.0)
		roof.position = Vector3(0, half.y * 2.0 + rise / 2.0, 0)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		roof.visibility_range_end = PROP_RANGE
		house.add_child(roof)


## The props, plus each town square as a round "street" (2026-12-16: squares were tall grass): the ground shader
## paints it worn and grass_view keeps out. Only for the painters: never put these in world.props (streets are named).
func _ground_marks() -> Array:
	var out: Array = world.props.duplicate()
	for isl: Dictionary in world.get("islands", []):
		for town: Dictionary in isl.get("towns", []):
			var r := float(town.get("square_r", 0.0))
			if r > 0.0:
				out.append({"type": "square", "town": town.get("name", ""), "from": town.pos, "to": town.pos, "width": r * 2.0})
	return out
