extends CharacterBody3D
## Third-person player: walk / run / jump / wade, boat boarding, punch and dodge.
## PHASE 0 PLACEHOLDER: later, movement and combat rules move into src/sim and this
## script will only draw the result (see CLAUDE.md, "sim vs view").

const FloatText := preload("res://src/view/float_text.gd")
const Health := preload("res://src/sim/health.gd")
const Data := preload("res://src/sim/data.gd")
const Save := preload("res://src/sim/save.gd")
const Word := preload("res://src/sim/word.gd")
const WaterSim := preload("res://src/view/water_sim.gd")
const Waves := preload("res://src/sim/waves.gd")
const WATER_LEVEL := -0.4  ## must match the Water node height in main.tscn
var respawn_point := Vector3.ZERO  ## the real game moves it onto the generated start island (world_gen.gd)
const MOOR_RANGE := 6.0  ## get off the boat this close to a dock = moor there
const Rig := preload("res://src/view/rig.gd")
const Sfx := preload("res://src/view/sfx.gd")
const IslandBuilder := preload("res://src/view/island_builder.gd")
const ShipStyle := preload("res://src/sim/ship_style.gd")
const Looks := preload("res://src/view/people/looks.gd")
var appearance: Dictionary = Looks.yours()  ## your body, face and clothes (src/view/people/looks.gd), saved; the character screen changes it
const BLOWS := {"fists": ["punch_jab", "punch_cross", "kick_side"], "blade": ["sword_regular_a", "sword_regular_b", "sword_attack"],
	"knife": ["dagger_stab", "sword_regular_a", "dagger_stab"], "club": ["sword_regular_a", "sword_regular_b", "two_handed_overhead_slam"], "axe": ["sword_regular_b", "sword_regular_a", "two_handed_overhead_slam"], "hammer": ["sword_regular_a", "sword_regular_b", "two_handed_overhead_slam"], "estoc": ["spear_thrust", "sword_regular_a", "spear_thrust"],
	"rapier": ["spear_thrust", "sword_regular_a", "spear_thrust"], "dirk": ["dagger_stab", "sword_regular_a", "dagger_stab"], "pike": ["spear_thrust", "sword_regular_b", "spear_thrust"], "boathook": ["spear_thrust", "sword_regular_b", "spear_thrust"], "harpoon": ["spear_thrust", "spear_thrust", "two_handed_overhead_slam"],
	"halberd": ["sword_regular_b", "spear_thrust", "two_handed_overhead_slam"], "warhammer": ["sword_regular_b", "sword_regular_a", "two_handed_overhead_slam"], "pin": ["sword_regular_a", "sword_regular_b", "two_handed_overhead_slam"], "broadsword": ["sword_regular_b", "sword_regular_a", "two_handed_overhead_slam"]}  ## the three blows of a run
const Happenings := preload("res://src/view/happenings.gd")
const BLOW_WIND := 0.12  ## seconds from the press to the blow landing: long enough to see it, short enough to feel at once
const STEP_IN := 1.7  ## metres you step into a blow to reach somebody just out of it
const STEPS := ["footstep00", "footstep01", "footstep02", "footstep03"]
const Social := preload("res://src/sim/social.gd")
const Slope := preload("res://src/sim/slope.gd")
const GRAB_TIME := 2.5  ## seconds a grab holds you before you're thrown down
const GRAB_ESCAPE := 6  ## presses of attack/jump to break free
const KNOCKDOWN_TIME := 1.4  ## seconds on the ground
const INDOOR_PITCH := -1.3  ## radians: indoors the camera looks almost straight down, from above the walls
const INDOOR_ARM := 4.5  ## camera distance indoors: high enough to clear walls (3.5-4.5 m) with the roof hidden
const BOUNTY_PER_REPUTATION := 5000.0  ## coins on your head per reputation point the law loses for you (one beating ~75,000)

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 9.0
@export var swim_speed: float = 2.6  ## breaststroke
@export var swim_sprint_speed: float = 3.8  ## front crawl (sprint)
const SWIM_DEPTH := 1.3  ## feet this far under the water's surface = swimming (chest deep): you float there
const SWIM_ACCEL := 3.5  ## how fast you change speed swimming (m/s a second; on land: acceleration)
const SWIM_LIFT := 0.05  ## the swimming clips lie at the height of a standing person's head: with the feet SWIM_DEPTH down, the head dips and rises at the surface
var swimming := false  ## in deep water (sea, lake or river): floating, no fighting
var _kick_left := 0.0  ## a jump from the water: gravity, not floating, for a moment (climb out onto the shore)
## Swimming tires you; under water you hold your breath (developer 2026-12-04: stamina, drowning, diving).
const STAMINA_MAX := 100.0
const STAMINA_USE := {"float": 0.6, "swim": 1.2, "crawl": 5.0, "dive": 2.0}  ## per second in the water: ~80 s of breaststroke, 20 s of crawl
const STAMINA_BACK := 20.0  ## per second back on your feet (or on a boat)
const STAMINA_ATTACK := 8.0  ## each punch of the combo (developer's HUD sketch: "stamina, essential for attacks"); none left = you can't swing
const STAMINA_PAUSE := 0.5  ## seconds after a swing before stamina starts coming back
const BREATH_SECONDS := 30.0  ## under water this long, then you drown
const BREATH_BACK := 3.0  ## seconds with your head out to fill your lungs again
const DROWN_DAMAGE := 8.0  ## health a second with no breath left
const DIVE_SPEED := 2.0  ## metres a second down while you hold dive
const HEAD := 1.6  ## your mouth is this high over your feet
var stamina := STAMINA_MAX
var tired_left := 0.0  ## > 0 for a moment after a swing failed for lack of stamina (the HUD bar blinks)
var _stamina_pause_left := 0.0
var breath := 1.0  ## 0..1 of BREATH_SECONDS left
var diving := false  ## holding dive: swimming down
var _drown_hurt := 0.0  ## damage owed (whole points are taken)
@export var acceleration: float = 40.0  ## how fast we reach full speed (units/s^2)
@export var jump_velocity: float = 7.0
const AIR_GRIP := 0.22  ## how much of your grip you keep off the ground
const FALL_PULL := 1.18  ## coming down is a little quicker than going up: weight
const SHORT_HOP := 60.0
@export var gravity_scale: float = 2.0  ## >1 = snappier, less floaty jumps
@export var turn_speed: float = 12.0  ## how fast the model turns toward movement
@export var water_speed_factor: float = 0.5  ## wading is slower

@export_group("Combat")
@export var max_health: int = 100

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var stick_sensitivity: float = 2.5
@export var min_pitch: float = -1.2  ## radians; negative = looking down on player
@export var max_pitch: float = 0.5

var _yaw: float = 0.0
var _pitch: float = -0.35
var _boat: Node3D = null  ## the boat we are aboard, or null when on foot
var at_helm := true  ## aboard: steering, or walking the deck
const DECK_RUN := 5.4
var _deck_way := Vector3.ZERO
const DECK_SPEED := 3.0
var health: Health
var _combo: Array = Data.load_json("res://data/abilities/combo.json").hits
var _block: Dictionary = Data.load_json("res://data/abilities/block.json")
var _shockwave: Dictionary = Data.load_json("res://data/abilities/shockwave.json")
var _punch_cooldown_left: float = 0.0
var combo_step: int = 0  ## next hit of the combo (0..2)
var _combo_window_left: float = 0.0
var _attack_recent_left: float = 0.0  ## enemies sense "the player is attacking" (they may block)
var guard: float = 100.0
var blocking: bool = false
var _block_time: float = 0.0  ## seconds since block was pressed (a hit inside parry_window is a parry)
var _unblocked_for: float = 10.0  ## re-pressing guard too soon opens no parry window (no mashing)
var _heavy_left: float = 0.0  ## winding up a heavy blow
var _lunge_left: float = 0.0
var _lunge: Dictionary = {}
var _shake_left: float = 0.0
var stunned_left: float = 0.0  ## guard broken: can't act
var _guard_regen_wait: float = 0.0
var shockwave_cooldown_left: float = 0.0
const Evade := preload("res://src/view/player/evade.gd")
var evade := Evade.new(self)
var _rig: Rig  ## null if the model file is missing (then the capsule shows)
var climb: RefCounted = preload("res://src/view/player/climbing.gd").new(self)  ## walls, cliffs, ship sides
var stealth: RefCounted = preload("res://src/view/stealth.gd").new(self)  ## crouching, who sees you, purses, sleepers (ADR-012)
var land_gun: RefCounted = preload("res://src/view/player/land_gun.gd").new(self)  ## a cannon ashore you're at
var coins: int = 0
const Progression := preload("res://src/sim/progression.gd")
var xp := 0  ## ADR-004 R1: experience from what you do; levels give stat points
var points := 0  ## stat points not spent yet
var stats := {"strength": 0, "toughness": 0, "agility": 0, "seamanship": 0, "charisma": 0}
var grabbed_by: Node3D = null  ## a rough character holding you (mash attack/jump to escape)
var _grab_left: float = 0.0
var _escape_presses: int = 0
var knocked_down_left: float = 0.0
var sailed := 0.0  ## metres you've sailed: your own navigation experience (src/sim/navigation.gd)
var navigator_skill := 0.0  ## the best navigator on your crew
var crew: Array = []  ## ids of the people sailing with you
var god := false  ## cheat: nothing hurts you
var reputation: Dictionary = {}  ## {faction id: -inf..inf} what each faction knows of you (src/sim/factions.gd)
var member_of: Array = []  ## factions you've joined
var bag: Dictionary = {}  ## {item id: count} what you carry (data/items.json; I opens it)
var receipts: Array = []  ## what you bought lately: {id, n, paid, at, from, xp} (returns: errands._returns_menu; "back" = returned)
var weapon := ""  ## the item in your hand ("" = fists), picked with the number keys
var reload_left := 0.0  ## a flintlock takes a while to load again
var _held_look := ""
const Trade := preload("res://src/sim/trade.gd")
const Weapons := preload("res://src/view/weapons.gd")
const Combat := preload("res://src/sim/combat.gd")
const Fighting := preload("res://src/view/player/fighting.gd")
var fight := Fighting.new(self)  ## ADR-008: parries, mastery, abilities
const SLOTS := 6
var stash: Dictionary = {}  ## {house: {item id: count}}: your things in its chest (src/view/chests.gd)
var stash_until: Dictionary = {}  ## {house: game minute}: your rent ran out, and till then they wait for you
var bounty: Dictionary = {}  ## {faction id: coins} what each faction pays for you (crimes its people saw)
var home := ""  ## node name of the house you own ("" = none)
var tracked := ""  ## the one thing you follow (src/view/quest_log.gd): only that is on the HUD, the compass and in the world. Saved
var seeks := {}  ## people you look for: id -> the area you were told of (src/view/seek.gd), saved
var told_marks: Array = []  ## those of `marks` somebody told you of (their names): they go once you are there
var asks: Dictionary = {}  ## {giver id: ask} favours you've agreed to do (src/sim/asks.gd), + "state"
var voyages: Array = []  ## people away selling your cargo (src/view/deeds.gd), saved
var word: Dictionary = Word.empty()  ## your deeds as they spread from island to island (src/sim/word.gd), saved
var pirate_fame := 0.0  ## navy bounty already added for your pirate rank (data/factions.json "pirate_bounty")
const Order := preload("res://src/sim/order.gd")
var trained := 0.0  ## ADR-005: power learned by beating strong foes (Order.training)
var marine_post := ""  ## your Marine post from Lieutenant up ("" = none yet: the order gives it when a post falls free)
var pirate_crew := -1  ## the world-order crew you sail with (-1 = none): its ships don't attack you
var pirate_crew_name := ""
const PirateName := preload("res://src/sim/pirate_name.gd")
var player_name := PirateName.DEFAULT  ## ADR-007: typed on the New world screen, saved
var own_flag: Dictionary = {}  ## your own flag's design (kept even when it's down), saved
var flag_up := false  ## you fly it: a solo pirate, or the captain of your own crew
var nickname := ""  ## given by your first deed of note under your flag; never changes
var crew_standing := 0.0  ## your standing in that crew (its posts: data/order.json pirates.player_posts)
var corsair := false  ## you hold the World Government's letter of marque (your own flag, no hunting you)
var marine_order := "patrol"  ## what your Marine unit does: "patrol" its islands, "escort" you, "hunt" a crew
var pay_since := -1.0  ## game minute your Marine pay was last counted from (-1 = not serving)
var bribes := 0  ## times you took a pirate's money as a Marine (each makes being found out likelier)
var heard: Array = []  ## great news already told to you
var bribed: Dictionary = {}  ## {order ship key: game minute until it leaves you be}
var ship_class := "boat"  ## your boat's class (data/order.json ships; bought at a shipyard), saved
var ship_look: Dictionary = ShipStyle.fresh()  ## her paint, sails, figurehead and name (src/sim/ship_style.gd), saved
var guide: Dictionary = {}  ## how far the guided start has got (src/view/guide.gd), saved
var upgrades: Dictionary = {}  ## {plating|sails|cannons|hold: level} on your boat, saved
var flags_known := {"faction:navy": true, "faction:government": true}  ## flags you can name (info rule: learned on islands, by joining, by boarding)
var marks: Array = []  ## your flags on the map: [[x, z] or [x, z, name], ...] (at most MAX_MARKS, ADR-006)
var waypoint := -1  ## which flag is the one you head for (-1 none): the map draws a route to it, the HUD points at it
const MAX_MARKS := 40
var ship_order: Dictionary = {}  ## a ship you ordered at a shipyard: {yard, ship, ready (game minute)}
var job: Dictionary = {}  ## the job you're doing (src/view/errands.gd; saved via Errands.job_state)
var indoors: Node3D = null  ## the house you're in (Errands.house_at), or null
var _indoor_check_left := 0.0
var indoor_storey := 0  ## which storey of `indoors` you're on (0 = ground): the storeys above it are hidden
var _outdoor_arm := 5.0  ## the SpringArm's own length, read at start
var rent_until := -1.0  ## game minutes your rented home is paid until (-1 = you own it, or have none)
var _step_left: float = 0.0

@onready var _pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _model: Node3D = $Model


func _ready() -> void:
	player_name = PirateName.clean(SaveGame.pending_name)
	if not SaveGame.pending_look.is_empty():
		appearance = Looks.from_save(SaveGame.pending_look)
	floor_max_angle = Slope.max_walk_rad()
	health = Health.new(max_health)
	_rig = Rig.attach(_model, appearance)
	_rig.body.TurnOnSpot(false)  # (you turn when you say so)
	mouse_sensitivity = Settings.values.mouse_sensitivity
	# Stop the camera arm from bumping into the player's own body.
	_spring_arm.add_excluded_object(get_rid())
	_outdoor_arm = _spring_arm.spring_length
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_camera_rotation()
	add_child(MarkBeams.new())


const Flotsam := preload("res://src/view/flotsam.gd")
const MarkBeams := preload("res://src/view/mark_beams.gd")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event.is_action_pressed("weapon_next"):
		_cycle_weapon(1)
	elif event.is_action_pressed("weapon_prev"):
		_cycle_weapon(-1)
	elif _slot_pressed(event) >= 0 and _boat and _slot_pressed(event) < Naval.SHOTS.size():  # (2026-12-16) aboard, 1-3 load round, chain or grape shot
		Naval.shot = Naval.SHOTS[_slot_pressed(event)]
		SaveGame.say(tr("Guns loaded with %s shot.") % tr(Naval.shot))
	elif _slot_pressed(event) >= 0:
		var bar := hotbar()
		var i := _slot_pressed(event) + bar_from(bar)
		if i < bar.size():
			select_weapon(bar[i])
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # click = grab mouse again
	elif event.is_action_pressed("interact"):
		if climb.up_mast:
			return  # hands full: come down first
		if land_gun.post:
			land_gun.leave()
		elif _boat:
			if not at_helm and _boat.deck.near_helm(position):
				take_helm()
			elif not at_helm and not _boat.deck.gun_near(position).is_empty():
				Naval.gun_fire(self, _boat.deck.gun_near(position))
			elif Flotsam.haul(self):  # (cargo in the water beside her)
				pass
			elif not Errands.board_ship(self):  # a merchant ship alongside: board it (ADR-001); else E leaves the boat
				go_ashore()
		elif not Errands.interact(self):  # a crate, a bed, a chest, a sign right here comes first
			_toggle_boat()  # talking is the talk button (T), never "walk up and press E" (dialogue_box.gd)


var dropped: Array = []  ## what you put down and where it lies (src/view/drops.gd)
var drops_made := 0
var bar_order: Array = []  ## your weapons in the order you got them: a new one never shuffles the slots (2026-12-30)


func hotbar() -> Array:
	var mine: Array = Trade.hotbar(Errands.items, bag).slice(1)
	bar_order = bar_order.filter(func(id: String) -> bool: return id in mine)
	for id: String in mine:
		if not id in bar_order:
			bar_order.append(id)
	return [""] + bar_order


## Which of them slot 1 shows: with more than fit, the bar moves along so that the one in your hand is always on it.
func bar_from(bar: Array) -> int:
	return clampi(bar.find(weapon) - SLOTS + 1, 0, maxi(bar.size() - SLOTS, 0))


## The item in your hand ({} = fists). One you no longer carry (sold, taken) is out of your hand.
func held() -> Dictionary:
	if weapon != "" and int(bag.get(weapon, 0)) <= 0:
		weapon = ""
	return Errands.items.items.get(weapon, {})


func select_weapon(id: String) -> void:
	if id == "" or id in hotbar():
		if id != weapon:
			Sfx.play(self, "draw")
		weapon = id


func _cycle_weapon(step: int) -> void:
	var bar := hotbar()
	select_weapon(bar[posmod(bar.find(weapon) + step, bar.size())])


func _slot_pressed(event: InputEvent) -> int:
	for i in SLOTS:
		if event.is_action_pressed("slot_%d" % (i + 1)):
			return i
	return -1


## What's in your hand shows on your body.
func _show_held() -> void:
	var now: String = str(held().get("look", "")) if (_boat == null or not at_helm) and not swimming and load_ == null else ""
	var key := now + "|" + ",".join(bar_order)
	if key != _held_look:
		var worn: Array = []
		for id: String in bar_order:  # what isn't in your hand hangs on you (the first ones you got have the good places)
			if int(bag.get(id, 0)) > (1 if id == weapon and now != "" else 0):
				worn.append(str(Errands.items.items.get(id, {}).get("look", "")))
		Weapons.draw(_rig, now, worn, _held_look in ["", "?"])
		_held_look = key


var load_: Node3D  ## what you carry in your arms (a job's barrel): src/view/load.gd


## The ball goes where the ring in the middle of the screen is (gunplay.gd). On the head = a head shot (it kills all but the strong).
const HEAD_HEIGHT := 1.65
var gunplay: RefCounted = preload("res://src/view/player/gunplay.gd").new(self)


func _try_shoot(_gun: Dictionary) -> void:
	gunplay.shoot()


## A bright line where the ball flew and a puff of smoke (yours, or an enemy gunner's).
func shot_effect(from: Vector3, to: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.9, 0.6, 0.9)
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.02, from.distance_to(to))
	box.material = mat
	line.mesh = box
	line.name = "Tracer"
	get_parent().add_child(line)
	line.global_position = (from + to) / 2.0
	if from.distance_to(to) > 0.1:
		line.look_at(to)
	var smoke := MeshInstance3D.new()
	var ball := SphereMesh.new()
	var grey := mat.duplicate() as StandardMaterial3D
	grey.albedo_color = Color(0.8, 0.8, 0.8, 0.7)
	ball.material = grey
	ball.radius = 0.2
	ball.height = 0.4
	smoke.mesh = ball
	get_parent().add_child(smoke)
	smoke.global_position = from
	var t := line.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, 0.15)
	t.tween_callback(line.queue_free)
	var puff := smoke.create_tween()
	puff.tween_property(smoke, "scale", Vector3.ONE * 2.5, 0.6)
	puff.parallel().tween_property(grey, "albedo_color:a", 0.0, 0.6)
	puff.tween_callback(smoke.queue_free)


const Fleet := preload("res://src/view/fleet.gd")


## A dock within mooring distance of a ship there (a bigger one can throw her lines further), or null.
func _dock_near(point: Vector3, length := 7.0) -> Node3D:
	for dock: Node3D in get_tree().get_nodes_in_group("dock"):
		var p := Geometry3D.get_closest_point_to_segment(Vector3(point.x, 0, point.z), dock.get_meta("from"), dock.get_meta("to"))
		if p.distance_to(Vector3(point.x, 0, point.z)) < MOOR_RANGE + maxf(length - 7.0, 0.0) * 0.4:
			return dock
	return null


## Ties `boat` alongside `dock` AT ONCE (a new game, fast travel: in play she is hauled there, boat.berth). Returns where to step onto the dock.
func moor_at_dock(boat: Node3D, dock: Node3D) -> Vector3:
	var at := Fleet.berth_at(boat, dock)
	boat.moor_at(at.pos, at.yaw if boat.get("prize") == true else at.to_sea)  # (a prize is left as she lay; your own lies bow to the open sea, ready to go: 2026-12-27)
	return at.step


## E aboard, nobody alongside: by a dock she is hauled in and made fast first, then you step off; else over the side.
func go_ashore() -> void:
	var boat := _boat
	if boat == null or not boat.berthing.is_empty() or Transit.moving(self):
		return
	if boat.ferry != "" and not boat.moored:
		SaveGame.say(tr("They will land you. Wait until she is tied up."))
		return
	var dock: Node3D = _dock_near(boat.global_position, float(Order.ship(boat.ship_class).length)) if boat.sinking < 0.0 and not boat.moored else null
	if dock == null or not Transit.shown():
		_toggle_boat()
		return
	SaveGame.say(tr("Making fast..."))
	boat.holding = false
	boat.driver = null  # (the lines have her now; you may walk the deck)
	boat.berth(dock, func() -> void:
		if _boat == boat:
			_toggle_boat())


## Off the boat you are on, and nothing else: she isn't tied up, nobody goes ashore with you. You stand where you stood.
func let_go_of_boat() -> Node3D:
	var boat := _boat
	if boat == null:
		return null
	var at := global_position
	boat.deck.show_arc({})
	_boat = null
	at_helm = true
	boat.holding = false
	boat.driver = null
	reparent(boat.get_parent())
	_yaw += boat.global_rotation.y  # keep the camera looking the same way
	rotation = Vector3.ZERO
	global_position = at
	$CollisionShape3D.disabled = false
	return boat


## Who the talk button would offer right now (people who just spoke to you first, then the nearest).
func talk_candidates() -> Array:
	if _boat:  # at sea: whoever sails with you, the nearest first
		var on_deck: Array = Errands.mates.aboard().filter(func(n: Node3D) -> bool: return n.can_talk() and n.visible)
		on_deck.sort_custom(func(a: Node3D, b: Node3D) -> bool: return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
		return on_deck
	var now := Time.get_ticks_msec()
	var entries: Array = []
	var reach := maxf(Social.TALK_RADIUS, Social.SPOKE_RADIUS)
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):
		if global_position.distance_squared_to(npc.global_position) > reach * reach:
			continue  # (out of reach either way: skip the costlier checks; hundreds of people are loaded)
		if npc.can_talk() and npc.is_visible_in_tree() and (npc.last_spoke_msec >= 0 and now - npc.last_spoke_msec < 8000 or _no_wall_to(npc)):
			entries.append({"npc": npc, "distance": global_position.distance_to(npc.global_position),
				"spoke_ago": (now - npc.last_spoke_msec) / 1000.0 if npc.last_spoke_msec >= 0 else INF})
	return Social.talk_candidates(entries)


var _walls := {}  ## person -> [ms until it is asked again, nothing solid between]

## Nothing solid between your face and theirs (the HUD asks every frame: a ray three times a second).
func _no_wall_to(npc: Node3D) -> bool:
	var now := Time.get_ticks_msec()
	var had: Array = _walls.get(npc, [0, true])
	if now < int(had[0]):
		return had[1]
	if _walls.size() > 60:
		_walls.clear()
	var open: bool = preload("res://src/view/reach.gd").clear(self, global_position + Vector3.UP * 1.45, npc.global_position + Vector3.UP * 1.45, [_boat]) or preload("res://src/view/reach.gd").hand(self, global_position, npc.global_position, [_boat])
	_walls[npc] = [now + 300, open]
	return open


## The first person the talk button would offer, or null.
func talk_target() -> Node3D:
	var c := talk_candidates()
	return c[0] if not c.is_empty() else null


## Aboard: step away from the wheel and walk about. She runs on as she was: nobody steers.
func leave_helm() -> void:
	if _boat == null or not at_helm:
		return
	at_helm = false
	_boat.driver = null
	_boat.holding = not _boat.moored
	if _to_wheel:
		_to_wheel.kill()
	var here: Vector3 = _boat.deck.clamp_to_deck(_boat.deck.to_local(global_position))  # (from where you stand)
	reparent(_boat.deck, false)
	transform = Transform3D.IDENTITY
	position = here


func take_helm() -> void:
	if _boat == null or at_helm:
		return
	if _boat.ferry != "":
		SaveGame.say(tr("Her helm isn't yours. They will land you."))
		return
	at_helm = true
	_boat.holding = false
	_boat.driver = self
	reparent(_boat.seat, true)
	var from := position
	transform = Transform3D.IDENTITY
	if DisplayServer.get_name() != "headless" and from.length() < 4.0:  # the last step to the wheel
		position = from
		_to_wheel = create_tween()
		_to_wheel.tween_property(self, "position", Vector3.ZERO, 0.3)
	_model.rotation.y = 0.0


var _to_wheel: Tween


## The sea takes you off a sinking deck: you stay where you are, and swim.
func leave_sinking() -> void:
	let_go_of_boat()


## What E would do aboard, for the prompt.
func deck_prompt() -> String:
	if climb.up_mast:
		return ""
	if at_helm:
		return "Leave the boat"
	if _boat.deck.near_helm(position):
		return "Take the helm"
	return "Fire the cannon" if not _boat.deck.gun_near(position).is_empty() else "Leave the boat"


var crew_book := {}  ## {id: {post, owed (coins), at (paid up to: game minutes)}} (src/view/crew.gd)
## Food for the crew, in days for one person: it lies in your ship (boat.gd stores), the one your people are on. No ship, no stores.
var stores: float:
	get:
		var b := larder()
		return b.stores if b else 0.0
	set(v):
		var b := larder()
		if b:
			b.stores = v


func larder() -> Node3D:
	if _boat and _boat.ferry == "":
		return _boat
	var s: Node3D = Errands.mates.ship() if Errands.mates else null
	return s if s else Fleet.own(get_tree())


var hands_at := -1  ## when they were counted (physics frame), -1 = count again
var _hands := 0
var _hands_of := -1


## How many of your crew are aboard to work the ship (2026-12-28: those you had left ashore trimmed the sails and fired the guns too).
func hands() -> int:
	var now := Engine.get_physics_frames()
	if hands_at < 0 or now - hands_at > 30 or _hands_of != crew.size():
		hands_at = now
		_hands_of = crew.size()
		_hands = 0
		for id: String in crew:
			var n: Node = Errands._npc_by_id(id)
			if n == null or n.aboard and not n.dead:
				_hands += 1
	return _hands


## From the helm the guns are your crew's: you give the order.
func order_broadside() -> bool:
	if hands() == 0:
		SaveGame.say("Nobody is at your guns. Leave the helm (Space) and fire one yourself.")
		return false
	return Naval.player_fire(self)


func _on_deck(delta: float) -> void:
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(move.x, 0, move.y).rotated(Vector3.UP, _yaw)
	var foot := position.y
	_deck_way = _deck_way.move_toward(dir * (DECK_RUN if Input.is_action_pressed("sprint") else DECK_SPEED), 14.0 * delta)
	var stood := position
	position = _boat.deck.walk(position, position + _deck_way * delta)
	var went := (position - stood) / maxf(delta, 0.001)  # (on her deck, whatever way she points: the legs do what you really do)
	went.y = 0.0
	position.y = move_toward(foot, position.y, delta * (4.0 if position.y > foot else 6.0))  # (up a ladder, or a drop to the lower deck)
	if dir.length() > 0.1:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-turn_speed * delta))
	if _rig:
		_rig.hands()
		_rig.strafe(false)
		_rig.manner("", "", 1.0 - stamina / STAMINA_MAX, World.wind * 0.7)
		_rig.stance("")
		_rig.move(get_parent_node_3d().global_basis * went, _model.global_rotation.y)  # (both in world directions: eyes and hands reckon by them too)
		_rig.loop("Unarmed_Idle")
	_show_aim()
	if Input.is_action_just_pressed("attack") and not _boat.deck.gun_near(position).is_empty():
		Naval.gun_fire(self, _boat.deck.gun_near(position))
	elif Input.is_action_just_pressed("jump") and Naval.in_leap(self):  # over to the ship alongside
		Naval.board_by_force(self, Naval.in_leap(self))


## The arc of the shot you would fire now: your own gun, or (at the helm, with crew) the side you look over.
func _show_aim() -> void:
	var gun: Dictionary = {}
	var at: Vector3 = Naval.aim_point(_boat)
	if not at_helm:
		gun = _boat.deck.gun_near(position)
	elif not crew.is_empty():
		var side: float = 1.0 if Naval.side_of(_boat, at) == 1 else -1.0
		gun = _boat.deck.guns.filter(func(g: Dictionary) -> bool: return g.side == side)[0]
	_boat.deck.show_arc({} if gun.is_empty() else Naval.lay(_boat, gun, at))


## Leaves the boat you are on, or boards the nearest (`her`: that one, when two lie side by side).
const Transit := preload("res://src/view/transit.gd")


func _toggle_boat(her: Node3D = null) -> void:
	if Transit.moving(self):
		return
	if _boat == null and Naval.fight.get("mutiny", false):
		return  # (the wheel is what you are fighting for)
	if _boat:
		var boat := let_go_of_boat()
		var length := float(Order.ship(boat.ship_class).length)
		var exit_position := boat.global_position + boat.global_basis.x * maxf(2.3, length * 0.125 + 1.0) + Vector3.UP
		var dock: Node3D = _dock_near(boat.global_position, length) if boat.sinking < 0.0 else null
		if dock:  # she lies there made fast (go_ashore hauled her in): step onto the planks
			if Transit.shown():
				exit_position = boat.foot(boat.to_local(global_position).z, dock) + Vector3.UP * 0.1
			else:
				exit_position = moor_at_dock(boat, dock)
			SaveGame.autosave.call_deferred()  # docked = a safe moment
		if Transit.shown():  # over the side, not out of thin air
			Errands.crew_ashore(self)
			Transit.go(self, boat.way_off(global_position, dock), 0.0, func() -> void:
				if dock and not boat.prize and is_instance_valid(boat) and boat.moored:
					boat.swing_to_sea(dock))
		else:
			global_position = exit_position
			Errands.crew_ashore(self)
		if dock:
			Happenings.tell("landing", exit_position)
		return

	var near: Array = get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool:
		return not b.is_queued_for_deletion() and (her == null or b == her) and (global_position.distance_to(b.global_position) < b.reach() or _off_her_side(b) < (9.0 if _aboard_of(b) == null and _on_some_deck() else 3.5)))
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position))
	if her == null and near.size() > 1 and _aboard_of(near[0]) != null and global_position.distance_to(near[0].seat.global_position) > 2.6:
		near.push_back(near.pop_front())  # (standing on a prize's deck, away from her wheel: E takes you over to the other one)
	for boat: Node3D in near:
			if Transit.shown() and boat.deck.to_local(global_position).distance_to(boat.deck.clamp_to_deck(boat.deck.to_local(global_position))) > 0.7 or Transit.shown() and boat.ferry == "" and global_position.distance_to(boat.seat.global_position) > 1.8:  # over the rail, then to the wheel
				Transit.go(self, _way_aboard(boat), 0.0, _toggle_boat.bind(boat))
				return
			if boat.ferry != "":  # you are only carried: her helm is theirs
				_as_guest(boat)
				return
			boat.release_captor()  # the helm is yours now
			if not boat.moored:  # (made fast she stays so till your people are aboard: boat.gd _waits)
				boat._cast_off()
			if boat.ferry == "" and Fleet.own(get_tree()) == null:  # (you have no ship: this one is yours now)
				Fleet.make_own(self, boat)
			boat.hand = null
			_boat = boat
			if boat.chest > 0:  # (what a dead crew left in her strongbox)
				coins += boat.chest
				SaveGame.say(tr("In her strongbox: %d coins.") % boat.chest)
				boat.chest = 0
			at_helm = true
			boat.holding = false
			boat.driver = self
			boat.gift = false
			evade.stop()
			health.invulnerable = false
			$CollisionShape3D.disabled = true  # don't shove our own boat
			velocity = Vector3.ZERO
			_yaw -= boat.global_rotation.y
			reparent(boat.seat, false)
			transform = Transform3D.IDENTITY
			_model.rotation.y = 0.0  # face the bow
			_apply_camera_rotation()
			Errands.crew_aboard(self)
			return


## Metres from her rail to you (0 = on her deck).
func _off_her_side(b: Node3D) -> float:
	var on_her: Vector3 = b.deck.global_transform.affine_inverse() * global_position
	var planks: Vector3 = b.deck.clamp_to_deck(on_her)
	return Vector2(on_her.x - planks.x, on_her.z - planks.z).length() if on_her.y > planks.y - 3.5 and on_her.y < planks.y + 4.0 else INF


func _aboard_of(b: Node3D) -> Node3D:
	return b if _off_her_side(b) < 0.45 and is_on_floor() else null


func _on_some_deck() -> bool:
	return get_tree().get_nodes_in_group("boat").any(func(b: Node3D) -> bool: return _aboard_of(b) != null)


## Aboard somebody else's boat: you stand on her deck.
func _as_guest(boat: Node3D) -> void:
	_boat = boat
	at_helm = false
	evade.stop()
	health.invulnerable = false
	$CollisionShape3D.disabled = true
	velocity = Vector3.ZERO
	_yaw -= boat.global_rotation.y
	var at: Vector3 = boat.to_deck(global_position)
	reparent(boat.deck, false)
	transform = Transform3D.IDENTITY
	position = at
	_apply_camera_rotation()
	for npc: Node3D in Errands.crew_mates():  # your people out of the water after you
		if not npc.aboard and npc.following and npc.global_position.distance_to(boat.global_position) < 80.0:
			Errands.gangway.aboard(npc, boat)


## The way from where you are to her wheel: in over the nearest rail (or up her side from the water), and over the deck.
func _way_aboard(boat: Node3D) -> Array:
	var on_her: Vector3 = boat.deck.global_transform.affine_inverse() * global_position
	var planks: Vector3 = boat.deck.clamp_to_deck(on_her)
	var out: Array = []
	var off := Vector2(on_her.x - planks.x, on_her.z - planks.z).length()
	if swimming:  # to her side, and up it
		if off > 1.6:
			var side: Vector3 = boat.deck.to_global(planks + Vector3(signf(on_her.x) * 0.9, 0.0, 0.0))
			out.append(Transit.leg(Vector3(side.x, global_position.y, side.z), "swim", boat))
		out.append(Transit.leg(boat.deck.to_global(planks), "climb", boat))
	elif off > 0.5 or on_her.y < planks.y - 0.8:
		if off > Transit.LEAP - 0.6:  # along the planks first
			out.append(Transit.leg(boat.foot(on_her.z), "walk"))
		out.append(Transit.leg(boat.deck.to_global(planks), "jump", boat))
	out.append(Transit.leg(boat.seat.global_position if boat.ferry == "" else boat.deck.to_global(boat.deck.clamp_to_deck(Vector3(0.6, 0.0, 0.6))), "walk", boat))
	return out


## Pressed a blink too early (mid-swing, just before the ground) counts as soon as it can (2026-12-26); a blink too late
## at the edge of a roof still jumps (LEDGE).
const WISH := 0.22
const LEDGE := 0.12
var _wishes := {"jump": 0.0, "attack": 0.0, "dodge": 0.0}
var _ledge_left := 0.0


func _pressed(action: String, can: bool) -> bool:
	if Input.is_action_just_pressed(action):
		_wishes[action] = WISH
	if can and _wishes[action] > 0.0:
		_wishes[action] = 0.0
		return true
	return false


## Eyes on one opponent (X, middle mouse, or pressing the right stick): the camera keeps them in view, you circle them,
## and every blow goes their way. When they are down it goes over to the next one near; running lets you turn your back.
const LOCK_RANGE := 16.0
var lock: Node3D = null


func _lock_on(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var ahead := -_pivot.global_basis.z
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):
		var to := e.global_position - from
		if e.out_of_it() or to.length() > LOCK_RANGE:
			continue
		var score := to.length() * (1.6 - ahead.dot(to.normalized()))  # near, and near the middle of your view
		if score < best_score:
			best = e
			best_score = score
	return best


func _hold_lock(delta: float) -> void:
	if stealth.crouched and lock == null:
		if Input.is_action_just_pressed("lock_on"):
			stealth.tricks.mark_one()
		return
	if Input.is_action_just_pressed("lock_on"):
		lock = _lock_on(global_position) if lock == null else null
	if not is_instance_valid(lock) or lock.out_of_it() or not lock.is_inside_tree() or lock.global_position.distance_to(global_position) > LOCK_RANGE * 1.4 or _boat != null:
		lock = _lock_on(global_position) if is_instance_valid(lock) and lock.out_of_it() and _boat == null else null
	if lock != null:
		var to := lock.global_position - global_position
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-7.0 * delta))
		_apply_camera_rotation()


func _physics_process(delta: float) -> void:
	_hold_lock(delta)
	if Transit.moving(self):  # crossing to a boat or a deck: transit.gd carries you
		_update_camera_from_sticks(delta)
		velocity = Vector3.ZERO
		return
	_spring_arm.collision_mask = Reach.WORLD if _boat != null else Reach.SOLID  # (at the helm the long arm would lie on your own rail and masts)
	collision_mask = Reach.DOOR | 9 if _boat != null else (Reach.DOOR | 9 | Naval.OWN_DECK) if Naval.fight.get("mine", false) else Reach.DOOR | 13  # (2026-12-17) aboard your boat, other ships' hulls (layer 3, value 4) never shove you: your boat sails through a merchant and everything went out of place
	reload_left = maxf(reload_left - delta, 0.0)
	_show_held()
	_update_camera_from_sticks(delta)
	_shake_left = maxf(_shake_left - delta, 0.0)
	var cam: Camera3D = _pivot.get_node("SpringArm3D/Camera3D")
	gunplay.tick(delta)
	cam.fov = float(Settings.FOVS[Settings.values.fov]) * gunplay.fov_mult()
	cam.h_offset = (0.7 if held().get("kind") in ["gun", "thrown"] else 0.0) + randf_range(-1.0, 1.0) * _shake_left * 0.4  # a pistol looks over your shoulder: your head isn't on the dot
	cam.v_offset = randf_range(-1.0, 1.0) * _shake_left * 0.4
	if _boat and not at_helm and not _boat.deck.gun_near(position).is_empty():  # laying a gun: up and over, to see the arc
		cam.h_offset += 1.6
		cam.v_offset += 1.8
	_update_indoors(delta)
	if _boat:
		if not at_helm and climb.mast(delta, true):
			_boat.deck.show_arc({})
			return
		if not at_helm:
			_on_deck(delta)
		else:
			_show_aim()
			if _rig:
				_rig.move(Vector3.ZERO, _model.global_rotation.y)
				_rig.manner("", "", 1.0 - stamina / STAMINA_MAX, World.wind * 0.7)  # (a crouch or a guard from before stayed in the body: a hunched helmsman, 2026-12-27)
				_rig.stance("")
				_rig.strafe(false)
				_rig.loop("Unarmed_Idle")  # stands at the wheel, both hands on it
				_rig.hands(_boat.wheel_hands())
			if Input.is_action_just_pressed("attack"):
				order_broadside()
			elif Input.is_action_just_pressed("jump"):
				leave_helm()
		return  # the boat moves us; boat.gd reads the movement keys (only while you steer)

	if not global_position.is_finite() or not velocity.is_finite():  # (never seen on you: it would blank the screen with no death screen)
		push_warning("the player became not-a-number: position %s, velocity %s" % [global_position, velocity])
		global_position = global_position if global_position.is_finite() else respawn_point
		velocity = Vector3.ZERO
	if SaveGame.dying:
		velocity = Vector3(0, velocity.y, 0)
		if not is_on_floor():
			velocity += get_gravity() * gravity_scale * delta
		move_and_slide()
		return  # dead: no control until the save loads
	if grabbed_by or knocked_down_left > 0.0:
		climb.stop()
		_held(delta)
		return
	if global_position.y < -65.0:  # a hole in the ground: back up through it, right there
		push_warning("the player fell through the world at %s" % global_position)
		global_position.y = maxf(_ground_above(), WATER_LEVEL - 1.0) + 0.5
		velocity = Vector3.ZERO
		return
	if _scramble != Vector3.INF:
		_scrambling(delta)
		return
	if land_gun.tick():
		cam.h_offset += 1.6
		cam.v_offset += 1.8
		return
	if climb.mast(delta, false) or climb.tick(delta):
		return  # up a mast or on a wall: climbing.gd moves you
	# (well above the water on firm ground there is nothing new to learn until you have gone two metres)
	if not is_on_floor() or absf(global_position.y - _dry_at.y) > 0.5 or global_position.distance_squared_to(_dry_at) > 4.0:
		_surface_was = water_surface(global_position)
		_dry_at = global_position if is_on_floor() and global_position.y > _surface_was + 2.5 else Vector3.INF
	var surface := _surface_was
	var in_water := global_position.y < surface - 0.2  # feet under the surface
	_kick_left = maxf(_kick_left - delta, 0.0)
	var was_swimming := swimming
	swimming = _kick_left <= 0.0 and global_position.y < surface - (SWIM_DEPTH - 0.2 if swimming else SWIM_DEPTH)  # (a little hysteresis)
	if swimming and not was_swimming and not DisplayServer.get_name() == "headless":  # into the water: droplets and a ring of ripple
		load("res://src/view/splash.gd").burst(get_tree(), Vector3(global_position.x, surface, global_position.z), clampf(_fall / 9.0 + 0.25, 0.25, 1.2))
	_punch_cooldown_left = maxf(_punch_cooldown_left - delta, 0.0)
	_combo_window_left = maxf(_combo_window_left - delta, 0.0)
	_attack_recent_left = maxf(_attack_recent_left - delta, 0.0)
	_stamina_pause_left = maxf(_stamina_pause_left - delta, 0.0)
	tired_left = maxf(tired_left - delta, 0.0)
	shockwave_cooldown_left = maxf(shockwave_cooldown_left - delta, 0.0)
	stunned_left = maxf(stunned_left - delta, 0.0)
	_ledge_left = LEDGE if is_on_floor() and velocity.y <= 0.1 else maxf(_ledge_left - delta, 0.0)
	for wish: String in _wishes:
		_wishes[wish] = maxf(_wishes[wish] - delta, 0.0)
	fight.tick(delta)
	if Input.is_action_pressed("sprint") and Input.is_action_just_pressed("crouch") and is_on_floor() and not swimming and not stealth.crouched and not evade.active() and Vector2(velocity.x, velocity.z).length() > walk_speed + 0.5:
		evade.slide()
	stealth.tick(delta)
	_update_guard(delta)
	if _heavy_left > 0.0:
		_heavy_left -= delta
		if _heavy_left <= 0.0:
			_finish_heavy()
	if _blow_left > 0.0:
		_blow_left -= delta
		if _blow_left <= 0.0:
			_land_blow()

	# Move relative to where the camera is looking (not relative to the player).
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)

	# Gravity and jumping. In water you can always kick up, so you can climb back onto land.
	_tire_and_breathe(delta, surface)
	diving = swimming and Input.is_action_pressed("dive") and stamina > 0.0
	if diving:
		velocity.y = -DIVE_SPEED
	elif swimming:  # float: pulled to chest depth (worn out: you slip under), no gravity
		velocity.y = clampf((surface - SWIM_DEPTH - (0.9 if stamina <= 0.0 else 0.0) - global_position.y) * 5.0, -3.0, 3.0)
	elif not is_on_floor():
		velocity += get_gravity() * gravity_scale * (FALL_PULL if velocity.y < 0.0 else 1.0) * delta
		if _leapt and velocity.y > jump_velocity * 0.45 and not Input.is_action_pressed("jump"):
			velocity.y = move_toward(velocity.y, jump_velocity * 0.45, SHORT_HOP * delta)  # let go early = a short hop
	if stunned_left > 0.0:
		direction = Vector3.ZERO  # guard broken: you can't do anything for a moment
	elif not blocking:
		if _pressed("jump", is_on_floor() or in_water or _ledge_left > 0.0):
			_ledge_left = 0.0
			_leapt = true
			velocity.y = jump_velocity
			if swimming and global_position.y < surface - SWIM_DEPTH - 0.6:
				velocity.y = DIVE_SPEED * 1.5  # under water: a stroke up toward the light
			elif swimming:
				_kick_left = 0.45  # a kick up out of the water (onto a shore or a ledge)
				swimming = false
	if load_ != null and (not is_instance_valid(load_) or swimming or stunned_left > 0.0 or knocked_down_left > 0.0):
		Errands.load_dropped()
	if stunned_left <= 0.0 and not blocking and not swimming and stealth.carrying == null and load_ == null:  # no fighting while you swim, or with somebody over your shoulder
		if (stealth.crouched or not is_on_floor()) and Input.is_action_just_pressed("attack") and stealth.takedown():
			_wishes.attack = 0.0  # (never erase it: every step after broke off here, and you stood still for good, 2026-12-29)
			_punch_cooldown_left = 0.8
		elif _pressed("attack", (reload_left if held().get("kind") in ["gun", "thrown"] else _punch_cooldown_left) <= 0.0 and not evade.committed()):
			evade.stop()  # (late in a roll: out of it, into a blow)
			if held().get("kind") == "gun":
				_try_shoot(held())
			elif held().get("kind") == "thrown":
				gunplay.throw()
			else:
				_try_punch(direction)
		if held().get("kind") == "gun" and Input.is_action_just_pressed("aim"):
			_wishes.dodge = 0.0  # (the right button takes aim; Ctrl still dodges while you hold it)
		elif _pressed("dodge", evade.can()):
			evade.start(direction)
		if Input.is_action_just_pressed("special"):
			_try_shockwave()
		if Input.is_action_just_pressed("heavy"):
			_try_heavy(direction)
		for i in 2:
			if Input.is_action_just_pressed("ability_%d" % (i + 1)):
				if i == 0 and gunplay.aiming:
					continue  # (the left trigger is taking aim)
				if stealth.crouched:  # (down low there is nothing to kick: a stone to throw, a whistle)
					stealth.tricks.whistle() if i == 1 else stealth.tricks.stone()
				else:
					fight.use_ability(i)

	evade.tick(delta, direction)
	if evade.active():
		var moving := evade.velocity()
		velocity.x = moving.x
		velocity.z = moving.z
	elif _blow_left > 0.0 and _blow_step != Vector3.ZERO and not swimming:  # stepping into a blow
		velocity.x = _blow_step.x
		velocity.z = _blow_step.z
	elif _lunge_left > 0.0:  # a lunge: dash ahead, cut the first one you reach
		_lunge_left -= delta
		var ahead := -_model.global_basis.z
		velocity.x = ahead.x * float(_lunge.speed)
		velocity.z = ahead.z * float(_lunge.speed)
		technique = _lunge
		_things_too = _lunge_left <= 0.0  # (the point goes into what stops you, once)
		var struck := swing(blade_damage() * float(_lunge.damage), 1.9 + float(_lunge.get("reach", 0.0)), 0.5, float(_lunge.knockback), true, "blades", "")
		technique = {}
		_things_too = true
		if struck:
			_lunge_left = 0.0
		if _lunge_left <= 0.0:  # (a dash ends where it ends: no sliding on)
			velocity.x = 0.0
			velocity.z = 0.0
	else:
		var sprint := Input.is_action_pressed("sprint")
		var slope_factor := 1.0
		if is_on_floor() and not swimming and direction.length_squared() > 0.01:  # steep ground: slower up, no sprinting up it
			var n := get_floor_normal()
			slope_factor = Slope.factor(n, direction)
			sprint = sprint and Slope.can_sprint(n, direction)
		var speed: float = (sprint_speed if sprint and stealth.carrying == null and load_ == null else walk_speed * (0.72 if load_ != null else 1.0)) * slope_factor * stealth.speed_mult()
		if swimming:
			speed = swim_sprint_speed if Input.is_action_pressed("sprint") and stamina > 0.0 else swim_speed
		elif in_water:
			speed *= water_speed_factor
		if gunplay.aiming:
			speed *= 0.45
		if blocking or _heavy_left > 0.0 or _blow_left > 0.0:
			speed *= _block.move_factor
		var grip := acceleration * (1.0 if is_on_floor() or swimming else AIR_GRIP)  # (in the air you keep your way: you can lean, not turn on a coin)
		if swimming:
			grip = SWIM_ACCEL  # the water holds you back: you glide, and a stroke takes a moment to get going
		elif in_water:
			grip = acceleration * lerpf(1.0, 0.35, clampf((surface - global_position.y) / SWIM_DEPTH, 0.0, 1.0))
		# Along the way you go, not each axis by itself: that made the first step askew, and with a wall at your back it
		# went into the wall and held you there.
		var along := Vector2(velocity.x, velocity.z).move_toward(Vector2(direction.x, direction.z) * speed, grip * delta)
		velocity.x = along.x
		velocity.z = along.y

	if lock != null and not swimming and not Input.is_action_pressed("sprint") and not evade.active():
		_face(lock.global_position - global_position, turn_speed * delta)  # eyes on them: you step round and back
	elif direction.length_squared() > 0.01 and not gunplay.aiming and not evade.active():
		_face(direction, turn_speed * delta)
	var carried := Vector2.ZERO
	if swimming or in_water:  # rivers and currents carry a swimmer; wading in a river pushes you too (waist deep = most)
		carried = water_flow(global_position) * (1.0 if swimming else clampf((surface - global_position.y) / SWIM_DEPTH, 0.0, 1.0) * 0.35)
		if not swimming and is_on_floor():
			var surf := surf_on(global_position, surface - global_position.y)
			carried += Vector2(surf.x, surf.y)
			if surf.z > 0.0 and not evade.active():  # a breaker takes your legs away
				knock_down()
				velocity += Vector3(surf.x, 1.0, surf.y) * 1.6
				load("res://src/view/splash.gd").burst(get_tree(), Vector3(global_position.x, surface, global_position.z), 0.5)
		if swimming and global_position.y + HEAD < surface - 0.3:  # under the water, slow eddies turn you about
			var t := Time.get_ticks_msec() / 1000.0
			carried += Vector2(sin(global_position.z * 0.21 + t * 0.31), cos(global_position.x * 0.17 - t * 0.27)) * 0.45
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.get("terrain") and gen.terrain.has_method("fall_push"):  # under a waterfall: pressed down and thrown out
		var fp: Vector3 = gen.terrain.fall_push(global_position)
		if fp != Vector3.ZERO:
			carried += Vector2(fp.x, fp.z)
			velocity.y += fp.y * (0.6 if swimming else delta * 3.0)
	if carried != Vector2.ZERO:
		velocity.x += carried.x
		velocity.z += carried.y
	if not _cliff(delta):
		move_and_slide()
	if carried != Vector2.ZERO:
		velocity.x -= carried.x
		velocity.z -= carried.y
	_animate(delta)


## Too steep to stand on = you slide down it. Moved along the ground's own shape, not by the physics: pressed into a
## crease of a cliff the engine can't move the body at all, not even with a jump (developer, 2026-12-07: stuck for ever).
## And if you still go nowhere in mid-"fall" (a narrow gully, a rock against a face), you are set on the nearest footing.
const SLIDE_SPEED := 7.0
const HANG_AFTER := 0.6  ## seconds in the air going less than HANG_MOVE metres
const HANG_MOVE := 0.5
var _hang_time := 0.0
var _hang_from := Vector3.ZERO


var _dry_at := Vector3.INF
var _surface_was := -0.4


func _cliff(delta: float) -> bool:
	if is_on_floor() or swimming or global_position.distance_to(_hang_from) > HANG_MOVE:
		_hang_from = global_position
		_hang_time = 0.0
		if is_on_floor() or swimming:
			return false
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.terrain == null or gen.terrain.terrain == null:
		return false
	var ground: RefCounted = gen.terrain.terrain
	var at := Vector2(global_position.x, global_position.z)
	var h: float = ground.height(at.x, at.y)
	if global_position.y > h + 1.5 or global_position.y < h - 1.0:
		return false  # in the air above it, or under a roof of it
	_hang_time += delta
	if _hang_time > HANG_AFTER:
		_find_footing(ground, at)
		return true
	var rise := _rise(ground, at)
	if velocity.y > 0.0 or rise.length() <= tan(floor_max_angle):
		return false
	var down := -rise.normalized()
	var go := Vector3(down.x, 0.0, down.y) * SLIDE_SPEED * delta
	var wall := _in_the_way(go)
	if wall != Vector3.ZERO:  # a wall or a rock on the slope: along it
		go = go.slide(wall)
		if _in_the_way(go) != Vector3.ZERO:
			go = Vector3.ZERO
	at += Vector2(go.x, go.z)
	global_position = Vector3(at.x, ground.height(at.x, at.y) + 0.1, at.y)
	velocity = Vector3(down.x * SLIDE_SPEED, 0.0, down.y * SLIDE_SPEED)
	return true


## Something solid (not the ground itself) right ahead: the way it faces, flat (ZERO = free).
func _in_the_way(go: Vector3) -> Vector3:
	if go.length() < 0.001:
		return Vector3.ZERO
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.1, global_position + Vector3.UP * 1.1 + go + go.normalized() * 0.4, 1 | 128))
	if hit.is_empty() or str(hit.collider.name).begins_with("Chunk_"):
		return Vector3.ZERO
	return Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()


func _rise(ground: RefCounted, at: Vector2) -> Vector2:
	return Vector2(ground.height(at.x + 0.5, at.y) - ground.height(at.x - 0.5, at.y), ground.height(at.x, at.y + 0.5) - ground.height(at.x, at.y - 0.5))


## The nearest spot you can stand on that isn't up the mountain (water counts: you swim).
func _find_footing(ground: RefCounted, from: Vector2) -> void:
	var best := from
	var lowest := INF
	var radii: Array = range(1, 31) + range(34, 151, 4)  # (a steep pit or crease can be wider than 30 m)
	for r: int in radii:
		for k in 16:
			var p := from + Vector2.from_angle(k * TAU / 16.0) * float(r)
			var h: float = ground.height(p.x, p.y)
			if h < lowest:
				lowest = h
				best = p
			if h < global_position.y + 0.5 and _rise(ground, p).length() < tan(floor_max_angle) * 0.8:
				best = p
				lowest = -INF  # found: stop at this ring
				break
		if lowest == -INF:
			break
	_scramble = Vector3(best.x, 0.0, best.y)
	velocity = Vector3.ZERO
	_hang_time = 0.0
	_hang_from = global_position


var _scramble := Vector3.INF  ## hands and feet, over the ground itself, to the next place you can stand on (ADR-023: you were put there)
const SCRAMBLE := 3.2


func _scrambling(delta: float) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var way := Vector3(_scramble.x - global_position.x, 0.0, _scramble.z - global_position.z)
	if gen == null or way.length() < 0.15 or swimming or Input.is_action_just_pressed("jump"):
		_scramble = Vector3.INF
		return
	var step := way.normalized() * minf(SCRAMBLE * delta, way.length())
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:  # round whatever stands there
		if _in_the_way(step.rotated(Vector3.UP, turn)) == Vector3.ZERO:
			step = step.rotated(Vector3.UP, turn)
			break
	var at := global_position + step
	var h: float = gen.terrain.terrain.height(at.x, at.z)
	var rise := h + 0.12 - global_position.y
	if absf(rise) > step.length() * 2.0:  # (steep: slower along, hand over hand)
		at = global_position + step * 0.35
		h = gen.terrain.terrain.height(at.x, at.z)
	global_position = Vector3(at.x, move_toward(global_position.y, h + 0.12, maxf(SCRAMBLE * 1.6 * delta, absf(h + 0.12 - global_position.y) * 0.35)), at.z)
	velocity = Vector3.ZERO
	_face(way, 1.0 - exp(-8.0 * delta))
	if _rig:
		_rig.move(step / maxf(delta, 0.001), _model.global_rotation.y)
		_rig.stance("")
		_rig.loop("climb_wall" if absf(rise) > step.length() * 1.2 else "Crouch_Idle")
	if way.length() < 0.2:
		_scramble = Vector3.INF
		_hang_from = global_position


func _ground_above() -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return gen.terrain.terrain.height(global_position.x, global_position.z) if gen and gen.get("terrain") and gen.terrain.terrain else respawn_point.y


## Stamina goes while you swim (faster on a crawl or a dive) and comes back on your feet; breath goes while your
## head is under (a dive, or worn out and slipping under) and comes back in a few seconds of air; none left = you drown.
func _tire_and_breathe(delta: float, surface: float) -> void:
	if swimming:
		var use: String = "dive" if diving else ("float" if Vector2(velocity.x, velocity.z).length() < 0.5 else ("crawl" if Input.is_action_pressed("sprint") else "swim"))
		stamina = maxf(stamina - float(STAMINA_USE[use]) * delta, 0.0)
	elif (is_on_floor() or _boat) and _stamina_pause_left <= 0.0:
		stamina = minf(stamina + STAMINA_BACK * delta, STAMINA_MAX)
	if global_position.y + HEAD < surface:
		breath = maxf(breath - delta / BREATH_SECONDS, 0.0)
	else:
		breath = minf(breath + delta / BREATH_BACK, 1.0)
	if breath > 0.0 or god or SaveGame.dying:
		_drown_hurt = 0.0
		return
	_drown_hurt += DROWN_DAMAGE * delta
	if _drown_hurt >= 1.0:
		var hurt := floori(_drown_hurt)
		_drown_hurt -= hurt
		health.invulnerable = false
		health.take_damage(hurt)
		get_tree().call_group("hud", "flash", Color(0.05, 0.2, 0.6, 0.3))
		if health.current == 0:
			SaveGame.say(tr("You drowned."))
			_die()


## How the water carries you here (m/s): a river's or lake's own movement, else the sea's current, plus the to-and-fro
## of the waves (a big sea throws you about) and the push of the simulated water near you (a passing ship's wake).
static func water_flow(at: Vector3) -> Vector2:
	var tree := Engine.get_main_loop() as SceneTree
	var world: Node = tree.root.get_node_or_null("World") if tree else null
	var gen := _world_gen()
	var flat := Vector2(at.x, at.z)
	var push := -WaterSim.slope_at(at) * 9.81 * 0.36  # water runs down the slope of a ripple or wake
	if gen and gen.get("terrain") and gen.terrain.terrain:
		var wind: Vector2 = world.wind_at(flat) if world else Vector2.ZERO
		var f: Vector2 = gen.terrain.terrain.flow_at(at.x, at.z, wind)
		if f != Vector2.ZERO or gen.terrain.terrain.water_at(at.x, at.z) > WATER_LEVEL + 0.01:
			return f + push
	var sea: Vector2 = world.current_at(flat) if world else Vector2.ZERO
	var run := WaterSim.run_at(at)  # over a shallow floor: the surf running in, and the drag back out
	return sea + Waves.orbital(at.x, at.z, sea_depth(at)) * 0.55 + Vector2(run.x, run.z) * 0.8 + push  # (2026-12-26: a swimmer holds against part of it)


const KNOCKS := 5.5  ## depth (m) x speed squared of the water that takes people off their feet (0.7 m deep at 2.8 m/s)


## What running surf does to somebody who stands in it `deep` metres: x and y = how it shoves them (m/s), z = 1: off their feet.
static func surf_on(at: Vector3, deep: float) -> Vector3:
	var run := WaterSim.run_at(at)
	if run.y < 0.08 or deep < 0.08:
		return Vector3.ZERO
	var flow := Vector2(run.x, run.z)
	var fast := flow.length()
	var hold := maxf(fast * clampf(deep / 0.8, 0.0, 1.0) - 0.25, 0.0) * 0.6  # (your feet hold against a little of it)
	return Vector3(flow.x / maxf(fast, 0.01) * hold, flow.y / maxf(fast, 0.01) * hold, 1.0 if clampf(deep, 0.0, 1.2) * fast * fast > KNOCKS else 0.0)


## The water's surface here: the sea (with its swell, as deep water lets it stand), or a generated island's lake or
## river (Terrain.water_at), plus the simulated ripples near you. Characters, bodies and floating things use it too.
static func water_surface(at: Vector3) -> float:
	var gen := _world_gen()
	var level := WATER_LEVEL
	if gen and gen.get("terrain") and gen.terrain.terrain:
		level = gen.terrain.terrain.water_at(at.x, at.z)
	if level == WATER_LEVEL:  # the open sea heaves: a swimmer rides the same swell the water shader draws (and the ships ride)
		level += Waves.surface_at(at.x, at.z, sea_depth(at) if at.y < WATER_LEVEL + 4.0 else 60.0)
	return level + WaterSim.height_at(at)


static var _gen_seen: Node = null


## The generated world (looked up once, not every call: the water questions are asked thousands of times a second).
static func _world_gen() -> Node:
	if _gen_seen == null or not is_instance_valid(_gen_seen) or not _gen_seen.is_inside_tree():
		var tree := Engine.get_main_loop() as SceneTree
		_gen_seen = tree.get_first_node_in_group("world_gen") if tree else null
	return _gen_seen


## How deep the sea is under `at` (for the waves: they rear up over a shelf, lie down on a beach). 60 = open sea.
static func sea_depth(at: Vector3) -> float:
	var gen := _world_gen()
	if gen and gen.get("terrain") and gen.terrain.terrain:
		return clampf(WATER_LEVEL - gen.terrain.terrain.height_fast(at.x, at.z), 0.0, 60.0)
	return 60.0

var _grounded := true
var _fall := 0.0  ## how fast you were coming down last frame
var _breathless := 0.0  ## 0..1, from running and fighting


## Pose + footsteps from what the body is doing (looks only).
var _leapt := false  ## in the air because you jumped
var _air := 0.0  ## seconds off the ground


func _animate(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if not _rig:
		return
	_model.position.y = move_toward(_model.position.y, SWIM_LIFT if swimming else 0.0, delta * 3.0)
	_rig.hands()
	_rig.strafe((lock != null and not Input.is_action_pressed("sprint") or gunplay.aiming) and not swimming)
	_rig.move(velocity, _model.global_rotation.y, swimming or (not is_on_floor() and (_leapt or _air > 0.18)))
	var kind := str(held().get("kind", ""))
	var tense := _attack_recent_left > 0.0 or blocking or not get_tree().get_nodes_in_group("enemy").is_empty()
	_breathless = clampf(_breathless + ((0.22 if speed > walk_speed + 1.0 else -0.12) + (0.5 if _attack_recent_left > 0.0 else 0.0)) * delta, 0.0, 1.0)
	_rig.manner("crouch_walk" if stealth.crouched else "", ("gun" if kind == "gun" else ("blade" if kind == "weapon" else "fists")) if tense else ("gun" if kind == "gun" else ""), maxf(_breathless, 1.0 - stamina / STAMINA_MAX), World.wind * (0.0 if indoors else 0.7))
	_rig.stance(("Blocking" if kind == "weapon" else "Guard") if blocking and not swimming else ("walk_carry" if stealth.carrying or load_ != null else ("rifle_idle" if held().get("long", false) and not swimming else ("pistol_idle_aim" if gunplay.aiming else ""))))
	if swimming:
		_rig.loop("Swim_Fwd" if speed > 0.5 else "Swim_Idle")
	elif not is_on_floor() and (_leapt or _air > 0.18):  # (a blow that lifts you a hand's breadth is no jump)
		_rig.loop("Jump_Idle")  # (the whole leap is worked out from how you move: Motion.cs Weight)
	else:
		if not _grounded and _fall > 9.0:
			Happenings.tell("fall", global_position)
		if not _grounded and _fall > 11.0 and speed < 1.5:  # (a jump's landing is in the knees: Motion.cs Weight; this is a real drop)
			_rig.once("Jump_Land", 0.7)
		_rig.loop("Crouch_Idle" if stealth.crouched and speed < 0.25 else "Unarmed_Idle")  # (standing, walking, running: the body does it from how you really move)
	if not _grounded and is_on_floor() and _fall > 12.0 and _boat == null:
		_landed(_fall)
	_grounded = is_on_floor() or swimming
	_leapt = _leapt and not (_grounded and velocity.y <= 0.0)
	_air = 0.0 if _grounded else _air + delta
	_fall = 0.0 if _grounded else maxf(-velocity.y, 0.0)

## A real drop hurts, and a great one kills (law 11, 12: as it does everybody else, mortal.gd). Rolling out of it takes half.
func _landed(speed: float) -> void:
	var g := 9.8 * gravity_scale * FALL_PULL
	var metres := minf(speed * speed / (2.0 * g), 0.5 * g * _air * _air + 1.0)
	var harm: float = preload("res://src/sim/mercy.gd").fall(metres, evade.kind == "roll")
	if harm <= 0.0 or god or SaveGame.dying or metres > 60.0:
		return
	health.current = maxi(health.current - maxi(int(ceil(harm * health.maximum)), 1), 0)
	_shake_left = 0.3
	get_tree().call_group("hud", "flash", Color(0.8, 0.05, 0.05, 0.35))
	if health.current == 0:
		SaveGame.say(tr("You fell to your death."))
		_die()


## Turn the visible model toward a direction (model faces -Z). weight 1.0 = snap.
func _face(direction: Vector3, weight: float) -> void:
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-direction.x, -direction.z), weight)


## Fighting costs stamina, and it only starts coming back after a short pause.
func spend_stamina(amount: float) -> void:
	stamina = maxf(stamina - amount, 0.0)
	_stamina_pause_left = STAMINA_PAUSE


## 3-hit combo (data/abilities/combo.json). Each hit opens a short window for the next.
func _try_punch(direction: Vector3) -> void:
	if _punch_cooldown_left > 0.0:
		return
	var how := Combat.family(held())
	if stamina < STAMINA_ATTACK * float(how.tire):
		tired_left = 0.4
		return
	spend_stamina(STAMINA_ATTACK * float(how.tire))
	var step := combo_step if _combo_window_left > 0.0 else 0
	var hit: Dictionary = _combo[step].duplicate()
	var blade := held()  # a weapon reaches further, and swings quicker or slower
	hit.reach = float(hit.reach) + float(blade.get("reach", 0.0))
	hit.recovery = float(hit.recovery) * float(blade.get("swing", 1.0))
	hit.arc_dot = minf(float(hit.arc_dot), float(how.arc)) if float(how.arc) < 0.5 else float(how.arc)
	if step == 2:
		hit.last = float(how.last)
		hit.reel = float(how.reel)
	combo_step = (step + 1) % _combo.size()
	_combo_window_left = float(hit.window) + BLOW_WIND
	_punch_cooldown_left = float(hit.recovery) + BLOW_WIND
	_aim(direction, float(hit.reach))
	hit.step = step
	_blow = hit
	_blow_left = BLOW_WIND
	_attack_recent_left = 0.6
	_step_in(float(hit.reach), BLOW_WIND)
	var kind := "fists" if blade.get("kind") != "weapon" else (str(blade.get("look", "")) if str(blade.get("look", "")) in BLOWS else "blade")
	if _rig:
		_rig.blow(str(BLOWS[kind][step]), BLOW_WIND, 0.30 if step < 2 else 0.5)
	if kind != "fists":
		preload("res://src/view/swing_trail.gd").run(_model.find_child("Held", true, false), BLOW_WIND + 0.16)
	Sfx.play(self, "swing")


## The blow you began a moment ago lands (2026-12-26: it used to hurt the moment you pressed, before the arm had moved).
var _blow := {}
var technique := {}  ## what the blow being struck does besides (reel, leech: ADR-010)
var _blow_left := 0.0
var _blow_step := Vector3.ZERO


func _land_blow() -> void:
	var step := int(_blow.step)
	_blow_step = Vector3.ZERO
	velocity.x *= 0.3
	velocity.z *= 0.3
	technique = {"reel": _blow.reel} if float(_blow.get("reel", 0.0)) > 0.0 else {}
	var landed := swing((float(_blow.damage) + Errands.weapon_bonus()) * float(_blow.get("last", 1.0)), float(_blow.reach), float(_blow.arc_dot), float(_blow.knockback), _blow.get("guard_break", false), fight.style(), "")
	technique = {}
	if landed:
		_hit_stop(0.12 if step == 2 else 0.06)
		_shake_left = 0.25 if step == 2 else 0.1


## Somebody hostile stands just out of reach in front of you: you step in to them while the blow comes down, and stop there.
func _step_in(reach: float, seconds: float) -> void:
	_blow_step = Vector3.ZERO
	var forward := fighting_way()
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):
		var to := e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if e.out_of_it() or d > reach + STEP_IN or d < 1.25 or forward.dot(to / maxf(d, 0.01)) < 0.55:
			continue
		var need := maxf(d - minf(reach * 0.85, 1.5), 0.0)
		if need > 0.05:
			_blow_step = to.normalized() * minf(need / seconds, 13.0)
		return


## Which way your body points: people who fight you look for your back.
func fighting_way() -> Vector3:
	return -_model.global_basis.z


## Turn the blow where you're steering; not steering = aim assist, the nearest hostile close enough to hit.
func _aim(direction: Vector3, reach: float) -> void:
	if lock != null:
		_face(lock.global_position - global_position, 1.0)
		return
	if direction.length_squared() > 0.01:
		var best := 0.72  # (steering roughly at somebody hostile = at them)
		for e: Node3D in get_tree().get_nodes_in_group("enemy"):
			var to := e.global_position - global_position
			to.y = 0.0
			if not e.out_of_it() and to.length() < reach + STEP_IN and direction.normalized().dot(to.normalized()) > best:
				best = direction.normalized().dot(to.normalized())
				direction = to
		_face(direction, 1.0)
		return
	var near: Node3D = null
	var near_d := reach * 1.6
	for e: Node3D in get_tree().get_nodes_in_group("enemy"):
		var d := Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length()
		if d < near_d and not e.out_of_it():
			near = e
			near_d = d
	if near:
		_face(near.global_position - global_position, 1.0)


## Your blade's own cut: the first hit of the combo plus the weapon (the abilities scale from it).
func blade_damage() -> float:
	return float(_combo[0].damage) + Errands.weapon_bonus()


const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
var _things_too := true  ## this blow also strikes barrels, doors, trees (not each moment of a lunge)


## One blow at everyone within `reach` in front of you (arc_dot -1 = all round). `style` is the mastery it
## trains and is paid by. True if it landed on anyone (a parry is not a landing).
func swing(damage: float, reach: float, arc_dot: float, knockback: float, guard_break: bool, style: String, anim: String, seconds: float = 0.5, heavy: bool = false) -> bool:
	if _attack_recent_left <= 0.0 and held().get("kind") == "weapon":  # steel out of nowhere: people near you see it
		preload("res://src/view/people/attention.gd").alarm(get_tree(), "blade", global_position, 7.0, self)
	_attack_recent_left = 0.6
	var forward := -_model.global_basis.z
	var total := damage * Progression.damage_mult(stats) * fight.damage_mult(style)
	var countering := evade.counter_left > 0.0  # out of a perfect dodge: harder, and through a guard
	if countering:
		total *= float(Evade.cfg().counter_damage)
		guard_break = true
	var landed := false
	var walled := false  # somebody was within reach, with something solid between
	var how := Combat.family(held()) if style == "blades" else Combat.family({})
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):  # you can hit anyone; they'll remember
		var to_npc := npc.global_position - global_position
		to_npc.y = 0.0
		if to_npc.length() <= reach and (arc_dot <= -1.0 or forward.dot(to_npc.normalized()) >= arc_dot) and not npc.knocked_out:
			if not Reach.hand(self, global_position, npc.global_position, [self] + ([_boat] if _boat else [])):
				walled = true
				continue
			fight.last_style = style  # (set before the blow: a fight won teaches this style)
			var hurts := total
			if float(how.back) > 1.0 and -npc.global_basis.z.dot(to_npc.normalized()) > 0.45:  # from behind
				hurts *= float(how.back)
			if npc.has_method("strain_guard"):
				hurts += npc.strain_guard(hurts, float(how.guard), float(how.pierce))
			if npc.take_hit(int(round(hurts)), global_position, knockback, "player", guard_break):
				if technique.has("reel"):
					npc._stagger_left = maxf(npc._stagger_left, float(technique.reel))
				if technique.has("leech"):  # (a master's; nobody else closes a wound by striking somebody: it gives them breath)
					if Combat.master(power()):
						health.current = mini(health.current + int(technique.leech), health.maximum)
					stamina = minf(stamina + float(technique.leech) * 1.5, STAMINA_MAX)
				Happenings.tell("blow", npc.global_position, npc.real_name, false, [npc])
				fight.landed(style, heavy)
				landed = true
				if countering:
					evade.counter_left = 0.0
	if not landed and _boat == null and arc_dot > -1.0 and (walled or _things_too):  # the blow goes into whatever stands there (ADR-023, law 5)
		var j: Array = Force.Strength.blow(str(held().get("family", "fists")) if style == "blades" else "fists", power(), heavy)
		if Force.strike(self, reach + 0.35, forward, float(j[0]) * Progression.damage_mult(stats), str(j[1]), "player"):
			_shake_left = maxf(_shake_left, 0.05)
	if anim != "":
		if _rig:
			_rig.once(anim, seconds)
		if held().get("kind") == "weapon":  # (2026-12-16) the blade's streak of light
			preload("res://src/view/swing_trail.gd").run(_model.find_child("Held", true, false), seconds * 0.7)
		Sfx.play(self, "swing")  # the swing; whoever gets hit plays the impact
	return landed


## Heavy blow: slow to start, breaks guards, can't be parried. With a pistol: the butt of it.
func _try_heavy(direction: Vector3) -> void:
	var cfg: Dictionary = Combat.cfg().heavy
	if _punch_cooldown_left > 0.0:
		return
	if stamina < float(cfg.stamina):
		tired_left = 0.4
		return
	spend_stamina(float(cfg.stamina))
	_heavy_left = float(cfg.windup)
	_punch_cooldown_left = float(cfg.windup) + float(cfg.recovery)
	_attack_recent_left = float(cfg.windup) + 0.2
	combo_step = 0
	_aim(direction, float(cfg.reach))
	if _rig:
		_rig.blow("two_handed_overhead_slam" if held().get("kind") == "weapon" else "kick_roundhouse", float(cfg.windup), float(cfg.recovery))
	if held().get("kind") == "weapon":
		preload("res://src/view/swing_trail.gd").run(_model.find_child("Held", true, false), float(cfg.windup) + 0.15)


func _finish_heavy() -> void:
	var cfg: Dictionary = Combat.cfg().heavy
	var blade := held()
	Sfx.play(self, "swing_heavy")
	if swing(float(cfg.damage) + Errands.weapon_bonus(), float(cfg.reach) + float(blade.get("reach", 0.0)), float(cfg.arc_dot), float(cfg.knockback), true, fight.style(), "", 0.5, true):
		_hit_stop(0.14)
		_shake_left = 0.3


func start_lunge(p: Dictionary) -> void:
	_lunge = p
	_lunge_left = float(p.seconds)
	_attack_recent_left = 0.6
	if _rig:
		_rig.once("Sword_Attack", float(p.seconds) + 0.3)
	Sfx.play(self, "swing_heavy")


## An enemy turned your blow aside: you reel.
func thrown_off(seconds: float) -> void:
	stunned_left = maxf(stunned_left, seconds)
	combo_step = 0
	_combo_window_left = 0.0
	_heavy_left = 0.0
	_blow_left = 0.0
	_lunge_left = 0.0
	_shake_left = 0.2
	if _rig:
		_rig.once("Hit_B", seconds)


const MASTER := 4  ## data/combat.json ranks
var _told_master := 0


## Special power (data/abilities/shockwave.json): hits everyone around you, breaks guards.
func _try_shockwave() -> void:
	if shockwave_cooldown_left > 0.0:
		return
	if Combat.rank_index(own_power()) < MASTER:  # (ADR-023: only the strength of masters and legends goes beyond nature)
		tired_left = 0.4
		if Time.get_ticks_msec() > _told_master:
			_told_master = Time.get_ticks_msec() + 60000
			SaveGame.say(tr("Only a Master's strength can do that."))
		return
	shockwave_cooldown_left = _shockwave.cooldown
	fight.last_style = ""
	_attack_recent_left = 0.6
	var landed := false
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):
		var to_npc := npc.global_position - global_position
		to_npc.y = 0.0
		if to_npc.length() <= _shockwave.radius and not npc.knocked_out and Reach.hand(self, global_position, npc.global_position, [self]):
			npc.take_hit(int(_shockwave.damage), global_position, _shockwave.knockback, "player", true)
			landed = true
	Force.blast(global_position + Vector3.UP * 0.9, float(_shockwave.radius), 60000.0, 0.0, "player", self, Callable(), "ram", [self])
	var ring := MeshInstance3D.new()  # shortcut: placeholder effect until VFX art
	var sphere := SphereMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.6, 0.85, 1.0, 0.5)
	sphere.material = mat
	ring.mesh = sphere
	get_parent().add_child(ring)
	ring.global_position = global_position + Vector3.UP * 0.8
	ring.scale = Vector3.ONE * 0.5
	var t := ring.create_tween()
	t.tween_property(ring, "scale", Vector3.ONE * _shockwave.radius * 2.0, 0.25)
	t.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.25)
	t.tween_callback(ring.queue_free)
	if _rig:
		_rig.once("Spellcast_Shoot", 0.5)
	Sfx.play(self, "parry")
	if landed:
		_hit_stop(0.1)


func is_attacking() -> bool:
	return _attack_recent_left > 0.0


## Guard: holding block drains nothing by itself; blocked hits do. Refills after a pause.
func _update_guard(delta: float) -> void:
	var was := blocking
	blocking = Input.is_action_pressed("block") and stunned_left == 0.0 and _boat == null and not evade.committed()
	if blocking and not was:
		evade.stop()
	if blocking and not was:
		_block_time = 0.0 if _unblocked_for >= float(Combat.cfg().parry.rearm) else 10.0
	_unblocked_for = 0.0 if blocking else _unblocked_for + delta
	_block_time = _block_time + delta if blocking else 0.0
	_guard_regen_wait = maxf(_guard_regen_wait - delta, 0.0)
	if not blocking and _guard_regen_wait == 0.0:
		guard = minf(guard + _block.guard_regen_per_second * delta, _block.guard_max)


## A tiny freeze on impact makes hits feel heavy.
func _hit_stop(seconds: float = 0.06) -> void:
	var was := 1.0 if Engine.time_scale < 1.0 else Engine.time_scale
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = was if Errands.hurry.on else 1.0


## Called by enemies. Ignored while dodging (health is invulnerable). Blocking takes a fraction of the
## damage and drains guard; guard at 0 = guard break (stunned). `unblockable` = a red attack (heavy, knockdown,
## gunshot): no guard, no parry. True if you were actually hurt.
func take_hit(amount: int, from: Vector3, knockback: float, attacker: Node = null, unblockable: bool = false) -> bool:
	if god:
		return false
	climb.stop()  # a blow knocks you off a wall
	_near_miss()
	if attacker != null and attacker.get("power") != null:  # ADR-005: a strong foe hits harder, a weak one barely scratches you
		amount = maxi(1, int(round(amount * Order.fight_factor(float(attacker.power), power()))))
	var drill: bool = attacker != null and attacker.get("sparring") == true and attacker.has_meta("drill")
	if drill:
		amount = mini(1, health.current - 1)  # (practice with the teacher: a tap)
	if attacker and attacker.get("sparring") and not drill and not health.invulnerable and Social.spar_over(health.current - amount, health.maximum):
		attacker.end_spar("player_lost")
		return false
	if not unblockable and blocking and not health.invulnerable and _block_time <= float(_block.parry_window) and attacker != null and attacker.has_method("parried") and fight.use_parry():
		fight.gain("parry")
		attacker.parried(float(_block.parry_stagger))  # perfect timing: nothing lands, the attacker is thrown off
		FloatText.at(get_parent(), global_position + Vector3.UP * 2.2, tr("PARRY"), Color("#7fc4ff"))
		preload("res://src/view/sparks.gd").at(get_parent(), global_position + Vector3.UP * 1.35 + fighting_way() * 0.6, 2.0)
		if _rig:
			_rig.once("weapon_block" if held().get("kind") == "weapon" else "defend", 0.35)
		Sfx.play(self, "parry")
		_hit_stop(0.1)
		_shake_left = 0.15
		return false
	var guarded := blocking and not unblockable and not health.invulnerable
	if guarded:
		guard -= amount * _block.guard_cost_per_damage
		_guard_regen_wait = _block.regen_delay
		if guard <= 0.0:
			guard = 0.0
			blocking = false
			stunned_left = _block.break_stun
		else:
			amount = ceili(amount * _block.damage_taken)
			knockback *= 0.3
	if not health.take_damage(amount):
		return false
	_shake_left = 0.3
	_heavy_left = 0.0
	_lunge_left = 0.0
	guarded = guarded and blocking  # (not if this blow broke the guard)
	get_tree().call_group("hud", "flash", Color(0.8, 0.05, 0.05, 0.35) if not guarded else Color(0.3, 0.5, 0.9, 0.2))
	var broken := stunned_left > 0.0
	var steel: bool = attacker != null and attacker.has_method("_blade") and attacker._blade() != {}
	Sfx.play(self, ("clang" if steel and str(held().get("kind", "")) == "weapon" else "guard") if guarded or broken else ("cut" if steel else "punch"))
	if _rig:
		_rig.flinch((global_position - from) * Vector3(1, 0, 1), clampf(float(amount) / 14.0, 0.4, 1.6) * (0.4 if guarded else 1.0))
		if guarded or broken or amount * 9 > health.maximum:  # (a scratch only rocks you)
			_rig.once("Block_Hit" if guarded else ("Hit_B" if broken else ["hit_chest", "hit_head"][randi() % 2]), 0.4)
	if guarded:
		preload("res://src/view/sparks.gd").at(get_parent(), global_position + Vector3.UP * 1.3 + fighting_way() * 0.5, 1.0)
	if health.current == 0:
		_die()
		return true
	var push := global_position - from
	push.y = 0.0
	velocity += push.normalized() * knockback + Vector3.UP * (3.0 if knockback > 7.0 else 0.8)
	return true


## Grabbed or on the ground: no normal control.
func _held(delta: float) -> void:
	if grabbed_by:
		if not is_instance_valid(grabbed_by) or grabbed_by.out_of_it():
			grabbed_by = null
			return
		var front := grabbed_by.global_position - grabbed_by.global_basis.z * 0.9
		var drag := Vector3(front.x - global_position.x, 0.0, front.z - global_position.z)  # (pulled there by the arm, not put there)
		velocity = drag.normalized() * minf(drag.length() / maxf(delta, 0.001), 4.5) + Vector3.UP * (0.0 if is_on_floor() else -3.0)
		move_and_slide()
		velocity = Vector3.ZERO
		_face(grabbed_by.global_position - global_position, 1.0)
		if Input.is_action_just_pressed("attack") or Input.is_action_just_pressed("jump"):
			_escape_presses += 1
		_grab_left -= delta
		if _escape_presses >= GRAB_ESCAPE:
			var g := grabbed_by
			grabbed_by = null
			g.grab_broken()
			SaveGame.say(tr("You broke free!"))
		elif _grab_left <= 0.0:
			var g := grabbed_by
			grabbed_by = null
			g.grab_finished()
		return
	knocked_down_left -= delta
	if Input.is_action_just_pressed("dodge"):
		_wishes.dodge = WISH
	var keys := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if evade.rise(delta, Basis(Vector3.UP, _yaw) * Vector3(keys.x, 0.0, keys.y), _wishes.dodge > 0.0):
		_wishes.dodge = 0.0
		return
	_wishes.dodge = maxf(_wishes.dodge - delta, 0.0)
	var deep := water_surface(global_position) - global_position.y
	var surf := surf_on(global_position, deep) if deep > 0.08 else Vector3.ZERO  # lying in the surf it rolls you along
	velocity.x = move_toward(velocity.x, surf.x * 1.5, 20.0 * delta)
	velocity.z = move_toward(velocity.z, surf.y * 1.5, 20.0 * delta)
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
	move_and_slide()
	if knocked_down_left <= 0.0:
		health.invulnerable = false
		if _rig:
			_rig.once("Lie_StandUp", 0.8)


## The blow arrived just as you moved (evade.gd).
func _near_miss() -> void:
	evade.near_miss()


## A rough character grabbed you (dodging = they miss).
func grab(by: Node3D) -> void:
	_near_miss()
	if health.invulnerable or grabbed_by or _boat or SaveGame.dying:
		return
	grabbed_by = by
	_grab_left = GRAB_TIME
	_escape_presses = 0
	blocking = false
	if _rig:
		_rig.once("Hit_B", GRAB_TIME)
	SaveGame.say(tr("Grabbed! Mash attack or jump to break free!"))


## Floored: a moment on the ground (can't be hit again while down).
func knock_down() -> void:
	if _boat or SaveGame.dying or health.current == 0:
		return
	evade.stop()
	knocked_down_left = KNOCKDOWN_TIME
	health.invulnerable = true
	if _rig:
		_rig.once("Death_B")


## Reputation changes only through what a faction learns (callers follow the information rule).
func change_reputation(faction_id: String, delta: float) -> void:
	var rank := Order.marine_rank(reputation.get("navy", 0.0), "")
	reputation[faction_id] = reputation.get(faction_id, 0.0) + delta
	var risen := Order.marine_rank(reputation.get("navy", 0.0), "")
	if delta > 0.0 and risen != rank and "navy" in member_of and marine_post == "":
		SaveGame.announce(tr("The Marines"), tr("You are now %s of the Marines!") % tr(risen))
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.politics.factions.has(faction_id):
		return
	SaveGame.say(tr("%s: reputation %+d") % [gen.politics.factions[faction_id].name.capitalize(), int(delta)])
	add_deed(faction_id, delta, 0.0, "")  # they know here now; elsewhere when word gets there
	var kind: String = gen.politics.factions[faction_id].kind
	if delta < 0.0 and corsair and kind in ["navy", "government"]:
		corsair = false
		SaveGame.say(tr("Your letter of marque is revoked."))
	if delta < 0.0 and kind in ["navy", "government", "kingdom"]:  # the law puts a price on you (D5); crews and rebels settle it themselves
		var law := "navy" if kind == "government" else faction_id
		var price := -delta * BOUNTY_PER_REPUTATION
		bounty[law] = bounty.get(law, 0.0) + price
		add_deed(law, 0.0, price, "")
		SaveGame.announce(tr("WANTED"), tr("Your bounty with %s is now %d coins.") % [gen.politics.factions[law].name.capitalize(), int(bounty[law])])
	_pirate_fame()


## Joins a faction (they took you in). The people here know at once; everyone else when word arrives.
func learn_flag(key: String) -> void:
	if key != "":
		flags_known[key] = true


## ADR-007: `"Red Reaper" Marta` once you have a nickname, else your name.
func title() -> String:
	return "\"%s\" %s" % [nickname, player_name] if nickname != "" else player_name


## What you serve now ("" = nobody): a crew you sail with, or the factions you joined.
func serving() -> String:
	if pirate_crew >= 0:
		return pirate_crew_name.capitalize()
	var gen := get_tree().get_first_node_in_group("world_gen")
	var names: Array = member_of.map(func(f: String) -> String:
		return String(gen.politics.factions[f].name).capitalize() if gen and gen.politics.factions.has(f) else f)
	return ", ".join(names)


## One allegiance at a time: "" if `faction_id` ("" = a sea crew) may take you in, else what to tell the player.
func join_block(faction_id: String) -> String:
	if serving() == "" or faction_id in member_of:
		return ""
	return tr("You already serve %s. Leave them first (Character page).") % serving()


## Leave whatever you serve. Walking out on the Marines is desertion.
func leave_service() -> void:
	if "navy" in member_of:
		change_reputation("navy", -50.0)
	member_of = []
	marine_post = ""
	pirate_crew = -1
	pirate_crew_name = ""
	crew_standing = 0.0
	pay_since = -1.0
	marine_order = "patrol"
	bribes = 0


## Honour for a fight of yours. Once you command a unit: alone it counts double, with your unit there (fighting or
## only watching) it counts as it is.
func fight_honour(amount: float, unit_fought := false) -> void:
	if marine_post != "":
		var share: Dictionary = Order.cfg().marines.honour_share
		amount *= float(share.with_unit if unit_fought or unit_here() else share.alone)
	change_reputation("navy", amount)


## Is your unit around: its ship in sight of you, or one of its soldiers close by?
func unit_here() -> bool:
	for s: Node in get_tree().get_nodes_in_group("order_ship"):
		if s.entry.get("player", false) and (s as Node3D).global_position.distance_to(global_position) < 600.0:
			return true
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if String(n.name).begins_with("Marine_mine") and not n.knocked_out and (n as Node3D).global_position.distance_to(global_position) < 60.0:
			return true
	return false


## Your unit won somewhere without you: a little honour; the story starts where it happened.
func unit_report(island: String, at: Vector3, amount: float) -> void:
	reputation["navy"] = reputation.get("navy", 0.0) + amount
	word.deeds.append(Word.deed("navy", amount, 0.0, "", island, at, World.clock.minutes))
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		gen.refresh_known()
	SaveGame.say(tr("Your unit won a fight off %s: +%d honour.") % [island, maxi(1, int(amount))])


## The order moved you to another post (a post fell free, or a great capture).
func new_post(post: String) -> void:
	if post == marine_post:
		return
	var posts: Array = Order.cfg().marines.order
	var down := posts.find(post) < posts.find(marine_post)
	marine_post = post
	var rank := tr(Order.marine_rank(reputation.get("navy", 0.0), post))
	SaveGame.announce(tr("The Marines"), tr("Another officer's great capture: you step down to %s.") % rank if down else tr("You are now %s of the Marines!") % rank)
	if not down:
		preload("res://src/view/ship_gifts.gd").navy(self)


## Marines are paid every few days; whoever took pirates' money may be found out on pay day.
func marine_pay(now: float) -> void:
	if not "navy" in member_of:
		pay_since = -1.0
		return
	var every := float(Order.cfg().marines.salary.every_days) * 1440.0
	if pay_since < 0.0 or pay_since > now:
		pay_since = now
	if now - pay_since < every:
		return
	pay_since += every
	if bribes > 0 and randf() < minf(bribes * float(Order.cfg().corruption.caught_per_bribe), 0.6):
		SaveGame.say(tr("Found out: you took pirates' money. You are thrown out of the Marines!"))
		leave_service()
		return
	var order: RefCounted = get_tree().get_first_node_in_group("world_gen").order
	var pay := int(order.Spend(float(Order.salary(reputation.get("navy", 0.0), marine_post))))  # out of the Marines' chest: empty = no pay
	coins += pay
	SaveGame.say(tr("Marine pay: %d coins.") % pay)
	preload("res://src/view/ship_gifts.gd").navy(self)  # (a ship still owed: the treasury was empty)


## Great news posted on the island you stand on is told to you, once.
func hear_news() -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var here: String = gen.island_on(global_position) if gen else ""
	var i: int = gen.island_index(here) if here != "" else -1
	if i < 0:
		return
	for n: Dictionary in gen.ledger.get(gen.world.islands[i].get("id", "gen_%d" % i), {}).get("news", []):
		if n.get("kind", "") == "war" and not n.text in heard:
			heard.append(n.text)
			if heard.size() > 60:
				heard.pop_front()
			SaveGame.announce(tr("News in %s") % here, n.text)


## A letter of marque: the navy forgets your price, and word travels that you are theirs to leave alone.
func take_letter() -> void:
	corsair = true
	var price: float = bounty.get("navy", 0.0)
	if price > 0.0:
		bounty["navy"] = 0.0
		add_deed("navy", 0.0, -price, "")
	add_deed("", 0.0, 0.0, "corsair")
	SaveGame.announce(tr("Letter of marque"), tr("You are a corsair of the World Government now."))


## Your own flag goes up (no requirements): you leave what you served. false = not a real design.
func raise_flag(design: Dictionary) -> bool:
	var d := PirateName.flag(design)
	if d.is_empty():
		return false
	leave_service()
	own_flag = d
	flag_up = true
	refit_boat()  # (your flag may be painted on her sails)
	learn_flag(flag_key())
	add_deed("", 0.0, 0.0, "own_flag")  # those who see it talk; elsewhere when word gets there
	return true


func strike_flag() -> void:
	flag_up = false
	refit_boat()
	corsair = false


## The flag you sail under: yours, your crew's or your faction's ("" = none).
func flag_key() -> String:
	if flag_up:
		return "player:%d" % hash(str(own_flag))
	if pirate_crew >= 0:
		var gen := get_tree().get_first_node_in_group("world_gen")
		var info: Dictionary = gen.order.CrewInfo(pirate_crew) if gen and gen.order else {}
		var f := String(info.get("faction", ""))
		return "faction:" + f if f != "" else "crew:%d" % pirate_crew
	return "faction:" + String(member_of[0]) if not member_of.is_empty() else ""


## You robbed ("rob") or sank ("sink") a ship, or beat a captain ("beat"): under your flag, the first one names you.
func deed_of_note(kind: String) -> void:
	if not flag_up or nickname != "":
		return
	nickname = PirateName.nickname(own_flag, kind, hash([World.world_seed, player_name, int(World.clock.minutes)]))
	add_deed("", 0.0, 0.0, "nickname")
	SaveGame.announce(tr("A name at sea"), tr("They are calling you \"%s\" now.") % nickname)


func join_faction(faction_id: String) -> void:
	flag_up = false  # one allegiance: yours comes down
	corsair = false
	learn_flag("faction:" + faction_id)
	if faction_id in member_of:
		return
	member_of.append(faction_id)
	add_deed("", 0.0, 0.0, faction_id)
	_pirate_fame()


## Something you did that people will talk about: it starts where you are and spreads (src/sim/word.gd).
func add_deed(faction_id: String, rep: float, price: float, joined: String) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var where: String = gen.island_on(global_position) if gen else ""
	word.deeds.append(Word.deed(faction_id, rep, price, joined, where, global_position, World.clock.minutes))
	if gen:
		gen.refresh_known()


## A pirate's name grows with their rank in the crew: the navy prices it (data/factions.json "pirate_bounty").
func _pirate_fame() -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null:
		return
	var fame := 0.0
	for f: String in member_of:
		if gen.politics.factions.has(f) and gen.politics.factions[f].kind == "pirates":
			for step: Array in gen.faction_config.get("pirate_bounty", []):
				if reputation.get(f, 0.0) >= float(step[0]):
					fame = maxf(fame, float(step[1]))
	if fame > pirate_fame:
		var more := fame - pirate_fame
		pirate_fame = fame
		bounty["navy"] = bounty.get("navy", 0.0) + more
		add_deed("navy", 0.0, more, "")
		SaveGame.say(tr("Word of your crew is spreading: the navy will put %d coins on your head.") % int(more))


## Conversations shouldn't start while you're grabbed, down or fighting.
## Turn the camera to someone you're talking to (their words float over their head).
func look_toward(point: Vector3) -> void:
	var d := point - global_position
	if Vector2(d.x, d.z).length() < 0.5:
		return
	_yaw = atan2(-d.x, -d.z) - (_boat.global_rotation.y if _boat else 0.0)
	_pitch = clampf(-0.2, min_pitch, max_pitch)
	_pivot.rotation = Vector3(_pitch, atan2(-d.x, -d.z), 0.0)


func is_busy() -> bool:
	return grabbed_by != null or knocked_down_left > 0.0 or is_attacking()


## Real death: fall, then SaveGame loads the newest save (see save_game.gd player_died).
func _die() -> void:
	if _rig:
		_rig.once("Death_A")
	velocity = Vector3.ZERO
	SaveGame.player_died()  # (whoever did it, mutineers too: law 11. To live, give in in time)


func _respawn() -> void:
	let_go_of_boat()
	global_position = respawn_point
	velocity = Vector3.ZERO
	stamina = STAMINA_MAX
	breath = 1.0
	evade.stop()
	grabbed_by = null
	knocked_down_left = 0.0
	health.invulnerable = false
	health.heal_full()
	guard = _block.guard_max
	stunned_left = 0.0
	_heavy_left = 0.0
	_lunge_left = 0.0
	fight.rest()


## Experience for something you did (data/progression.json "xp"): levels up give stat points.
func gain_xp(kind: String, times: float = 1.0) -> void:
	var before := Progression.level_for(xp)
	xp += int(round(float(Progression.cfg().xp.get(kind, 0)) * times))
	var now := Progression.level_for(xp)
	if now > before:
		points += (now - before) * int(Progression.cfg().points_per_level)
		get_node("/root/SaveGame").say(Errands.guide._keys(tr("Level %d! You have %d stat points ({game_menu} > Character > Skills).") % [now, points]))


## Spend a point on a stat (Character page). False if none left or it's maxed.
func raise_stat(stat: String) -> bool:
	if points <= 0 or not stats.has(stat) or int(stats[stat]) >= int(Progression.cfg().max_stat):
		return false
	stats[stat] = int(stats[stat]) + 1
	points -= 1
	_apply_stats()
	return true


func _apply_stats() -> void:
	health.maximum = max_health + Progression.extra_health(stats)


## Your power (ADR-005): your own (1 + stat points + training) plus your crew's. One scale with every crew and unit.
func power() -> float:
	return own_power() + crew_power()


func own_power() -> float:
	return Order.own_power(stats, trained) + fight.power_bonus()


func crew_power() -> float:
	var total := 0.0
	var found := {}
	for npc: Node in get_tree().get_nodes_in_group("npc"):
		if npc.id in crew and not found.has(npc.id):
			found[npc.id] = true
			total += float(npc.power)
	return total + float(crew.size() - found.size())  # (one away from here still counts as an ordinary sailor)


## You beat someone of power `foe`: you grow (much from the strong, nothing from the weak).
func train(foe: float) -> void:
	var gain := Order.training(own_power(), foe)
	if gain >= 0.05:
		trained += gain
		if gain >= 1.0:
			SaveGame.say(tr("You grow stronger: power %d (+%d).") % [int(own_power()), int(gain)])


var dug: Array = []  ## pirate treasures you have already taken (src/view/raids.gd)
var maps: Array = []  ## Q4 treasure maps you hold: {key, island, x, z, y, wreck, clue} (src/view/quest_world.gd)
var chains: Dictionary = {}  ## quest chains under way: {giver id: {id, giver, giver_name, step, vars}} (src/view/quest_world.gd)
var ships_given := {}  ## who has given you a ship already: "island:<name>", "navy:<post>" -> true (src/view/ship_gifts.gd)
var stories := {}  ## the stories you are in: {key: story} (src/view/stories.gd)
var story_people := {}  ## person id -> how they know you from a story: "helped", "hurt", "sent"
var story_halves := 0  ## sawn coins found: three lead to the one who pays
var stories_told := {}  ## those that ended: {key: {title, end, log, day, home}}
var story_echoes: Array = []  ## who will remember you, and when
var story_moves: Array = []  ## [person id, island]: who has to leave for where, once you don't stand beside them
var truces := {}  ## crew id (text) -> the island they swore to leave alone
var chains_done: Array = []  ## giver ids whose chain you finished (each person has one at most)
var prices_seen: Dictionary = {}  ## cargo prices you saw yourself: {island: {"day", "goods": {good: sell price}}} (Trade.best_seen)
var places: Array = []  ## landmarks you have found (src/view/places_view.gd): ids
var ways_known: Array = []  ## islands whose ways somebody told you (src/sim/customs.gd)
var found_places: Array = []  ## [name, x, z, id, were you there?] of each, for the map (three in older saves: you were)
var hunt: Dictionary = {}  ## the crew on its way for the price on your head (src/view/hunt.gd)
var hunted_at := -INF  ## Q5 game minute bounty hunters last came
var forts: Dictionary = {}  ## Q6 Marine posts you robbed: {key: {fort_chest, stores}}


## Your bag as a save holds it: with what somebody is just carrying off for you (after a load you have it again, and can send it again).
func _bag_saved() -> Dictionary:
	var out := bag.duplicate()
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if n.has_meta("carries_for") and asks.has(str(n.get_meta("carries_for"))):
			var id: String = load("res://src/view/hand_over.gd").ITEM.get(asks[str(n.get_meta("carries_for"))].kind, "")
			if id != "":
				out[id] = int(out.get(id, 0)) + 1
	return out


func save_state() -> Dictionary:
	return {"save_ships": 2, "appearance": Looks.to_save(appearance), "position": Save.vec_to(global_position), "yaw": _yaw, "health": health.current, "on_boat": _boat != null, "coins": coins,
		"reputation": reputation.duplicate(), "member_of": member_of.duplicate(),
		"sailed": sailed, "navigator_skill": navigator_skill, "crew": crew.duplicate(), "crew_book": crew_book.duplicate(true),
		"weapon": weapon, "bar": bar_order.duplicate(), "dropped": dropped.duplicate(true), "drops_made": drops_made, "bag": _bag_saved(), "receipts": receipts.duplicate(true), "stash": stash.duplicate(true), "stash_until": stash_until.duplicate(), "bounty": bounty.duplicate(), "home": home, "asks": asks.duplicate(true), "tracked": tracked, "seeks": seeks.duplicate(true), "told_marks": told_marks.duplicate(), "job": Errands.job_state(), "rent_until": rent_until,
		"word": word.duplicate(true), "pirate_fame": pirate_fame, "xp": xp, "points": points, "stats": stats.duplicate(),
		"trained": trained, "marine_post": marine_post, "pirate_crew": pirate_crew, "pirate_crew_name": pirate_crew_name, "crew_standing": crew_standing,
		"corsair": corsair, "marine_order": marine_order, "pay_since": pay_since, "bribes": bribes, "bribed": bribed.duplicate(), "heard": heard.duplicate(), "dug": dug.duplicate(), "maps": maps.duplicate(true), "prices_seen": prices_seen.duplicate(true), "chains": chains.duplicate(true), "chains_done": chains_done.duplicate(), "stories": stories.duplicate(true), "stories_told": stories_told.duplicate(true), "story_people": story_people.duplicate(), "story_halves": story_halves, "story_echoes": story_echoes.duplicate(true), "story_moves": story_moves.duplicate(true), "truces": truces.duplicate(), "hunt": hunt.duplicate(), "hunted_at": hunted_at if hunted_at > -INF else -1.0, "forts": forts.duplicate(true), "places": places.duplicate(), "stealth": stealth.save_state(), "found_places": found_places.duplicate(true), "ways_known": ways_known.duplicate(),
		"ship_class": ship_class, "ships_given": ships_given.keys(), "ship_look": ship_look.duplicate(), "guide": guide.duplicate(), "upgrades": upgrades.duplicate(), "ship_order": ship_order.duplicate(), "marks": marks.duplicate(true), "waypoint": waypoint, "flags_known": flags_known.keys(),
		"name": player_name, "own_flag": own_flag.duplicate(true), "flag_up": flag_up, "nickname": nickname,
		"voyages": voyages.duplicate(true), "known": Errands.known.save_state(),
		"mastery": fight.xp.duplicate(), "perks": fight.perks.duplicate(), "techniques": fight.made.duplicate(true)}


## A new look, there and then (the character screen).
## Your ship takes on her class, fittings and paint again (something about them changed).
func refit_boat() -> void:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.has_method("apply_class") and not b.prize:
			b.apply_class(ship_class, upgrades, ship_style())


## Your ship as she is painted and fitted, for the shipwright.
func ship_style() -> Dictionary:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var own: Texture2D = gen.flag_texture(flag_key()) if gen and flag_up and gen.has_method("flag_texture") else null
	return ShipStyle.dressed(ship_look, upgrades, own)


func change_appearance(look: Dictionary) -> void:
	appearance = look.duplicate(true)
	if _rig:
		_rig.dress(appearance)
		_held_look = "?"  # (back into the new hand)


## Flags on the map. Adding one makes it your waypoint; the oldest goes when there are too many.
func add_mark(at: Vector2) -> void:
	if marks.size() >= MAX_MARKS:
		marks.pop_front()
	marks.append([at.x, at.y])
	waypoint = marks.size() - 1


func remove_mark(i: int) -> void:
	if i < 0 or i >= marks.size():
		return
	marks.remove_at(i)
	waypoint = marks.size() - 1 if waypoint >= marks.size() or waypoint == i else (waypoint - 1 if waypoint > i else waypoint)


func waypoint_pos() -> Variant:
	return Vector3(marks[waypoint][0], 0.0, marks[waypoint][1]) if waypoint >= 0 and waypoint < marks.size() else null


## Load the boats first: if the save says "on the boat", we board the nearest one.
func load_state(data: Dictionary) -> void:
	Transit.stop(self)
	let_go_of_boat()
	global_position = Save.vec_from(data.get("position"), respawn_point)
	velocity = Vector3.ZERO
	evade.stop()
	grabbed_by = null
	knocked_down_left = 0.0
	health.invulnerable = false
	change_appearance(Looks.from_save(data.get("appearance")))  # (an older save: the usual newcomer)
	coins = maxi(int(Save.number(data.get("coins"), 0)), 0)
	xp = maxi(int(Save.number(data.get("xp"), 0)), 0)
	points = maxi(int(Save.number(data.get("points"), 0)), 0)
	for k: String in stats:
		stats[k] = clampi(int(Save.number(data.get("stats", {}).get(k, 0) if data.get("stats") is Dictionary else 0, 0)), 0, int(Progression.cfg().max_stat))
	_apply_stats()
	sailed = maxf(Save.number(data.get("sailed"), 0.0), 0.0)
	navigator_skill = clampf(Save.number(data.get("navigator_skill"), 0.0), 0.0, 1.0)
	if data.has("stores"):  # (an older save: they were yours, not the ship's)
		stores = Save.number(data.stores, 0.0)
	crew_book = {}
	for id: Variant in data.get("crew_book", {}) if data.get("crew_book") is Dictionary else {}:
		var b: Variant = data.crew_book[id]
		if b is Dictionary and str(b.get("post", "")) in Errands.mates.rules.posts:
			crew_book[str(id)] = {"post": str(b.get("post", "")), "owed": int(Save.number(b.get("owed"), 0.0)), "at": Save.number(b.get("at"), World.clock.minutes)}
	crew = []
	for c: Variant in data.get("crew", []) if data.get("crew") is Array else []:
		if c is String:
			crew.append(c)
	reputation = {}
	var saved_rep: Variant = data.get("reputation")
	if saved_rep is Dictionary:
		for f: Variant in saved_rep:
			if f is String:
				reputation[f] = Save.number(saved_rep[f], 0.0)
	bag = Save.counts(data.get("bag"))
	receipts = []
	if data.get("receipts") is Array:  # (trust boundary: a save file)
		for r: Variant in data.receipts:
			if r is Dictionary and r.get("id") is String and r.get("from") is String:
				receipts.append({"id": r.id, "from": r.from, "n": maxi(int(Save.number(r.get("n"), 1.0)), 1),
					"paid": maxi(int(Save.number(r.get("paid"), 0.0)), 0), "at": Save.number(r.get("at"), 0.0), "back": bool(r.get("back", false))})
	var learned: Array = Combat.clean(data.get("mastery"), data.get("perks"))
	fight.xp = learned[0]
	fight.perks = learned[1]
	fight.made = Combat.clean_made(data.get("techniques"), fight.xp)
	fight.rest()
	_heavy_left = 0.0
	_lunge_left = 0.0
	weapon = str(data.get("weapon", ""))
	if not weapon in hotbar():
		weapon = ""
	reload_left = 0.0
	stash = preload("res://src/view/chests.gd").clean(data.get("stash"), data.home if data.get("home") is String else "")
	stash_until = {}
	for h: Variant in data.stash_until if data.get("stash_until") is Dictionary else {}:
		if h is String:
			stash_until[h] = Save.number(data.stash_until[h], 0.0)
	bounty = {}
	if data.get("bounty") is Dictionary:
		for f: Variant in data.bounty:
			if f is String:
				bounty[f] = maxf(Save.number(data.bounty[f], 0.0), 0.0)
	home = data.get("home") if data.get("home") is String else ""
	voyages = []
	for v: Variant in data.get("voyages", []) if data.get("voyages") is Array else []:
		if v is Dictionary and v.get("who") is String and v.get("name") is String and v.get("port") is String and v.get("region") is String and v.get("cargo") is Dictionary and (v.get("due") is float or v.get("due") is int):
			voyages.append({"who": v.who, "name": v.name, "port": v.port, "region": v.region, "due": float(v.due),
				"cargo": Save.counts(v.cargo), "cut": clampf(Save.number(v.get("cut"), 0.2), 0.0, 1.0)})
			if v.get("share") is float or v.get("share") is int:
				voyages[-1].share = clampi(int(v.share), 0, 10000000)
	dropped = preload("res://src/view/drops.gd").clean(data.get("dropped"))
	drops_made = int(Save.number(data.get("drops_made"), 0.0))
	bar_order = data.bar.filter(func(k: Variant) -> bool: return k is String) if data.get("bar") is Array else []
	asks = {}
	if data.get("asks") is Dictionary:
		for g: Variant in data.asks:
			var a: Variant = data.asks[g]
			if g is String and a is Dictionary and a.get("kind") in ["debt", "food", "bully", "grudge", "wanted", "mail", "parcel", "supply", "lost", "passage", "delivery", "visit", "crew", "return", "place", "letter"] and (a.get("kind") != "place" or (a.get("x") is float or a.get("x") is int) and (a.get("z") is float or a.get("z") is int)) and (a.get("text") is String or a.get("kind") == "delivery"):  # (2026-12-16: only the first three were kept: grudges, board jobs, contracts and chain steps vanished on load)
				asks[g] = a
	tracked = str(data.get("tracked", "")) if data.get("tracked") is String else ""
	seeks = preload("res://src/view/seek.gd").clean(data.get("seeks"))
	Errands.log.reset()
	Errands.load_job(data.get("job"))  # characters load before the player: the boss is there
	rent_until = Save.number(data.get("rent_until"), -1.0)
	word = Word.from_save(data.get("word"))
	pirate_fame = maxf(Save.number(data.get("pirate_fame"), 0.0), 0.0)
	trained = maxf(Save.number(data.get("trained"), 0.0), 0.0)
	marine_post = data.get("marine_post") if data.get("marine_post") is String and (data.marine_post == "" or Order.cfg().marines.posts.has(data.marine_post)) else ""
	pirate_crew = int(Save.number(data.get("pirate_crew"), -1.0))
	pirate_crew_name = data.get("pirate_crew_name") if data.get("pirate_crew_name") is String else ""
	crew_standing = Save.number(data.get("crew_standing"), 0.0)
	corsair = data.get("corsair") == true
	marine_order = data.get("marine_order") if data.get("marine_order") in ["patrol", "escort", "hunt"] else "patrol"
	pay_since = Save.number(data.get("pay_since"), -1.0)
	bribes = int(Save.number(data.get("bribes"), 0.0))
	heard = data.heard.filter(func(t: Variant) -> bool: return t is String) if data.get("heard") is Array else []
	bribed = {}
	dug = data.dug.filter(func(k: Variant) -> bool: return k is String) if data.get("dug") is Array else []
	maps = data.maps.filter(func(m: Variant) -> bool: return m is Dictionary and m.get("key") is String and m.get("clue") is String and (m.get("x") is float or m.get("x") is int) and (m.get("z") is float or m.get("z") is int)) if data.get("maps") is Array else []
	chains = {}  # (trust boundary: a save) a grown chain: its words, its steps of known kinds, where it is
	if data.get("chains") is Dictionary:
		for g: Variant in data.chains:
			var c: Variant = data.chains[g]
			if g is String and c is Dictionary and c.get("steps") is Array and not c.steps.is_empty() and c.get("title") is String and c.get("offer") is String \
					and c.steps.all(func(s: Variant) -> bool: return s is Dictionary and s.get("kind") in ["visit", "crew", "delivery", "return", "place", "letter"] and s.get("text") is String and (s.kind != "place" or (s.get("x") is float or s.get("x") is int) and (s.get("z") is float or s.get("z") is int))):
				chains[g] = {"giver": g, "giver_name": str(c.get("giver_name", "?")), "title": c.title, "offer": c.offer, "steps": c.steps, "reward": clampi(int(Save.number(c.get("reward"), 0.0)), 0, 100000),
					"motive": str(c.get("motive", "")), "step": clampi(int(Save.number(c.get("step"), 0.0)), 0, c.steps.size() - 1)}
	chains_done = data.chains_done.filter(func(k: Variant) -> bool: return k is String) if data.get("chains_done") is Array else []
	stories = Errands.stories.clean(data.get("stories"))
	Errands.stories.forget()
	story_halves = clampi(int(Save.number(data.get("story_halves"), 0.0)), 0, 3)
	story_people = {}
	for k: Variant in data.story_people if data.get("story_people") is Dictionary else {}:
		if k is String and data.story_people[k] in ["helped", "hurt", "sent"]:
			story_people[k] = data.story_people[k]
	stories_told = {}
	for k: Variant in data.stories_told if data.get("stories_told") is Dictionary else {}:
		var told: Variant = data.stories_told[k]
		if k is String and told is Dictionary and told.get("title") is String and told.get("end") is String and told.get("log") is Array:
			stories_told[k] = told
	story_echoes = data.story_echoes.filter(func(e: Variant) -> bool: return e is Dictionary and e.get("kind") in ["gift", "thanks", "knife", "bitter"] and ["id", "who", "home", "name"].all(func(f: String) -> bool: return e.get(f) is String) and e.get("at") is float) if data.get("story_echoes") is Array else []
	story_moves = data.story_moves.filter(func(m: Variant) -> bool: return m is Array and m.size() == 2 and m[0] is String and m[1] is String) if data.get("story_moves") is Array else []
	truces = {}
	for k: Variant in data.truces if data.get("truces") is Dictionary else {}:
		if k is String and data.truces[k] is String:
			truces[k] = data.truces[k]
	prices_seen = {}
	if data.get("prices_seen") is Dictionary:  # (trust boundary: a save file) only {island: {day, goods: {good: number}}}
		for isl: Variant in data.prices_seen:
			var e: Variant = data.prices_seen[isl]
			if isl is String and e is Dictionary and e.get("goods") is Dictionary:
				var g := {}
				for k: Variant in e.goods:
					if k is String and (e.goods[k] is int or e.goods[k] is float):
						g[k] = clampi(int(e.goods[k]), 1, 99999)  # (Save.counts caps at 999: iron can cost more)
				prices_seen[isl] = {"day": int(Save.number(e.get("day"), 0.0)), "goods": g}
	hunt = preload("res://src/view/hunt.gd").clean(data.get("hunt"))
	hunted_at = Save.number(data.get("hunted_at"), -1.0)
	forts = data.forts.duplicate(true) if data.get("forts") is Dictionary else {}
	stealth.load_state(data.get("stealth"))
	places = data.places.filter(func(k: Variant) -> bool: return k is String) if data.get("places") is Array else []
	ways_known = data.ways_known.filter(func(k: Variant) -> bool: return k is String) if data.get("ways_known") is Array else []
	found_places = data.found_places.filter(func(k: Variant) -> bool: return k is Array and k.size() in [3, 5] and k[0] is String and k[1] is float and k[2] is float) if data.get("found_places") is Array else []
	if data.get("bribed") is Dictionary:
		for k: Variant in data.bribed:
			bribed[str(k)] = Save.number(data.bribed[k], 0.0)
	ship_class = data.get("ship_class") if data.get("ship_class") is String and Order.cfg().ships.get(data.ship_class, {}).has("player") else "boat"
	if ship_class == "sloop" and data.get("save_ships", 0) < 2:
		ship_class = "boat"  # saves before 2026-12-06 called the 7 m starter a "sloop" (the real sloop is a 20 m ship now)
	ship_look = ShipStyle.clean(data.get("ship_look"))
	ships_given = {}
	for k: Variant in data.ships_given if data.get("ships_given") is Array else []:
		ships_given[str(k)] = true
	guide = {}
	if data.get("guide") is Dictionary:
		if data.guide.get("sails") == true and not data.guide.has("town"):
			guide.over = true  # (they sailed before the guide had an end)
		if data.guide.get("tips") is Dictionary:
			guide.tips = {}
			for k: Variant in data.guide.tips:
				if k is String:
					guide.tips[k] = true
		guide.town = clampi(int(Save.number(data.guide.get("town"), 99 if data.guide.get("sails") == true else 0)), 0, 99)  # (a save from before the town part: whoever can sail is past it)
		guide.tries = clampi(int(Save.number(data.guide.get("tries"), 0)), 0, 9)
		for k: String in ["sails", "off", "over", "guns", "board", "job", "ate", "saved", "brute", "purse", "told", "quarrel"]:
			if data.guide.get(k) == true:
				guide[k] = true
		if guide.get("off", false):
			guide.over = true
	elif data.has("ship_class"):
		guide = {"off": true, "over": true}  # (a game begun before there was a guide: they know their way)
	Errands.guide.reset()
	upgrades = {}
	if data.get("upgrades") is Dictionary:
		for k: Variant in data.upgrades:
			if k is String and Order.cfg().upgrades.has(k):
				upgrades[k] = clampi(int(Save.number(data.upgrades[k], 0)), 0, Order.cfg().upgrades[k].levels.size())
	ship_order = data.get("ship_order") if data.get("ship_order") is Dictionary and data.ship_order.get("ship") is String and Order.cfg().ships.has(data.ship_order.ship) else {}
	marks = []
	flags_known = {"faction:navy": true, "faction:government": true}
	if data.get("flags_known") is Array:
		for k: Variant in data.flags_known:
			if k is String:
				flags_known[k] = true
	if data.get("marks") is Array:
		for m: Variant in data.marks:
			if m is Array and m.size() in [2, 3] and marks.size() < MAX_MARKS:
				var mark: Array = [clampf(Save.number(m[0], 0.0), -101000.0, 101000.0), clampf(Save.number(m[1], 0.0), -101000.0, 101000.0)]
				if m.size() == 3 and m[2] is String:  # (a name you gave it)
					mark.append((m[2] as String).left(24))
				marks.append(mark)
	waypoint = clampi(int(Save.number(data.get("waypoint"), -1.0)), -1, marks.size() - 1)
	told_marks = data.told_marks.filter(func(k: Variant) -> bool: return k is String) if data.get("told_marks") is Array else []
	member_of = []
	for f: Variant in data.get("member_of", []) if data.get("member_of") is Array else []:
		if f is String:
			member_of.append(f)
	player_name = PirateName.clean(data.get("name"))
	own_flag = PirateName.flag(data.get("own_flag"))
	flag_up = data.get("flag_up") == true and not own_flag.is_empty()
	nickname = data.nickname.left(24) if data.get("nickname") is String else ""
	for b: Node in get_tree().get_nodes_in_group("boat"):  # your boat's class and upgrades (ADR-005)
		if b.has_method("apply_class") and not b.prize:
			b.apply_class(ship_class, upgrades, ship_style())
	Errands.known.load_state(data.get("known"))  # (after your crew, quests and landmarks: it asks for them)
	health.current = clampi(int(Save.number(data.get("health"), max_health)), 1, health.maximum)
	stamina = STAMINA_MAX  # (a load starts you rested, lungs full)
	breath = 1.0
	_yaw = Save.number(data.get("yaw"), _yaw)
	_apply_camera_rotation()
	if data.get("on_boat") == true:
		_toggle_boat()


func _update_camera_from_sticks(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		_rotate_camera(-look.x * stick_sensitivity * delta, -look.y * stick_sensitivity * delta)


func _rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	_yaw += yaw_delta
	_pitch = clampf(_pitch + pitch_delta, min_pitch, max_pitch)
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	_pivot.rotation = Vector3(minf(_pitch, INDOOR_PITCH) if indoors else _pitch, _yaw, 0.0)


## Inside a house: its roof + ceiling hide and the camera looks down from closer (else it's squashed on your head).
func _update_indoors(delta: float) -> void:
	_indoor_check_left -= delta
	if _indoor_check_left > 0.0:
		return
	_indoor_check_left = 0.2
	if _boat:  # a bigger ship, a camera further back: or you look out from inside her sails
		var far := maxf(_outdoor_arm, float(Order.ship(_boat.ship_class).length) * 0.6) if at_helm or climb.up_mast else _outdoor_arm  # (walking the deck you are among your people)
		if absf(_spring_arm.spring_length - far) > 0.05:
			create_tween().tween_property(_spring_arm, "spring_length", far, 0.19)
	elif indoors == null:
		_spring_arm.spring_length = _outdoor_arm
	var house: Node3D = null if _boat else Errands.house_at(global_position)
	var storey := 0 if house == null else maxi(0, floori((global_position.y - house.global_position.y + 0.6) / IslandBuilder.FLOOR_H))
	if house == indoors and storey == indoor_storey:
		return
	if is_instance_valid(indoors):
		indoors.get_node("Top").visible = true
		for s: Node in indoors.get_children():
			if s.name.begins_with("Storey"):
				s.visible = true
		if house != indoors:
			_spring_arm.remove_excluded_object(indoors.get_rid())
			var old_roof := indoors.get_node_or_null("Top/Roof") as CollisionObject3D
			if old_roof:
				_spring_arm.remove_excluded_object(old_roof.get_rid())
	if house and house != indoors:
		_spring_arm.add_excluded_object(house.get_rid())  # its walls don't push the camera into your head
		var roof := house.get_node_or_null("Top/Roof") as CollisionObject3D
		if roof:
			_spring_arm.add_excluded_object(roof.get_rid())
	indoors = house
	indoor_storey = storey
	if house:
		house.get_node("Top").visible = false
		for s: Node in house.get_children():  # upstairs: you see your own storey, not the ones above
			if s.name.begins_with("Storey") and int(String(s.name).substr(6)) > storey:
				s.visible = false
	_spring_arm.spring_length = INDOOR_ARM if house else _outdoor_arm
	_apply_camera_rotation()

