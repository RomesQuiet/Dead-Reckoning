extends CharacterBody3D
## Any non-player character: brute, villager, captain. WHO they are lives in data/npcs/<id>.json
## (traits, combat stats, reactions, dialogue file, action set). Decisions (src/sim/brain.gd) and
## memory (src/sim/memory.gd) are pure sim code; this script senses the world, moves the body, plays effects.

const Pathing := preload("res://src/sim/pathing.gd")
const WalkMap := preload("res://src/sim/walk_map.gd")
const FloatText := preload("res://src/view/float_text.gd")
const Health := preload("res://src/sim/health.gd")
const Data := preload("res://src/sim/data.gd")
const Brain := preload("res://src/sim/brain.gd")
const Traits := preload("res://src/sim/traits.gd")
const Memory := preload("res://src/sim/memory.gd")
const Save := preload("res://src/sim/save.gd")
const Routine := preload("res://src/sim/routine.gd")
const Rig := preload("res://src/view/rig.gd")
const Looks := preload("res://src/view/people/looks.gd")
const Manner := preload("res://src/view/people/manner.gd")
const Attention := preload("res://src/view/people/attention.gd")
const Pastime := preload("res://src/view/pastime.gd")
var pastime := Pastime.new()
var attention := Attention.new()  ## what they take notice of
var manner: Manner  ## how their character shows in the way they move
var foe: Node3D  ## someone who isn't you that they are fighting (src/view/raids.gd)
var fright: Node3D  ## who they are running from
var hunts := false  ## goes for you on sight
var task := ""  ## "dig": a pirate after treasure
var _swing_at: Node3D
var _held := "?"  ## the look in their hand right now
var _scared_left := 0.0
const Player := preload("res://src/view/player/player.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Social := preload("res://src/sim/social.gd")
const Speech := preload("res://src/view/speech.gd")
const Chatter := preload("res://src/sim/chatter.gd")
const Talk := preload("res://src/view/talk.gd")
const Deeds := preload("res://src/view/deeds.gd")
const Slope := preload("res://src/sim/slope.gd")
const Living := preload("res://src/sim/living.gd")
const Voyages := preload("res://src/view/voyages.gd")
const Factions := preload("res://src/sim/factions.gd")
const Dialogue := preload("res://src/sim/dialogue.gd")
const HEAVY_COLOR := Color(1.0, 0.25, 0.1, 0.7)  ## windup warning for a grab / knockdown (rough characters)
const BARK_RANGE := 6.0  ## says a passing line when the player is this close
const BARK_COOLDOWN := 45.0  ## seconds between passing lines
const TALK_REACH := 2.2  ## walks this close before starting a conversation
const SPAR_GIVE_UP := 20.0  ## a spar ends (no winner) if the player walks this far away
const WINDUP_COLOR := Color(1.0, 0.85, 0.1, 0.65)  ## alpha = how strong the tint is over a model
const THINK_INTERVAL := 0.5  ## seconds between decisions
var _stroll_to := Vector3.ZERO  ## where an idle walker is heading now
var _stroll_wait := 0.0
var _pace := 1.0  ## how briskly they go about their day
var _slope_up := 0.0
var _rest_at := Vector3.INF  ## where the last physics step left them
const LEASH := 15.0  ## never wander further than this from home
const WITNESS_RANGE := 25.0  ## sees world events this close
const DANGER_RANGE := 7.0  ## a hostile this close = danger (keep below HELP_RANGE)
const HELP_RANGE := 8.0  ## throws stones from this far
const GUARD_BREAK_STUN := 1.2  ## seconds a guard-broken character can't act

@export_file("*.json") var stats_path: String = "res://data/npcs/brawler.json"
var stats: Dictionary = {}  ## set before adding to the tree to skip stats_path (generated people, S7)

var id: String
var display_name: String
var swimming := false  ## in deep water: floating (Player.water_surface), the swim animation
var health: Health
var memory: Memory = Memory.new()
var dialogue: Dictionary = {}
var talk: Dictionary = {}  ## free-text AI talk: persona + allowed events (see src/sim/npc_talk.gd)
var action: String = "idle"  ## the current decision: an id from data/ai/*.json
## Law 11 (ADR-023): no knockouts. Health 0 = dead, at once. knocked_out = helpless, for everything that asks: dead, or bound.
var knocked_out: bool = false
var dead := false  ## the body lies there till it is buried (src/view/bodies.gd)
var bound := false  ## tied up and gagged: awake, unhurt, loose after some hours or cut free by a friend
var given_up := false  ## on their knees: no target any more, may be let go, robbed, bound, led away (src/view/npcs/mortal.gd)
var gone := false  ## buried, or the sea has them
var _bound_until := 0.0  ## game minutes
var _gave_to: Variant = null  ## whom they gave in to
var _gave_for := 0.0  ## seconds on their knees
var _mending := 0.0  ## the part of a point of health that has healed so far
var _afloat := 0.0  ## seconds they have been swimming
var _dig_left := 0.0
var _died_minutes := 0.0
var _knowers: Array = []  ## who saw it happen, saw the body, or was told: any of them may come for it
var fetching: Node3D = null  ## a body they're going to get
# Law 6 (ADR-023): what they have, what they are at with their hands, how they hide, tire and grow: bag.gd, chore.gd, own_will.gd
var bag := {}  ## {item: how many}, like yours
var bag_from := ""  ## the island whose stores it was filled out of ("" = not looked into yet)
var chore := {}  ## the one thing their hands are at (chore.gd)
var crouched := false
var hidden: Variant = null  ## what they hide in: a hay heap, or the place of a thicket (Vector3)
var _hidden_left := 0.0
var _in_hay := false
var _hid_from := Vector3.ZERO  ## where they stood before
var breath := 100.0  ## runs out in a run, a fight, a climb; at 0 they are winded until it is back to `fresh`
var winded := false
var trained := 0.0  ## strength learned by beating others, on top of their own
var _down_left := 0.0  ## floored: seconds till they are up again
var _heal_wait := 0.0
var _own_power := 1.0
var _holding := false  ## ...and have on their shoulder
var _carry_to := Vector3.ZERO
var _fetch_left := 0.0
const FETCH_SECONDS := 40.0  ## to get there, besides the way itself
var _stats: Dictionary
var _actions: Array
var _home: Vector3
var _color: Color
var _think_left: float = 0.0
var _windup_left: float = 0.0  ## > 0 while telegraphing a punch
var _cooldown_left: float = 0.0
var _stagger_left: float = 0.0
var _material: StandardMaterial3D
var needs: Dictionary = {"hunger": 0.2, "rest": 0.2}  ## 0 fine .. 1 desperate (src/sim/routine.gd)
var doing: String = ""  ## routine activity right now: "work", "sleep", "eat"... ("" = no routine)
var goal: String = "none"  ## from AI reflection (src/view/reflection.gd); shifts action scores
var last_reflection_day: int = 0
var _routine: Array = []
var errands: Array = []  ## hours they are out on business in town instead of at their spot (world_gen.gd _errands)
var on_errand := false  ## out on it now. `doing` stays what it was: their wages and the island's sums go by that
var _last_attacker: String = "player"
var _last_minutes: float = -1.0
var _falls_count: int = 0  ## which way they fall is another each time
var _rig: Rig  ## null if the data has no model (then the coloured capsule shows)
var coins: float = 0.0  ## what they carry; earn "wage" per hour of work; whoever searches them takes it
var following := false  ## a friend asked to come along (dialogue "Come with me.")
var sparring := false  ## friendly fight: attacks you, but no grudge, nobody dies, nobody helps
var _last_talk_minutes: float = -1.0  ## game minutes of the last conversation with the player
var _bark_left: float = 0.0
var _bubble_left: float = 0.0
var _attack_kind := "punch"  ## "punch" | "grab" | "knockdown" (src/sim/social.gd attack_kind)
var _barks: Dictionary = {}
var _bubble: Label3D  ## speech bubble for passing lines
var _pose_wait := 0.0  ## seconds since a mid-distance pose (NEAR..FAR)
var real_name: String  ## generated people show "Stranger" until they introduce themselves
var last_seen_minutes: float = -1.0  ## when the player last saw them (for the map); -1 = never
var last_spoke_msec: int = -1  ## real time of their last line to the player (the talk button lists them)
var known: Array[String] = []  ## what the player has SEEN of them ("rough", "fisher"...): shown over their head
# Living sim (src/sim/living.gd) state: their island, job, money troubles and a diary of their days.
var island := ""
var role := ""
var traits: Dictionary = {}
var debts: Dictionary = {}  ## {creditor id: coins}
var life_log: Array = []  ## [{"minutes", "text", "with"}]
var ate_day := -1
var wage_due := 0.0  ## earned, not yet paid: their island pays with the next heartbeat (world_gen._live_batch)
var worked_hours := -1.0  ## hours they were at work in a jump of time, for the next heartbeat (-1 = time didn't jump)
var born_weapon := ""  ## what their trade gave them: with something else in hand they keep that (csharp/Sim/Met.cs)
var _healing := 0.0
var wage_factor := 1.0  ## how much a wage is worth on their island (Ledger wealth), set by world_gen.gd
var produces := ""  ## "fish" / "crops": what their work makes (Living sells it)
var goods: Dictionary = {}
var family: Array = []  ## ids of their family (partner or sibling): they share a name, a home, and grudges
var faction := ""  ## faction id they serve (src/sim/factions.gd), "" = none
var navigation := 0.0  ## navigator skill 0..1 (0 = not a navigator): hire them and the sea's dangers shrink
var power := 1.0  ## ADR-005: one scale with you and every crew (an ordinary person 1, a famous pirate hundreds): scales hits both ways
const Order := preload("res://src/sim/order.gd")
const Combat := preload("res://src/sim/combat.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
const Overhead := preload("res://src/view/overhead.gd")
const Progression := preload("res://src/sim/progression.gd")
const Weapons := preload("res://src/view/weapons.gd")
const Fighter := preload("res://src/view/npcs/fighter.gd")
const Glint := preload("res://src/view/glint.gd")
const Quarrels := preload("res://src/view/quarrels.gd")
const Mortal := preload("res://src/view/npcs/mortal.gd")
const Bag := preload("res://src/view/npcs/bag.gd")
const Chore := preload("res://src/view/npcs/chore.gd")
const Transit := preload("res://src/view/transit.gd")
var TalkActs: GDScript = load("res://src/view/talk_acts.gd")  ## (load: it preloads scripts that preload this one)
var fighter: Fighter  ## how they fight: made with the first fight
var _blow_mult := 1.0  ## how hard the blow under way is meant (their style's row)
## ADR-008: what they fight with, and what runs out: parries and guard (how many and how much by their rank).
var weapon := ""  ## an item id from data/items.json ("" = fists), drawn when they fight
var _parries_used := 0
var _parry_clock := 0.0
var _guard_used := 0.0
var _guard_wait := 0.0
var _gun_wait := 0.0  ## loading
var aboard := false  ## sailing with the player: not in the world, not on any island
var home_island := ""
var last_seen_pos := Vector3.ZERO
const SEEN_RANGE := 25.0
const WANTED_KEEN := 300000.0  ## bounty (coins) at which a soldier is as keen as can be to catch you
const FAR := 35.0  ## further than this from the player: not drawn, not animated (cheap; households made towns crowded)
var _far := FAR  ## FAR, or what Settings chose
const NEAR := 26.0  ## people nearer than this cast shadows

@onready var _model: Node3D = $Model
@onready var _body: MeshInstance3D = $Model/Body
@onready var _fist: Node3D = $Model/Fist
@onready var _label: Label3D = $Label


func _ready() -> void:
	floor_max_angle = Slope.max_walk_rad()
	_stats = stats if not stats.is_empty() else Data.load_json(stats_path)
	id = _stats.id
	real_name = _stats.name
	display_name = _stats.name
	_actions = Data.shared(_stats.actions).actions
	if _stats.has("dialogue"):
		dialogue = Data.shared(_stats.dialogue)
	talk = _stats.get("talk", {})
	_routine = _stats.get("routine", [])
	coins = float(_stats.get("coins", 10))
	island = _stats.get("island", "")
	role = _stats.get("role", "")
	traits = Traits.complete(_stats.traits, real_name, role)  # + the extra traits from data/traits.json
	power = float(_stats.get("power", Combat.person_power(role, traits, str(id) + real_name)))
	weapon = made_well(str(_stats.get("weapon", Combat.npc_weapon(role, str(id) + str(_stats.name)))))
	born_weapon = weapon
	_own_power = power
	memory.insult_scale = Traits.insult_scale(traits)  # proud people feel insults more (src/sim/traits.gd)
	produces = _stats.get("produces", "")
	faction = _stats.get("faction", "")
	navigation = float(_stats.get("navigation", 0.0))
	family = _stats.get("family", [])
	for relative: String in family:
		memory.remember("family", relative, 40.0)  # (a loaded save replaces memory with what was saved)
	_barks = _stats.get("barks", {})
	_bubble = Speech.make(2.55)
	add_child(_bubble)
	health = Health.new(int(_stats.max_health))
	_home = global_position
	_color = Color(_stats.color)
	_material = _body.get_surface_override_material(0).duplicate()  # own copy: flashes don't recolor everyone
	_material.albedo_color = _color
	_body.set_surface_override_material(0, _material)
	if not defer_model:
		ensure_model()
	_label.fixed_size = true  # like the bubble: readable, never huge
	_label.pixel_size = 0.0006
	Overhead.hold(_label)
	_refresh_name()
	_update_label()


## The 3D person (skeleton, outfit, animations) is the heavy part of a character: ~720 named people kept one each
## all the time (2026-12-06 performance pass). World people far away drop it (drop_model) and get it back when they
## wake near you (ensure_model): name, memory, routine and everything else stay on the light body all along.
var far_people_range := 0.0  ## > 0: world people (set by world_gen): models made later get its draw distance
var defer_model := false  ## set before add_child: start without the model (world_gen makes it when you come near)
var _overlay: StandardMaterial3D = null


static var _model_frame := -1


func has_model() -> bool:
	return _rig != null or str(_stats.get("model", "")) == ""


## What they look like and wear now.
func own_look() -> Dictionary:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var home := home_island if aboard else island
	var look := Looks.of_stats(_stats, gen.culture_of(home) if gen and gen.has_method("culture_of") else "", gen.ways_of(home) if gen and gen.has_method("ways_of") else {})
	return load("res://src/view/tricks.gd").stripped(look) if has_meta("stripped") else look


func ensure_model() -> void:
	if has_model() or not is_inside_tree():
		return
	var look := own_look()
	_rig = Rig.attach(_model, look)
	if not _rig:
		return
	manner = Manner.new(str(name), traits, role, float(look.shape.sliders.get("old", 0.3)))
	if _overlay == null:
		# Flashes (hit, windup warning) become a see-through tint over the whole model; invisible at rest.
		_color = Color(1, 1, 1, 0)
		_overlay = StandardMaterial3D.new()
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlay.albedo_color = _color
		_material = _overlay
	if far_people_range > 0.0:  # world people: no shadow of their own (rig.shadows turns it on near you), not drawn far
		_rig.shadows(false)
		_rig.body.DrawRange(far_people_range)
	_label.modulate = Color(_stats.color).lightened(0.4)  # keep each character's colour somewhere
	_tinted = false
	_wear_tint()
	_draw_weapon()


var _tinted := false


## The tint layer draws the whole body a second time, so it is worn only while a flash shows.
func _wear_tint() -> void:
	var on := _overlay.albedo_color.a > 0.01
	if on == _tinted:
		return
	_tinted = on
	_rig.overlay(_overlay if on else null)


func drop_model() -> void:
	if _rig == null or knocked_out:
		return  # (somebody lying there keeps their pose)
	pastime.stop(self)
	_model.remove_child(_rig.body)
	_rig.body.queue_free()
	_rig = null
	_held = "?"


## Hidden names (generated people): "Stranger" until they've introduced themselves.
func _refresh_name() -> void:
	var hidden: bool = _stats.get("hidden_name", false) and not memory.has("introduced")
	display_name = tr("Stranger") if hidden else real_name


func _physics_process(delta: float) -> void:
	if _rig == null and not has_model() and _model_frame != Engine.get_physics_frames():
		_model_frame = Engine.get_physics_frames()
		ensure_model()  # (woken some other way than world_gen: crew, a squad, getting up; one body a step, so ten don't cost a hitch)
	if not global_transform.is_finite():  # (seen in a game log, 2027-01-02, cause unknown: the screen broke. Back home, and say what they were doing)
		push_warning("%s became not-a-number: action %s, velocity %s, home %s, transform %s" % [name, action, velocity, _home, global_transform])
		global_transform = Transform3D(Basis(), _home if _home.is_finite() else Vector3.ZERO)
		velocity = Vector3.ZERO
	if global_position.y < -65.0:  # a hole in the ground: back up through it, right there
		var gen_ := get_tree().get_first_node_in_group("world_gen")
		push_warning("%s fell through the world at %s" % [name, global_position])
		global_position.y = maxf(gen_.terrain.terrain.height(global_position.x, global_position.z), -1.4) + 0.4 if gen_ and gen_.get("terrain") and gen_.terrain.terrain else _home.y
		velocity = Vector3.ZERO
	_be_counted()
	if _walk != null and _worked_in != Engine.get_physics_frames():  # (one list for everybody: whoever comes first asks for all)
		_worked_in = Engine.get_physics_frames()
		_walk.work_off(Time.get_ticks_msec() / 1000.0, _is_blocked)
	# In the middle of a long step there is nothing to decide, unless something has just happened to them.
	if _stride > 1 and (Engine.get_physics_frames() + get_index()) % _stride != 0 and action == "idle" and _stagger_left <= 0.0 and _windup_left <= 0.0 and _scared_left <= 0.0 \
			and not knocked_out and not given_up and not following and attention.aside == Vector3.ZERO:
		return
	_stride = _long_step()
	if _stride > 1:
		if (Engine.get_physics_frames() + get_index()) % _stride != 0:
			return
		delta *= _stride
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_recover(delta)
	if breath < 100.0 or _heal_wait > 0.0 or _down_left > 0.0 or scaling.active or velocity.x * velocity.x + velocity.z * velocity.z > 25.0:
		_breathe(delta)
	_bubble_left -= delta
	_bubble.visible = _bubble_left > 0.0 and _heard_from_here()
	attention.tick(self, delta)
	if _scared_left > 0.0:
		_scared_left -= delta
		if _scared_left <= 0.0:
			fright = null
	if pastime.seated or _abed or hidden != null:  # on a bench, in bed or in the hay: the body does it all, the physics has nothing to do
		velocity = Vector3.ZERO
		_think_left -= delta
		if _think_left <= 0.0:
			_think_left = THINK_INTERVAL
			_think()
		_animate()
		return
	var surface: float = _surface_here()
	swimming = global_position.y < surface - (1.1 if swimming else 1.3)  # deep water: they float (chest deep), like you (a body: bodies.gd)
	_afloat = _tire(delta) if swimming else maxf(_afloat - delta * 4.0, 0.0)
	if dead:
		return
	if _vault.tick(self, delta):
		_animate()
		return
	if scaling.tick(delta):
		return
	var deep := surface - global_position.y if surface > -INF else 0.0
	var surf := Vector3.ZERO  # the surf round their legs: it shoves them, and a breaker throws them over (as it does you)
	if deep > 0.08 and not swimming and is_on_floor():
		surf = Player.surf_on(global_position, deep)
		if surf.z > 0.0 and _stagger_left == 0.0 and not knocked_out:
			velocity += Vector3(surf.x, 1.2, surf.y) * 1.8
			_stagger_left = 1.6
			_windup_left = 0.0
			if _rig:
				_rig.once("Hit_B", 1.4)
			remark("breaker")
	if swimming and chore.get("under", false):
		velocity.y = clampf((float(chore.floor) + 0.4 - global_position.y) * 2.0, -1.6, 1.6)  # down to what lies there (chore.gd dive)
	elif swimming:
		velocity.y = clampf((surface - 1.3 - global_position.y) * 5.0, -3.0, 3.0)
	elif not is_on_floor():
		velocity += get_gravity() * 2.0 * delta

	var move := Vector3.ZERO
	var calm := action in ["idle", "approach", "follow", "seek_talk", "watch"]
	if _windup_left > 0.0:
		# Committed to the punch: getting hit doesn't cancel it, so dodging is the answer.
		_windup_left -= delta
		if _windup_left <= 0.0:
			_finish_attack()
		elif fighter:
			move = fighter.during(delta)
	elif _stagger_left == 0.0:
		_think_left -= delta
		if _think_left <= 0.0:
			_think_left = THINK_INTERVAL
			_think()
			if pastime.seated or _abed or hidden != null:
				return
		move = _act() if not given_up else Mortal.led_way(self)
		if deep > 0.05:
			move = _in_water(move, deep, calm)
		else:
			_wants_ashore = false
		if action == "idle":
			move *= _pace  # about their day: their own pace, hurrying in the rain, slower uphill
		if attention.aside != Vector3.ZERO and calm:
			move = attention.aside * float(_stats.move_speed) * 0.55
		elif calm or action == "flee":
			move = _around(move)
		var wish := move
		if (calm or action == "flee") and attention.aside == Vector3.ZERO and not on_a_deck():  # (a fight has its own footwork)
			move = _flow(move, delta, calm)
		# (Half a guess of a way, or a wide turn on a narrow dock, walked them off its side into the sea.)
		if move.length_squared() > 0.04 and (_off_the_edge(move.normalized()) or _off_the_edge(Vector3(velocity.x, 0.0, velocity.z).normalized())):
			move = Vector3.ZERO if _off_the_edge(wish.normalized()) else wish * 0.5
			velocity = Vector3(0.0, velocity.y, 0.0)
		var free_roam := action == "idle" or given_up or following or sparring or fetching != null or action in ["fight_foe", "run_errand", "search", "obey", "chore"] or hunts or pastime.kind != "" or _scared_left > 0.0 or not _night.is_empty()
		var leash := LEASH * 3.0 if action == "attack_player" else LEASH  # a fight is chased further
		if _wants_ashore:
			free_roam = true
		if winded:
			move *= float(Bag.cfg().wind.slow)
		if move.length_squared() > 9.0 and not winded and action in ["flee", "attack_player", "fight_foe", "run_errand", "search", "follow", "obey"] and is_on_floor():
			_leap_over(move)
		if is_on_floor() and not swimming and not on_a_deck() and not has_meta("transit"):
			var climb: Vector3 = scaling.steer(delta, move)
			if climb.is_finite():
				move = climb
				free_roam = true
		if not free_roam and _flat(global_position - _home).length() > leash and move.dot(global_position - _home) > 0.0:
			move = Vector3.ZERO  # leash: don't wander further from home

	_slope_up = 0.0
	if is_on_floor() and move.length_squared() > 0.01:
		var n := get_floor_normal()
		_slope_up = -n.dot(move.normalized()) / maxf(n.y, 0.2)
		move *= Slope.factor(n, move)  # steep ground slows a walker going up it
	var quick := fighter != null and (fighter.hop_left > 0.0 or fighter._dash_left > 0.0)  # a spring or a lunge is off at once
	var grip := (7.0 if calm else (40.0 if quick else 16.0)) * delta  # nobody goes from standing to walking in a blink, or jitters in a fight
	var along := Vector2(velocity.x, velocity.z).move_toward(Vector2(move.x, move.z), grip * 1.4)  # (not each axis by itself: the
	if _air != Vector3.ZERO:  # (in the middle of a leap nobody steers)
		if is_on_floor() and velocity.y <= 0.1 or swimming or _stagger_left > 0.0:
			_air = Vector3.ZERO
		else:
			along = Vector2(_air.x, _air.z)
	velocity.x = along.x                                    # first step then points askew, into the wall they stand by, for ever)
	velocity.z = along.y
	# Standing still on the ground there is nothing to work out, and the physics step is the dear part of a crowd.
	# Anything that moves them (a push, a teleport, ground going away under a jump) changes velocity or position.
	if not (is_on_floor() and global_position == _rest_at and velocity.x == 0.0 and velocity.z == 0.0 and velocity.y <= 0.0 and not swimming and surf == Vector3.ZERO):
		var carried := Player.water_flow(global_position) if swimming else Vector2(surf.x, surf.y)  # a river or the current carries a swimmer
		velocity.x += carried.x
		velocity.z += carried.y
		velocity *= _stride
		var down := -velocity.y
		var was_up := not is_on_floor()
		move_and_slide()
		velocity /= _stride
		if was_up and down > 15.0 and is_on_floor():
			Mortal.landed(self, down, 19.6)
			if dead:
				return
		velocity.x -= carried.x
		velocity.z -= carried.y
		_rest_at = global_position
	_carry(delta)
	_animate()


## Nobody swims for ever: after some minutes they tire, and then the sea has them (as it has you).
func _tire(delta: float) -> float:
	var sea: Dictionary = Mortal.Mercy.cfg().sea
	if _afloat > float(sea.tires):
		_mending -= float(health.maximum) / float(sea.sinks) * delta
		if _mending <= -1.0:
			health.current = maxi(health.current + int(_mending), 0)
			_mending -= int(_mending)
			if health.current == 0:
				_die("sea")
	return _afloat + delta


const Vault := preload("res://src/view/vault.gd")
var _vault := Vault.new()
var _vault_wait := 0
var scaling: RefCounted = preload("res://src/view/npcs/scaling.gd").new(self)  ## up walls and cliffs, and down again
var _wants_ashore := false
var _ashore := Vector3.ZERO  ## the way to the nearest land, for somebody in the water
var _ashore_left := 0.0


## Somebody who runs goes over what is low instead of round it: straight at whoever they are after, or on the way they flee.
func _leap_over(move: Vector3) -> void:
	_vault_wait -= 1
	if _vault_wait > 0:
		return
	_vault_wait = 6
	if scaling._on_a_building(global_position) or action == "flee" and global_position.y < 4.0:
		var far := _over_the_gap(move)
		if far.is_finite() and leap(far):
			_vault_wait = 40
			return
	var dir := move
	if action in ["attack_player", "fight_foe"]:
		var to: Node3D = _player() if action == "attack_player" else foe
		if is_instance_valid(to) and _flat(to.global_position - global_position).length() > 2.6 and absf(to.global_position.y - global_position.y) < 1.5:
			dir = _flat(to.global_position - global_position)
	if _vault.start(self, dir, move.length()):
		_face(dir)
		_vault_wait = 40
		if _rig:
			_rig.once("jump_running", _vault._time)


## In the water: it holds the legs back, those with nothing to do there step up out of the surf, and a swimmer makes for the
## nearest land (the routes know only dry ground: they used to float on the spot for ever).
func _in_water(move: Vector3, deep: float, calm: bool) -> Vector3:
	_wants_ashore = false
	if not knocked_out and _haul_out():
		return Vector3.ZERO
	if not swimming:
		move *= lerpf(1.0, 0.45, clampf(deep / 1.3, 0.0, 1.0))
	# (Somebody with somewhere to be, standing in the shallows under a dock with no way up from there: out by the beach first.)
	var no_way := not swimming and action in ["obey", "run_errand", "follow"] and _goal_left > 2.0 and move.length_squared() < 0.04
	if no_way:
		_out_first = 2.0
	_out_first -= get_physics_process_delta_time() * _stride
	if _out_first > 0.0 and not knocked_out and deep >= 0.12:
		move = Vector3.ZERO
		_give_up_until = 0.0
		_route_goal = Vector2(INF, INF)
	elif knocked_out or not calm or action in ["follow", "chore"] or fetching or (deep < 0.12 and not swimming):
		return move
	_ashore_left -= get_physics_process_delta_time() * _stride
	if _ashore_left <= 0.0:
		_ashore_left = 2.5
		_ashore = _way_ashore()
	if _ashore == Vector3.ZERO or (not swimming and move.length_squared() > 0.2):
		return move
	_wants_ashore = true
	_face(_ashore)
	return _ashore * float(_stats.move_speed) * (0.6 if swimming else 0.5)


var _out_first := 0.0  ## seconds they still make for the beach before they ask for a way again


## In the water against the side of a dock (or a low quay) that leads where they are going: hands on the edge, and up.
func _haul_out() -> bool:
	if not is_on_wall() or not action in ["obey", "run_errand", "follow"] or scaling.goal.y < global_position.y + 0.6 or has_meta("carries"):
		return false
	var into := -_flat(get_wall_normal()).normalized()
	var p := global_position + into * 0.8
	var space := get_world_3d().direct_space_state
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.6, p + Vector3.UP * 0.5, 1, [get_rid()]))
	if top.is_empty() or top.normal.y < 0.8 or top.position.y - global_position.y > 2.1:
		return false
	var over := Vector3(global_position.x, top.position.y + 0.9, global_position.z)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, over, 1, [get_rid()])).is_empty() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(over, top.position + Vector3.UP * 0.9, 1, [get_rid()])).is_empty():
		return false  # (planks over their head, or a rail: no way up here)
	Transit.go(self, [Transit.leg(top.position + Vector3.UP * 0.05, "climb")])
	return true


func _way_ashore() -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		return Vector3.ZERO
	var ground: RefCounted = gen.terrain.terrain
	for r: float in [3.0, 6.0, 12.0, 24.0, 48.0, 96.0]:
		var best := Vector3.ZERO
		var high := -INF
		for k in 16:
			var dir := Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0))
			var p := global_position + dir * r
			var h: float = ground.height_fast(p.x, p.z) - maxf(ground.water_at(p.x, p.z), -0.4)
			if h > 0.7 and h > high and h < 4.0 + r * 0.5:
				high = h
				best = dir
		if best != Vector3.ZERO:
			return best
	return Vector3.ZERO


var _stride := 1  ## how many physics steps they take in one
static var _worked_in := -1  ## the physics frame the walk map's open questions were last asked in


## Somebody about their day whom you can't see walks in steps three times as long, three times as seldom (and twice, where they are so
## far off that the step is a pixel): the same way at the same pace, for a third of the work.
func _long_step() -> int:
	if not BRISK or action != "idle" or swimming or knocked_out or given_up or _stagger_left > 0.0 or _windup_left > 0.0 or _scared_left > 0.0 or not is_on_floor() or following or has_meta("marching") or has_meta("on_ship") or fetching != null or _vault.active:
		return 1
	if attention.aside != Vector3.ZERO or velocity.length_squared() > 16.0:
		return 1
	var d := global_position.distance_squared_to(_player().global_position)
	if d > 25.0 and velocity == Vector3.ZERO and global_position == _rest_at:
		return 3  # standing about: twenty times a second is soon enough to set off
	return 3 if _unseen and d > 64.0 else (2 if d > 480.0 else 1)


## Twice a second: what is going on, and what to do about it.
const Spans := preload("res://src/sim/spans.gd")


func _think() -> void:
	var t0 := Spans.start()
	_think_()
	Spans.add("think " + str(name) if Spans.on else "", t0)


func _think_() -> void:
	var eye := get_viewport().get_camera_3d()
	_unseen = eye != null and not eye.is_position_in_frustum(global_position + Vector3.UP * 0.9) and not eye.is_position_in_frustum(global_position + Vector3.UP * 1.7)
	if has_meta("new_coat") and _unseen and _rig:
		remove_meta("new_coat")
		drop_model()
		ensure_model()
	_far = Settings.people_distance()  # (Settings "people_distance": how far people are drawn and animated)
	_update_routine()
	if given_up:
		Mortal.kneeling(self, THINK_INTERVAL)
		if given_up:
			return
	if hidden != null:
		_stay_hidden()
		return
	_share_rumors()
	_social_tick()
	_deed_tick()
	var me := _player()
	var d := global_position.distance_to(me.global_position)
	var gen := get_tree().get_first_node_in_group("world_gen")
	var sky: Node = gen.get_node_or_null("Sky") if gen else null
	_rain_here = float(sky.rain_now) if sky else 0.0
	var clock := get_node_or_null("/root/World")
	var hour: float = clock.clock.hour() if clock else 12.0
	if d < 30.0:
		attention.think(self, THINK_INTERVAL, me)
	var spare: bool = action == "idle" and not knocked_out and fetching == null and doing != "sleep" and doing != "" and not following and task == "" and not has_meta("on_ship") and not has_meta("marching") and not has_meta("leads") and not (has_meta("outing") and get_meta("outing").get("stay", false)) and d < 70.0 and attention.aside == Vector3.ZERO
	pastime.think(self, THINK_INTERVAL, spare, hour)
	var chosen := Brain.choose(_actions, sense(), talk.get("goals", {}).get(goal, {}).get("boost", {}))
	if chosen == "approach" and attention.company_enough(THINK_INTERVAL):
		chosen = "idle"  # a friend says hello; they don't stay glued to you
	if sparring:
		chosen = "attack_player"
	elif following and not chosen in ["help_player", "flee", "seek_talk"]:
		chosen = "follow"
	elif fetching and not chosen in ["flee", "attack_player"]:
		chosen = "fetch_body"
	# (a quarrel of their own comes before you, unless you are right on them and they were after you)
	if not sparring and not (chosen == "attack_player" and d < 4.0):
		if hunts:
			chosen = "attack_player"
		elif has_meta("errand") and is_instance_valid(get_meta("errand")) and not chosen in ["flee", "attack_player"]:
			chosen = "run_errand"
		elif is_instance_valid(foe) and foe.get("hidden") == null and (not foe.out_of_it() or foe.given_up and _no_quarter(foe)):
			chosen = "fight_foe"
		elif is_instance_valid(fright) and not fright.get("knocked_out"):
			chosen = "flee"
	if has_meta("leads") and chosen in ["approach", "watch", "seek_talk"]:
		chosen = "idle"
	if has_meta("order_at") and not chosen in ["fight_foe", "flee", "attack_player"]:  # your orders (src/view/command.gd)
		chosen = "obey"
	if has_meta("search") and chosen in ["idle", "approach", "watch", "seek_talk"]:  # (they heard or saw something: stealth.gd)
		chosen = "search"
	if has_meta("spoils") and not chosen in ["fight_foe", "attack_player", "flee", "block"]:  # the one they beat lies there
		var fallen: Variant = get_meta("spoils")
		remove_meta("spoils")
		if is_instance_valid(fallen) and fallen.out_of_it() and not fallen.gone and global_position.distance_to(fallen.global_position) < 14.0:
			Chore.start(self, "loot", fallen)
	if not chore.is_empty() and not chosen in ["fight_foe", "attack_player", "block", "flee", "obey", "run_errand"] or not chore.is_empty() and chore.pressing:
		chosen = "chore"
	elif float(health.current) < float(health.maximum) * float(Bag.cfg().heal.below) and _sees_to_wounds(chosen, d):
		chosen = "chore"
	elif chosen == "flee" and _hides():
		chosen = "chore"
	if chosen in ["attack_player", "block"]:  # first they say what it is about (src/view/quarrels.gd)
		var first := Quarrels.before(self, d)
		if first != "":
			chosen = first
	elif has_meta("quarrel") and action != "warn":
		remove_meta("quarrel")
	_set_action(chosen)
	_bear_themselves(hour, d < _far)


## Dead, bound, or on their knees: nobody to fight any more.
func out_of_it() -> bool:
	return knocked_out or given_up


## Somebody has given in to them: do they strike on? Only one who was sent to kill, or the cruel (by their nature, always the same).
func _no_quarter(whom: Node3D) -> bool:
	if get_meta("deed", "") == "kill":
		return true
	return not Mortal.Mercy.spares(traits, str(get_meta("wants", {}).get("nature", "")), str(name) + str(whom.name))


## Their character, their state and the hour show in how they walk, stand and look (src/view/people/manner.gd).
func _bear_themselves(hour: float, seen: bool) -> void:
	if manner == null or _rig == null or knocked_out:
		return
	var gen_ := get_tree().get_first_node_in_group("world_gen")
	var times: float = preload("res://src/sim/times.gd").weight(gen_.times_of(island)) if gen_ and gen_.has_method("times_of") else 0.0
	_pace = manner.pace(_rain_here, _slope_up, hour, times)
	if not seen:
		return
	var fighting := action in ["attack_player", "fight_foe", "block"]
	var danger := action == "flee" or _scared_left > 0.0
	var duty := role == "soldier" and doing == "work"
	var hurt := 1.0 - float(health.current) / float(health.maximum)
	_breath = clampf(_breath + (0.10 if Vector2(velocity.x, velocity.z).length() > 3.0 or fighting else -0.06), 0.0, 1.0)
	_rig.manner("crouch_walk" if crouched else manner.gait(hurt, hour, duty), manner.rest(danger, needs.rest, duty, ("gun" if has_gun() else ("blade" if _blade() != {} else "fists")) if fighting else ""),
		_breath, get_node("/root/World").wind * (0.0 if _under_roof() else 0.7))
	var f := manner.face(memory.opinion_of("player") if attention.at == _player() and attention.left > 0.0 else 0.0, danger, fighting, pastime.kind == "chat", hurt, times)
	_rig.mood(f[0], f[1], f[2], f[3])


var _roof_at := Vector3.INF
var _roofed := false


## In a house? (Asked again only a step further on: it looks through every house about, and thirty people think at once.)
func _under_roof() -> bool:
	if _roof_at.distance_squared_to(global_position) > 1.0:
		_roof_at = global_position
		_roofed = get_node("/root/Errands").house_at(global_position) != null
	return _roofed


var _breath := 0.0  ## out of breath, 0..1
var _rain_here := 0.0  ## how hard it rains (read from the sky every think): they hunch and hurry
var _surface_was := -INF
var _dry_at := Vector3.INF  ## where they last stood on dry ground (the water check is skipped until they move off it)


## The water's surface under them (-INF: certainly dry). Someone standing on dry ground stays dry until they walk
## 2 m: the surface (lakes, rivers, swell, ripples) is the dear question in a crowd, asked 60 times a second each.
func _surface_here() -> float:
	var p := global_position
	if p.y >= 200.0:
		return -INF
	if not swimming and is_on_floor():
		if _flat(p - _dry_at).length_squared() < 4.0 and absf(p.y - _dry_at.y) < 0.5:
			return -INF
		if _stride == 1 and (Engine.get_physics_frames() + get_index()) % 4 != 0:  # (feet on the ground: fifteen times a second tells them soon enough)
			return _surface_was
	var s := Player.water_surface(p)
	_surface_was = s
	_dry_at = p if not swimming and is_on_floor() and p.y > s + 0.6 else Vector3.INF
	return s


# ---------------------------------------------------------------- other people about

static var _crowd := {}  ## 4 m cell -> who is awake there (listed anew every third physics frame; how near they are is asked live)
static var _crowd_next := {}
static var _crowd_frame := -1


var _counted_in := -1


func _be_counted() -> void:
	var f := Engine.get_physics_frames()
	f -= f % 3
	if f == _counted_in:
		return
	_counted_in = f
	if f != _crowd_frame:
		_crowd = _crowd_next
		_crowd_next = {}
		_crowd_frame = f
	var cell := Vector2i(floori(global_position.x / 4.0), floori(global_position.z / 4.0))
	if _crowd_next.has(cell):
		_crowd_next[cell].append(self)
	else:
		_crowd_next[cell] = [self]


## Who is awake within `reach` metres (4 at most).
func neighbours(reach: float) -> Array:
	var out: Array = []
	var at := Vector2i(floori(global_position.x / 4.0), floori(global_position.z / 4.0))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for o: Variant in _crowd.get(at + Vector2i(x, z), []):
				if is_instance_valid(o) and o != self and o.is_inside_tree() and o.global_position.distance_squared_to(global_position) < reach * reach:
					out.append(o)
	return out


## Round whoever is in the way instead of into them: on the side they are not on, else on the right.
var _push := 0.0  ## to the right (or left) of where they were going, as last worked out


func _around(move: Vector3) -> Vector3:
	var speed := move.length()
	if speed < 0.2:
		return move
	var dir := move / speed
	var right := dir.cross(Vector3.UP)
	if BRISK and (Engine.get_physics_frames() + get_index()) % 3 != 0:  # (twenty times a second is soon enough to step round somebody)
		return move if _push == 0.0 else (dir + right * clampf(_push * 1.25, -1.1, 1.1)).normalized() * speed
	var push := 0.0
	var people := neighbours(2.4)
	var me := _player()
	if action == "idle" and me and me.global_position.distance_squared_to(global_position) < 5.8:
		people.append(me)
	for o: Node3D in people:
		if o.get("knocked_out") == true or o == pastime.partner:
			continue
		var to := _flat(o.global_position - global_position)
		var ahead := dir.dot(to)
		if ahead < -0.15 or ahead > 2.3:
			continue
		var off := right.dot(to)
		var need := 0.92 - absf(off)
		if need > 0.0:
			push += (-signf(off) if absf(off) > 0.06 else 1.0) * need * (1.0 - ahead / 2.8)
	_push = push
	if push == 0.0:
		return move
	return (dir + right * clampf(push * 1.25, -1.1, 1.1)).normalized() * speed


## How a body goes where it wants (developer, 2026-12-29: "retune NPC movement overall"): round a corner in a curve, not
## on a point; slow into a sharp turn; easing up as they get there.
const TURN_CALM := 4.2  ## radians a second about their day
const TURN_URGENT := 8.0  ## fleeing, chasing
var _goal_left := INF  ## how far what they are walking to still is (as of _walked_frame)


func _flow(move: Vector3, delta: float, calm: bool) -> Vector3:
	var speed := Vector2(move.x, move.z).length()
	var going := Vector3(velocity.x, 0.0, velocity.z)
	if speed < 0.05 or _aside_left > 0.0:
		return move
	var want := Vector3(move.x, 0.0, move.z) / speed
	var out := want
	if going.length_squared() > 0.16:
		var now := going.normalized()
		var off := now.signed_angle_to(want, Vector3.UP)
		var turn := (TURN_CALM if calm else TURN_URGENT) * delta
		out = now.rotated(Vector3.UP, clampf(off, -turn, turn))
		speed *= clampf(0.45 + 0.55 * out.dot(want), 0.45, 1.0)
	if calm and Engine.get_physics_frames() - _walked_frame <= 1 + _stride:
		speed *= clampf(_goal_left / 1.3, 0.45, 1.0)
	if calm and (-global_basis.z).dot(want) > 0.85:  # (they face where they walk: then along the curve)
		_face(out)
	return out * speed


var _still_yaw := INF
var _unseen := false  ## out of the camera's view, as of the last think
static var BRISK := true  ## (tests/probe_crowd.gd switches it off to compare)


func _animate() -> void:
	if not _rig:
		return
	var me := _player()
	var d := global_position.distance_to(me.global_position)
	var far := d > _far
	# Standing quietly, some way from you, nothing here changes: told to the body 15 times a second instead of 60.
	if not far and _stride < 3 and d > 6.0 and action == "idle" and _model.visible and velocity == Vector3.ZERO and rotation.y == _still_yaw and not swimming and not knocked_out \
			and (Engine.get_physics_frames() + get_index()) % 4 != 0:
		return
	# Behind your back (asked twice a second), 6 m off or more, about their day: the same, they walk on by themselves.
	if not far and _stride == 1 and BRISK and _unseen and d > 6.0 and action == "idle" and _model.visible and not swimming and not knocked_out and (Engine.get_physics_frames() + get_index()) % 4 != 0:
		return
	# Walking about their day in view, 6 m off or more: speed and heading every step, the rest (hands, eyes, how they hold themselves) 15 times a second.
	if not far and _stride == 1 and BRISK and d > 6.0 and action == "idle" and velocity != Vector3.ZERO and _model.visible and _model.position.y == 0.0 and not swimming and not knocked_out \
			and not has_meta("carries") and (Engine.get_physics_frames() + get_index()) % 4 != 0:
		_rig.move(velocity, rotation.y, not is_on_floor())
		return
	_still_yaw = rotation.y
	_rig.awake(not far)  # nobody sees it: don't pose the skeleton
	_model.visible = not far and not _in_hay
	_label.visible = not far and hidden == null and _label_shows(d)
	if far:
		return
	_wear_tint()
	_rig.shadows(d <= NEAR)  # only people near you cast shadows (skinned shadows are the costly part of a crowd)
	var speed := Vector2(velocity.x, velocity.z).length()
	var step := get_physics_process_delta_time() * _stride
	if not knocked_out:
		_model.position.y = move_toward(_model.position.y, Player.SWIM_LIFT if swimming and speed > 0.5 else 0.0, step * 3.0)
	_rig.strafe(action in ["attack_player", "fight_foe", "block"])
	_rig.move(velocity, rotation.y, swimming or not is_on_floor())
	_rig.look_at(attention.eyes(self) if d < 26.0 and not (doing == "sleep" and action == "idle") else Vector3.INF, attention.pull)
	if _in_hand() != _held:
		_draw_weapon()
	if task == "dig" and action == "idle" and speed < 0.2:
		_rig.loop("shovel_dig")
		return
	var guarding := action == "block" or (fighter != null and fighter.busy_guard())
	var fighting := action in ["attack_player", "fight_foe"]
	# (on the move in a fight the arms keep the guard of what they hold; standing, the whole body does)
	_rig.stance(("Blocking" if _blade() != {} else "Guard") if guarding else ((("rifle_idle" if _item().get("long", false) else "pistol_idle") if has_gun() else ("one_hand_weapon_idle" if _blade() != {} else "fighting_idle")) if fighting and speed > 0.3 and speed < 4.5
		else ("walk_carry" if has_meta("carries") else "") if has_meta("carries") else ("idle_lantern" if _held == "lantern" and speed > 0.3 else "")))
	if swimming and _rig.body.Busy and _stagger_left == 0.0 and not knocked_out:
		_rig.body.Quit()  # (nobody waits with crossed arms in deep water)
	if swimming:
		_rig.loop("Swim_Fwd" if speed > 0.5 else "Swim_Idle")
	elif given_up:
		if not has_meta("led"):
			Mortal.kneel(self)
		else:
			_rig.loop("Unarmed_Idle")
	elif _dig_left > 0.0:
		_rig.loop("shovel_dig")
	elif doing == "sleep" and action == "idle" and (_abed or (_night.is_empty() and _flat(global_position - _home).length() < 1.2)):
		_rig.loop("sleeping")
	elif action == "watch" and Traits.of(traits, "bravery") < 0.3 and speed < 0.3:
		_rig.loop("Crouch_Idle")  # the timid make themselves small
	elif action == "idle" and pastime.there(self) and pastime.pose(self) != "":
		_rig.loop(pastime.pose(self))
	else:
		_rig.loop("Unarmed_Idle")  # (standing, walking, running: the body works it out from how they really move)


## A name over a head is for reading, not for finding people: close by, or when you look at them.
func _label_shows(d: float) -> bool:
	if d < 3.0:
		return true
	var cam := get_viewport().get_camera_3d()
	return d < 16.0 and cam != null and (-cam.global_basis.z).dot((global_position + Vector3.UP * 1.3 - cam.global_position).normalized()) > 0.985


# ---------------------------------------------------------------- the night

var _night := {}  ## the way to bed: {"steps": [Vector3...], "at": index, "yaw", "raise"}, empty by day
var _abed := false


## At bedtime they go in through their own door and lie down inside; in the morning they come out again.
func _bed_walk(speed: float) -> Vector3:
	if doing == "sleep" and _night.is_empty():
		if _flat(_home - global_position).length() > 1.2:
			return Vector3.INF  # (first home, by the street)
		_night = _way_to_bed()
		if _night.is_empty():
			return Vector3.INF
	var steps: Array = _night.steps
	var i: int = _night.at
	if doing != "sleep":  # morning
		if _abed:
			_abed = false
			var by: Vector3 = steps[steps.size() - 1] - global_position
			global_position += by
			if _rig:
				_rig.body.Free()
				_rig.once("Lie_StandUp", 1.6)
				_rig.body.Shift(by)
		i = mini(i, steps.size() - 1)
		if _flat(steps[i] - global_position).length() < 0.35:
			i -= 1
			_night.at = i
		if i < 0:
			_night = {}
			return Vector3.ZERO
	else:
		if i >= steps.size():
			_lie_abed()
			return Vector3.ZERO
		if _flat(steps[i] - global_position).length() < 0.35:
			_night.at = i + 1
			return Vector3.ZERO
	_night.waited = float(_night.get("waited", 0.0)) + get_physics_process_delta_time() * _stride
	if _night.waited > 25.0:  # something is in the way: sleep where they are
		_night = {"steps": [global_position], "at": 1, "yaw": rotation.y, "raise": 0.0, "bed": global_position}
	var to := _flat(steps[i] - global_position)
	_face(to)
	return to.normalized() * speed * 0.42


func _way_to_bed() -> Dictionary:
	var house: Node3D = null
	var best := 7.0
	for h: Node3D in get_tree().get_nodes_in_group("building"):
		if h.has_meta("half") and h.global_position.distance_squared_to(global_position) < 400.0:
			var half: Vector3 = h.get_meta("half")
			var d := (h.global_transform * Vector3(0, 0, half.z)).distance_to(global_position)
			if d < best:
				best = d
				house = h
	if house == null:
		return {}
	var hf: Vector3 = house.get_meta("half")
	var here := house.global_transform.affine_inverse() * _home
	var place := clampi(roundi((here.z - hf.z - 1.6) / 1.25), 0, 5) * 3 + (0 if absf(here.x) < 0.5 else (1 if here.x > 0.0 else 2))
	var bed := house.get_node_or_null("Bed") as Node3D
	var out := {"steps": [house.global_transform * Vector3(0, 0, hf.z + 0.8), house.global_transform * Vector3(0, 0.1, hf.z - 1.2)], "at": 0, "raise": 0.0}
	if place == 0 and bed:
		var side := 1.0 if bed.position.x < 0.0 else -1.0
		out.steps.append(house.global_transform * Vector3(bed.position.x + side * 0.85, 0.1, bed.position.z + 0.2))
		out.bed = bed.global_transform * Vector3(0, 0.52, 0)
		out.yaw = house.global_rotation.y
	else:  # a mat on the floor, side by side on the right of the door
		var x := minf(1.35 + 0.8 * float(place % 4), hf.x - 0.7)
		out.steps.append(house.global_transform * Vector3(x * 0.6, 0.1, hf.z - 1.5))
		out.bed = house.global_transform * Vector3(x, 0.12, hf.z - 1.45)
		out.yaw = house.global_rotation.y + PI
		out.mat = true
	return out


func _lie_abed() -> void:
	_abed = true
	velocity = Vector3.ZERO
	if not _night.has("bed"):
		return
	var by: Vector3 = _night.bed - global_position
	rotation.y = _night.yaw
	if _rig:
		_rig.move(Vector3.ZERO, rotation.y)
		_rig.body.Shift(by)
		_rig.loop("sleeping")
	global_position += by


# ---------------------------------------------------------------- fear, breath, strength (law 6: whatever you can do)

## Down low, on soft feet (or up again).
func creeps(on: bool) -> void:
	if crouched == on:
		return
	crouched = on
	if _rig and not on:
		_rig.manner("", "", 0.0, Vector2.ZERO)


## A hole in the hay, a thicket: in they go, and nobody who looks for them sees them.
func hide_in(what: Variant) -> void:
	if typeof(what) == TYPE_OBJECT and not is_instance_valid(what):
		return
	_in_hay = typeof(what) == TYPE_OBJECT
	_hid_from = global_position
	hidden = what
	_hidden_left = float(Bag.cfg().hide.seconds)
	_scared_left = 0.0
	fright = null
	velocity = Vector3.ZERO
	_set_action("idle")
	if _in_hay:
		add_collision_exception_with(what)
		global_position = what.global_position + Vector3.UP * 0.15
		Sfx.play(what, "step_grass", 2.0, 0.8)
	else:
		creeps(true)


func _stay_hidden() -> void:
	_hidden_left -= THINK_INTERVAL
	if _in_hay and not is_instance_valid(hidden):
		come_out()
		return
	var me := _player()
	if _hidden_left <= 0.0 or me.global_position.distance_to(global_position) < 2.0 and (me.stealth.tricks.inside == hidden or _hidden_left < float(Bag.cfg().hide.seconds) - 2.0 and not me.stealth.crouched and me.velocity.length() < 0.3):
		var found := _hidden_left > 0.0
		come_out()
		if found:  # (you stand over them: they can't bear it)
			remark("startled")
			scare(me, 4.0)


func come_out() -> void:
	var h: Variant = hidden
	hidden = null
	creeps(false)
	if _in_hay:
		_in_hay = false
		global_position = _hid_from
		reset_physics_interpolation()
		if is_instance_valid(h):
			remove_collision_exception_with(h)
			Sfx.play(h, "step_grass", 2.0, 0.9)


## Running for it, and somewhere to hide on the way, out of sight of whoever they run from: the timid and the clever think of it.
func _hides() -> bool:
	var c: Dictionary = Bag.cfg().hide
	if _heal_wait > 0.0 or following or faction != "" or has_meta("on_ship") or Traits.of(traits, "bravery") > float(c.nerve) and Traits.of(traits, "cunning") < 0.6:
		return false
	_heal_wait = 3.0
	var from: Node3D = fright if is_instance_valid(fright) else _hostile_near(global_position, DANGER_RANGE * 2.0)
	if from == null or from.global_position.distance_to(global_position) < 5.0:
		return false
	for h: Node3D in get_tree().get_nodes_in_group("hideout"):
		var d := h.global_position.distance_to(global_position)
		if d > float(c.reach) or h.global_position.distance_to(from.global_position) < d or h.has_meta("hides") and is_instance_valid(h.get_meta("hides")) and is_same(h.get_meta("hides").hidden, h):
			continue
		if Reach.clear(self, from.global_position + Vector3.UP * 1.6, h.global_position + Vector3.UP * 1.0, [h]):
			continue  # (they would be seen getting in)
		h.set_meta("hides", self)
		return Chore.start(self, "hide", h)
	return false


## Badly hurt, something in the bag to do about it, and room to do it in.
func _sees_to_wounds(chosen: String, d: float) -> bool:
	if _heal_wait > 0.0 or sparring or doing == "sleep" or swimming or has_meta("transit") or has_meta("bandaged") and chosen == "idle":
		return false
	var threat: Node3D = _player() if chosen in ["attack_player", "block"] else (foe if chosen == "fight_foe" else (fright if chosen == "flee" else null))
	_heal_wait = 2.0
	if is_instance_valid(threat) and threat.global_position.distance_to(global_position) < float(Bag.cfg().heal.room):
		return false
	Bag.open(self)
	if Bag.cure(self) == "" or threat == null and Bag.count(self, "bandage") == 0:
		return false
	return Chore.start(self, "mend", null, {"left": float(Bag.cfg().heal.seconds)})


## Their breath: spent by what they do, back when they rest. The same law for everybody: nobody runs, climbs and strikes for ever.
func _breathe(delta: float) -> void:
	_heal_wait = maxf(_heal_wait - delta, 0.0)
	if _down_left > 0.0:
		_down_left -= delta
		if _down_left <= 0.0 and not knocked_out:
			health.invulnerable = false
			if _rig:
				_rig.once("Lie_StandUp", 0.7)
	var c: Dictionary = Bag.cfg().wind
	var fast := Vector2(velocity.x, velocity.z).length_squared() > 25.0
	if not fast and not scaling.active:
		if breath < 100.0:
			breath = minf(breath + float(c.back_fighting if action in ["fight_foe", "attack_player", "block"] else c.back) * delta, 100.0)
			if winded and breath >= float(c.fresh):
				winded = false
		return
	tire(float(c.climb if scaling.active else c.run) * delta)


func tire(much: float) -> void:
	breath = maxf(breath - much, 0.0)
	if breath == 0.0:
		winded = true


var _air := Vector3.ZERO  ## the way a leap of theirs carries them


## A real leap (law 6): off the ground, and through the air as their weight has it, to `to`. False = too far, too high, or no ground to
## leap from. Nobody leaps further than LEAP metres.
const LEAP := 4.6


func leap(to: Vector3) -> bool:
	var flat := _flat(to - global_position)
	if not is_on_floor() or _air != Vector3.ZERO or flat.length() > LEAP or to.y - global_position.y > 1.1 or out_of_it() or has_meta("on_ship"):
		return false
	var pull := 19.6
	var t := clampf(flat.length() / 5.6, 0.34, 0.9)
	var up := (to.y - global_position.y) / t + 0.5 * pull * t
	if up > 9.5:
		return false
	_air = flat / t
	_air.y = 0.0
	velocity = Vector3(_air.x, up, _air.z)
	tire(6.0)
	_face(flat)
	if _rig:
		_rig.once("jump_running" if flat.length() > 0.8 else "jump_start", t)
	return true


## Over a gap in their way (between two roofs, a broken pier), or off the end of a quay with somebody behind them: where to leap to, INF = nowhere.
func _over_the_gap(dir: Vector3) -> Vector3:
	dir = _flat(dir).normalized()
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.9
	var gap := false
	for k in range(1, 9):
		var p := from + dir * (0.5 * k)
		if k == 1 and not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 4.5, 1, [get_rid()])).is_empty():
			return Vector3.INF  # (a wall in the way)
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 2.6, 1, [get_rid()]))
		var ground: bool = not under.is_empty() and under.position.y > global_position.y - 1.2
		if not ground:
			if k == 1 or k == 2 or gap:
				gap = true
				if action == "flee" and k >= 5 and Player.water_surface(p) > -INF and Player.water_surface(p) - (under.position.y if not under.is_empty() else -99.0) > 1.6:
					return Vector3(p.x, global_position.y - 0.5, p.z)  # (into the water, deep enough)
			continue
		if gap and under.normal.y > 0.75:
			return under.position + dir * 0.25
		if not gap and k > 2:
			return Vector3.INF
	return Vector3.INF


## Thrown to the ground (a hammer, a kick, the ground shaking): down for a moment, and while they lie nothing else reaches them, as with
## you. The practised roll up early.
func knock_down() -> void:
	if out_of_it() or _down_left > 0.0 or swimming or has_meta("on_ship"):
		return
	var c: Dictionary = Bag.cfg().floor
	_down_left = float(c.up_early if Combat.rank_index(power) >= int(c.from_rank) and not winded else c.seconds)
	_stagger_left = maxf(_stagger_left, _down_left + 0.5)
	_windup_left = 0.0
	_attack_kind = "punch"
	velocity = Vector3.ZERO
	health.invulnerable = true
	if fighter:
		fighter.hop_left = 0.0
		fighter._dash_left = 0.0
		fighter.guard_left = 0.0
		fighter.left_in_chain = 0
	if _rig:
		_rig.once("Death_B", _down_left)


## They beat somebody: strength learned, as you learn it (data/order.json power.train_share), much from the strong, nothing from the weak.
func grow(foe_power: float) -> void:
	var c: Dictionary = Bag.cfg().grow
	var gain := Order.training(power, foe_power) * float(c.share)
	if gain < 0.05:
		return
	trained = minf(trained + gain, _own_power * float(c.most))
	power = _own_power + trained
	if fighter:
		fighter._for = "?"  # (a better fighter knows more: pick() again)
		fighter.style = ""


## Out of bed at once (a blow, a shot): back on their feet beside it.
func _leap_up() -> void:
	if not _abed:
		return
	_abed = false
	var steps: Array = _night.steps
	global_position = steps[steps.size() - 1]


# ---------------------------------------------------------------- words in passing

var _words: Array = []  ## what this circle has left to say to each other (the first of them keeps it)


## Someone gives you a glance as you pass: a wave, a nod, a word, or a cold look (attention.gd).
func greet_passing(like: float, d: float, roll: float) -> void:
	if action != "idle" or following or aboard or _rig == null:
		return
	var warm := Traits.of(traits, "sociability")
	var free: bool = not pastime.seated and pastime.kind != "chat"
	if Social.is_friend(like):
		if free:
			_rig.gesture("wave_1" if d > 3.5 else "Nod")
		_passing_word()
	elif like <= -15.0:
		if roll < 0.5:
			_passing_word()
	elif roll < 0.15 + 0.6 * warm:
		if free:
			_rig.gesture("Nod")
		if roll < 0.08 + 0.26 * warm:
			_passing_word()


func _passing_word() -> void:
	if _bark_left > 0.0 or knocked_out or fetching != null or action == "flee" or _barks.is_empty() or _someone_talking_near() or _flat(_player().global_position - global_position).length() > BARK_RANGE:
		return
	var world := get_node_or_null("/root/World")
	var vars := Dialogue.template_vars(display_name, memory, world.clock.hour() if world else 12.0, busy_with())
	var line := ""
	if str(_stats.get("dialogue", "")).ends_with("stranger.json") and not _stats.get("set_lines", false):  # world people: the whole pool, no repeats
		var tale := Happenings.gossip(self) if randf() < 0.45 else ""  # what you did here is still talked of
		if tale != "":
			say_line(tale, 4.5, false)
			_bark_left = BARK_COOLDOWN
			return
		var heard := Talk.standing(self)  # now and then, what they've heard about you
		var kind: String = heard if heard != "" and randf() < 0.35 else "bark_" + str(vars.player_feeling)
		var theirs := Talk.their_way(self, kind)
		line = theirs if theirs != "" else Chatter.pick(Talk.pool(kind, [] if kind == heard else _barks.get(vars.player_feeling, [])), Talk.context(self), randf())
	else:
		line = Social.bark(_barks, vars.player_feeling, randf())
	if line != "":
		for key: String in ["player_feeling", "time_of_day", "doing"]:
			vars[key] = tr(vars[key])
		say_line(Dialogue.fill(tr(line), vars), 4.0, false)
		_bark_left = BARK_COOLDOWN


## A word about what just happened (data/lines.json "approached", "shoved", "startled", "blade").
func remark(kind: String) -> void:
	if _bubble_left <= 0.0 and not _someone_talking_near() and can_talk():
		say_line(Talk.line(self, kind), 3.0, false)


## What two or three people say to each other, when you are near enough to overhear it.
func small_talk(circle: Array, _step: int, seconds: float) -> void:
	var near := _flat(_player().global_position - global_position).length()
	var lead: Node3D = circle[0]
	if near > 11.0:
		lead._words = []
		return
	for o: Node3D in neighbours(4.0):
		if o._bubble_left > 0.0 and not o in circle:
			return
	if lead._words.is_empty():
		var gen := get_tree().get_first_node_in_group("world_gen")
		var word: String = gen.get_node("Land").pass_on(self, circle) if gen and gen.has_node("Land") else ""
		lead._words = [word] if word != "" else Talk.exchange(self, near < 6.0)
	if not lead._words.is_empty():
		say_line(str(lead._words.pop_front()), maxf(seconds - 0.2, 2.4), false)


var temper: String:  ## what stands out in them (src/sim/temper.gd)
	get:
		if _temper == "":
			_temper = Temper.of(_stats.get("traits", {}))
		return _temper
var _temper := ""
const Temper := preload("res://src/sim/temper.gd")
const Happenings := preload("res://src/view/happenings.gd")
var _next_word := 0.0


## Something happened in front of them (happenings.gd): they turn to it, do what somebody like them does, and say so.
func react_to(event: String, at: Vector3, who_ := "") -> void:
	if knocked_out or action in ["attack_player", "fight_foe", "block"]:
		return
	var way := Temper.reaction(temper, event)
	attention.look(at + Vector3.UP * 1.2, 3.5)
	learn(Temper.word(temper))  # (now you have seen what they are like)
	var free: bool = not pastime.seated and not _abed
	if free and action == "idle":
		_face(_flat(at - global_position))
		if _rig and str(way[0]) != "":
			_rig.once(str(way[0]), 2.4 if str(way[0]) in ["nervous", "idle_foldarms", "pray", "kneel", "crouch_idle", "help_two_arms", "help_one_arm", "squat_down"] else 0.0)
		var off := _flat(at - global_position)
		if str(way[1]) == "away" and off.length() < 14.0 and role != "soldier":
			var by := Node3D.new()  # (away from the place, whoever did it)
			get_parent().add_child(by)
			by.global_position = at
			scare(by, 3.5)
			get_tree().create_timer(4.0, false).timeout.connect(by.queue_free)
		elif str(way[1]) == "near" and off.length() > 5.0 and _stats.get("stroll", false):
			_stroll_to = at - off.normalized() * 3.6
			_stroll_wait = 6.0
	var now := Time.get_ticks_msec() / 1000.0
	if now < _next_word or not can_talk():
		return
	_next_word = now + 7.0
	var line := Talk.line(self, "ev_" + event).replace("{who}", who_)
	if line != "":
		say_line(line, 4.0, false)


func scare(by: Node3D, seconds: float) -> void:
	_leap_up()
	fright = by
	_scared_left = seconds
	_think_left = 0.0


## Needs follow the clock; "home" (where idle walks to, and the leash centre) follows the routine.
var _tidied := -1  ## the day their memories were last gone through


func _update_routine() -> void:
	var world := get_node_or_null("/root/World")
	if world == null:
		return
	var now: float = world.clock.minutes
	memory.now = now
	memory.half_life_days = float(world.config.memory_half_life_days)
	if world.clock.day() != _tidied:
		_tidied = world.clock.day()
		memory.tidy()
	if _last_minutes >= 0.0 and now > _last_minutes:
		var hours := (now - _last_minutes) / 60.0
		if hours > 1.5 and not _routine.is_empty():  # time jumped: what they did in it hour by hour, not what they do now for all of it
			var life := Routine.through(_routine, needs, _last_minutes, now)
			needs = life.needs
			worked_hours = maxf(worked_hours, 0.0) + float(life.worked)
			wage_due += float(_stats.get("wage", 2)) * wage_factor * float(life.worked)
		else:
			needs = Routine.tick_needs(needs, doing, hours)
			if doing == "work":
				wage_due += float(_stats.get("wage", 2)) * wage_factor * hours
		Mortal.mend(self, hours)
	_last_minutes = now
	if _routine.is_empty():
		return
	var jitter := Routine.jitter_minutes(world.world_seed, world.clock.day(), id, int(world.config.routine_jitter_minutes))
	var s := Routine.slot(_routine, world.clock.hour(), jitter)
	if s.get("doing", "") != doing:
		doing = s.get("doing", "")
		_update_label()
	var out := Routine.slot(errands, world.clock.hour(), jitter) if doing in ["work", "stroll"] else {}
	if doing in ["work", "stroll"] and _stats.get("stroll", false):
		var gen := get_tree().get_first_node_in_group("world_gen") if is_inside_tree() else null
		var feast: Dictionary = gen.feast_place(self) if gen and gen.has_method("feast_place") else {}
		if not feast.is_empty():
			out = feast
	on_errand = not out.is_empty()
	if on_errand:
		s = out
	if has_meta("outing") and (doing in ["work", "stroll"] or get_meta("outing").has("told")):  # a walk to a spot of theirs (src/view/land.gd)
		on_errand = true
		s = {"place": [get_meta("outing").x, get_meta("outing").z]}
	if s.has("place") and (_home.x != float(s.place[0]) or _home.z != float(s.place[1])):
		var y := _home.y  # (towns are not level: the new spot has its own height)
		var wg := get_tree().get_first_node_in_group("world_gen") if is_inside_tree() else null
		if _stats.get("home") is Array and float(_stats.home[0]) == float(s.place[0]) and float(_stats.home[1]) == float(s.place[1]):
			y = float(_stats.get("home_y", y))
		elif wg and wg.get("terrain") and wg.terrain.terrain:
			var g: float = wg.terrain.terrain.height(s.place[0], s.place[1])
			if g > 0.5:  # (a dock or deck is not the sea bed)
				y = g
		_home = Vector3(s.place[0], y, s.place[1])


## Wounds close by themselves, in two days or so (Sim.Kept.Heal has the same for people without a body).
func _heal(hours: float) -> void:
	if knocked_out or health.current >= health.maximum or action in ["attack_player", "fight_foe", "block", "warn"]:
		return
	_healing += health.maximum * (0.04 if doing == "sleep" else 0.01) * hours
	if _healing >= 1.0:
		health.current = mini(health.current + int(_healing), health.maximum)
		_healing = 0.0


## A brawl out of your sight left its marks (as Sim.Kept.Hurt).
func bruise(share: float) -> void:
	health.current = maxi(health.current - int(health.maximum * share), 1)


## You have forgotten them (src/view/known.gd tidy): a face in the street again, who has to tell you their name.
func forget_you() -> void:
	_last_talk_minutes = -1.0
	last_seen_minutes = -1.0
	known.clear()
	memory.entries.assign(memory.entries.filter(func(e: Dictionary) -> bool: return e.about != "player"))
	remove_meta("told_me")
	remove_meta("swayed")
	_refresh_name()
	_update_label()


## They have been asleep for hours when you come: in their bed at once, not at the door. False = no house of theirs stands here (yet).
func put_to_bed() -> bool:
	if _abed or doing != "sleep":
		return _abed
	_night = _way_to_bed()
	if _night.is_empty():
		return false
	global_position = _night.steps[-1]
	_night.at = _night.steps.size()
	_lie_abed()
	return true


## What they'd say they are at.
func busy_with() -> String:
	return "stroll" if on_errand else doing


## What this character knows right now, as numbers the Brain can score (mostly 0..1).
func sense() -> Dictionary:
	var c: Dictionary = _stats.traits.duplicate()
	c.hunger = needs.hunger
	c.tired = needs.rest
	c.night = 1.0 if doing == "sleep" else 0.0
	var opinion := clampf(memory.opinion_of("player") / 50.0, -1.0, 1.0)
	c.like = maxf(opinion, 0.0)
	c.dislike = maxf(-opinion, 0.0)
	var player := _player()
	var gen := get_tree().get_first_node_in_group("world_gen")
	if faction != "" and gen and player.get("word") != null:  # who you are to their faction: only what's KNOWN here (word travels)
		var known: Dictionary = gen.known_at(gen.island_of(self))
		var rep: float = known.rep.get(faction, 0.0)
		if faction in known.members and faction in player.member_of:
			c.like = minf(c.like + 0.4, 1.0)
		elif known.members.any(func(f: String) -> bool: return f in player.member_of and Factions.relation(gen.politics, faction, f) < -50.0):
			c.dislike = minf(c.dislike + 0.6, 1.0)  # they've heard you serve their enemy
		c.dislike = minf(c.dislike + clampf(-rep / 50.0, 0.0, 1.0), 1.0)
		var price: float = known.bounty.get(faction, 0.0)
		if price >= 1.0:  # your face is on their posters; the bigger the price, the keener
			c.dislike = minf(c.dislike + 0.3 + price / WANTED_KEEN, 1.0)
	c.wanted = 1.0 if _to_arrest(c.dislike, player, gen) else 0.0
	var d := _flat(player.global_position - global_position).length()
	c.player_near = 1.0 if d < 8.0 else 0.0
	var reach := float(_stats.aggro_range)
	if c.wanted == 1.0 or c.dislike >= OUTRAGE:
		reach = maxf(reach, OUTRAGE_REACH)  # they come for you, not only if you walk into them
	c.player_in_aggro = 1.0 if d < reach else 0.0
	if c.player_in_aggro == 1.0 and action != "attack_player" and player.get("stealth") != null and player.stealth.crouched and not sees_you():
		c.player_in_aggro = 0.0  # (you are creeping up on them, and they have not noticed)
	c.danger = 1.0 if _hostile_near(global_position, DANGER_RANGE * (1.0 + 1.6 * maxf(0.5 - Traits.of(traits, "bravery"), 0.0))) else 0.0  # (the timid run sooner)
	c.fight_near = 1.0 if d < 15.0 and _hostile_near(player.global_position, 6.0) else 0.0
	c.player_attacking = 1.0 if d < 4.0 and player.has_method("is_attacking") and player.is_attacking() else 0.0
	c.player_seen = 1.0 if d < 15.0 else 0.0
	var calm: bool = c.fight_near == 0.0 and c.danger == 0.0  # news can wait until the fight is over
	c.has_news = 1.0 if calm and can_talk() and not sparring and Social.has_news(memory, _last_talk_minutes) else 0.0
	return c


const OUTRAGE := 0.6  ## dislike (0..1) at which the brave go for you (data/ai/townsfolk.json)
const OUTRAGE_REACH := 22.0


## A Marine (any soldier) goes for anyone they know to be wanted, or saw do something as bad, whatever their own nerve.
## Not their own comrades, nor a corsair known as one.
func _to_arrest(dislike: float, player: Node3D, gen: Node) -> bool:
	if str(_stats.get("role", "")) != "soldier" or faction == "" or gen == null or player.get("word") == null:
		return false
	var known: Dictionary = gen.known_at(gen.island_of(self))
	if faction in player.member_of or (player.corsair and "corsair" in known.members):
		return false
	return float(known.bounty.get(faction, 0.0)) >= 1.0 or dislike >= OUTRAGE


## Every think: passing lines, becoming friends, a spar the player walked away from.
func _social_tick() -> void:
	var player := _player()
	var d := _flat(player.global_position - global_position).length()
	if d < SEEN_RANGE and memory.now >= 0.0 and _in_view():
		last_seen_minutes = memory.now
		last_seen_pos = global_position
		_observe()
	if sparring and d > SPAR_GIVE_UP:
		end_spar("gave_up")
	var opinion := memory.opinion_of("player")
	if Social.is_friend(opinion) and not memory.has("became_friends") and can_talk():
		memory.remember("became_friends", "player", 1.0)
		SaveGame.say(tr("%s is now your friend!") % display_name)
		say_line(tr("Good to have you around, friend."))
	_bark_left -= THINK_INTERVAL


## One passing remark at a time in a spot: two bubbles on top of each other can't be read.
func _someone_talking_near() -> bool:
	for other: Node in get_tree().get_nodes_in_group("npc"):
		if other != self and other._bubble_left > 0.0 and other.global_position.distance_to(global_position) < 12.0:
			return true
	return false


## While you're talking to them their words show through walls and stay; after, they fade in a few seconds.
func in_talk(on: bool) -> void:
	_bubble.no_depth_test = on
	if _rig:  # the world stands still while you talk; they don't
		_rig.body.Always = on
		if on:
			_rig.move(Vector3.ZERO, rotation.y)
			_rig.stance("")
			if not pastime.seated and not _abed:
				_rig.loop(["listen_1", "listen_2", "listen_relaxed"][posmod(hash(str(name)), 3)])
			_rig.look_at(_player().global_position + Vector3.UP * 1.6)
	if not on:
		_bubble_left = minf(_bubble_left, 4.0)


## Near enough to you to make out the words.
func _heard_from_here() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam == null or cam.global_position.distance_squared_to(global_position) < Speech.REACH * Speech.REACH


func face_towards(point: Vector3) -> void:
	if not pastime.seated and not _abed:
		_face(_flat(point - global_position))


## A speech bubble over the head for a few seconds (no conversation needed). They turn to you if you're close.
## to_you = false: said in passing, or to somebody else.
func say_line(text: String, seconds: float = 4.0, to_you := true) -> void:
	_bubble.text = text
	_bubble.set_meta("to_you", to_you)  # (overhead.gd: said to you stands out, the rest is background)
	_bubble_left = seconds
	_bubble.visible = _heard_from_here()
	if not is_physics_processing():  # (nobody else would take it down again: words of frozen people hung in the air for good)
		get_tree().create_timer(seconds, true).timeout.connect(func() -> void:
			if not is_physics_processing():
				_bubble.visible = false)
	last_spoke_msec = Time.get_ticks_msec()
	if _rig and not dead:
		var length := clampf(text.length() * 0.062, 0.7, seconds)
		_rig.say(length)
		if pastime.kind != "chat" and not pastime.seated and not _abed and (not _rig.busy() or _rig.playing().ends_with("nod")) and length > 1.2:  # hands go with the words
			var clip: String = str(Temper.all()[temper].talk)  # (each kind of person talks with their own hands)
			if Vector2(velocity.x, velocity.z).length() > 0.4:
				_rig.upper(clip, 0.0)
			else:
				_rig.gesture(clip)
	if not to_you:
		return
	attention.look(_player(), seconds)
	var to_player := _flat(_player().global_position - global_position)
	if to_player.length() < BARK_RANGE * 1.5 and action in ["idle", "watch", "approach", "seek_talk", "follow"] and not pastime.seated and not _abed:
		_face(to_player)


## You saw them do something: learn what it says about them (src/sim/social.gd OBSERVED), or their job.
func _observe() -> void:
	if faction != "" and not _stats.get("secret", false):
		learn(_stats.get("faction_label", faction))  # uniforms and flags: you see who they serve (secret rebels wear none)
	var fact: String = Social.OBSERVED.get(action, "")
	learn(fact)  # jobs are never seen: you learn them by talking (talked())


## On screen and not behind a house or a hill (the camera is what the player sees).
func _in_view() -> bool:
	var cam := get_viewport().get_camera_3d()
	var head := global_position + Vector3(0, 1.6, 0)
	if cam == null or not cam.is_position_in_frustum(head):
		return false
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, head, 1)  # layer 1: the world
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func learn(fact: String) -> void:
	if fact != "" and not fact in known:
		known.append(fact)
		_update_label()


## Someone you've talked to at least once (they show on the map).
func met() -> bool:
	return _last_talk_minutes >= 0.0


## Called when a conversation with the player starts (by either side).
## ADR-005 power, as the level you read over their head.
func level() -> int:
	return Progression.level_of_power(power)


## You are dealing with them: their level and health show over their head for a while.
func notice(seconds: float = 6.0) -> void:
	if dead or not is_inside_tree():
		return
	var tag := get_node_or_null("Tag")
	if tag == null:
		tag = HeadTag.on(self, 60.0)
		tag.position = _label.position
	tag.show_for(seconds)


func talked() -> void:
	notice()
	memory.now = maxf(memory.now, get_node("/root/World").clock.minutes)  # (they may not have thought yet)
	_last_talk_minutes = memory.now
	Errands.known.meet(self)
	if _stats.has("role"):
		learn(_stats.role)  # developer 2026-12-03: jobs show only once they've told you
		learn(Temper.word(temper))  # ...and what kind of person that was
	if _stats.get("hidden_name", false) and not memory.has("introduced"):
		memory.remember("introduced", "player", 1.0)
		_refresh_name()
		_update_label()


func start_spar() -> void:
	sparring = true
	following = false
	_spar_from = [health.current, _player().health.current]  # (pulled blows: nobody keeps a wound from it, nobody is healed by it either)
	_set_action("attack_player")
	_cooldown_left = 1.0  # a moment to get ready
	say_line(tr("Alright, friendly fight. Don't cry!"))


var _spar_from: Array = []  ## [their health, yours] as it began


## result: "player_won" | "player_lost" | "gave_up". What the pulled blows took comes back, no more; no grudges.
func end_spar(result: String) -> void:
	if not sparring:
		return
	sparring = false
	_windup_left = 0.0
	_material.albedo_color = _color
	_set_action("idle")
	_stagger_left = 0.8
	var player := _player()
	if _spar_from.size() == 2:
		health.current = maxi(health.current, _spar_from[0])
		player.health.current = maxi(player.health.current, _spar_from[1])
	_spar_from = []
	match result:
		"player_won":
			memory.remember("beat_me_in_spar", "player", 8.0)  # respect
			SaveGame.say(tr("You won the friendly fight against %s!") % display_name)
			say_line(tr("Ha! Good fight. You've got fists."))
			load("res://src/view/deeds.gd").proved(self)
		"drill":
			pass  # (practice with the teacher: src/view/guide.gd says the words)
		"player_lost":
			memory.remember("sparred_with_me", "player", 4.0)
			SaveGame.say(tr("%s won the friendly fight.") % display_name)
			say_line(tr("Not bad. Train a bit and try again."))
		_:
			say_line(tr("Running off? Fine, another day."))
	_update_label()


func can_talk() -> bool:
	return not dialogue.is_empty() and not knocked_out and not has_meta("led") and action != "attack_player" and (not aboard or has_meta("on_deck"))


## Joins your crew: out of the world, off their island (the Living sim skips them), saved with you.
func join_crew() -> void:
	_set_aboard(true)


func _set_aboard(on: bool) -> void:
	aboard = on
	if on:
		if island != "":
			home_island = island
		island = ""
		following = false
	else:
		island = home_island
	for key: String in ["order_at", "order_run", "order_face"]:
		remove_meta(key)
	if not on and has_meta("on_deck"):  # (crew.gd had them standing on your deck)
		remove_meta("on_deck")
		remove_meta("on_ship")
	if not on:
		remove_meta("deck_at")
	visible = not on or has_meta("deck_at")  # (whoever has just come over the rail stands there: crew.gd has them from here)
	set_physics_process(not on)
	$CollisionShape3D.set_deferred("disabled", on)


## Called by the player's blows or another character's stone. Blocking characters take 20% while their guard
## lasts; a guard breaker (heavy, combo finisher, Shockwave) stuns them. With a parry left, one who is guarding
## turns your ordinary blow aside and you reel (ADR-008). True if the blow landed.
func take_hit(amount: int, from: Vector3, knockback: float, attacker: String = "player", guard_break: bool = false) -> bool:
	if dead:
		return false
	var me := get_tree().get_first_node_in_group("player") if attacker == "player" else null
	if attacker == "player":
		notice()
		if not sparring and not has_meta("struck_you"):
			if action == "attack_player" and not out_of_it():
				set_meta("struck_first", true)  # (they came at you)
			elif not has_meta("struck_first"):
				set_meta("struck_you", true)  # (it was you who began it: Mortal.lawful)
	if me:  # ADR-005: your power against theirs
		amount = maxi(1, int(round(amount * Order.fight_factor(me.power(), power))))
		_size_up()
	var rank: Dictionary = Combat.rank(power)
	var stagger := 0.3 * float(rank.stagger)
	var flash := Color.WHITE
	var blocked := (action == "block" or (fighter != null and fighter.busy_guard() and _windup_left <= 0.0)) and not knocked_out
	var broke := false
	if blocked:
		var by := (me if me else Mortal.whose(self, attacker)) if not guard_break and parries_left() > 0 else null
		if by != null and (me or by.has_method("parried") and by.global_position.distance_to(global_position) < 4.0):
			_parry(by, attacker)
			return false
		_guard_used += amount
		_guard_wait = float(Combat.cfg().enemy_guard_refill)
		if guard_break or _guard_used >= float(rank.guard):
			if action == "block":
				_set_action("idle")
			if fighter:
				fighter.guard_left = 0.0
			_guard_used = 0.0
			broke = true
			blocked = false
			stagger = GUARD_BREAK_STUN * maxf(float(rank.stagger), 0.7)
			flash = Color(1.0, 0.5, 0.1)
		if not guard_break:
			amount = ceili(amount * 0.2)
			knockback *= 0.2
			flash = flash if broke else Color(0.4, 0.6, 1.0)
	if sparring and has_meta("drill"):
		amount = 1  # (the teacher rolls with it)
	if sparring and Social.spar_over(health.current - amount, health.maximum):
		end_spar("player_won")
		return true
	if not health.take_damage(amount):
		return false
	pastime.stop(self)
	_leap_up()
	if not chore.is_empty():
		Chore.drop(self)  # (nobody goes on with a bandage under blows)
	if hidden != null:
		come_out()
	creeps(false)
	FloatText.at(get_parent(), global_position + Vector3.UP * 2.2, str(amount), Color("#ffd34d") if broke else Color.WHITE)
	Sfx.play(self, _blow_sound(attacker, blocked, broke, amount))
	if blocked or broke:
		preload("res://src/view/sparks.gd").at(get_parent(), global_position + Vector3.UP * 1.3 + global_basis.z * -0.4, 1.6 if broke else 1.0)
	if _rig:
		_rig.flinch(_flat(global_position - from).normalized(), clampf(float(amount) / float(health.maximum) * 4.0 + 0.35, 0.4, 1.5) * (0.4 if blocked else 1.0))
		if _windup_left <= 0.0 and (blocked or broke or amount * 8 > health.maximum):  # (a light blow only rocks them)
			_rig.once("Block_Hit" if blocked else ("Hit_B" if broke else ["hit_chest", "hit_head"][posmod(amount + _blows, 2)]), maxf(stagger, 0.4))
	_last_attacker = attacker
	if attacker == "player":
		Quarrels.struck(self)
	if not sparring:
		react("hit_me", attacker)
	if health.current == 0:
		_die(attacker)
		return true
	_update_label()
	if bound:
		return true  # (they can't even get out of the way)
	velocity = _flat(global_position - from).normalized() * knockback + Vector3.UP * (2.0 if knockback > 7.0 else 0.6)
	if fighter and str(fighter.how.get("poise", "")) != "" and not broke:
		stagger *= 0.25  # (a bruiser walks through it)
	_stagger_left = stagger
	if fighter and not blocked:
		fighter.hurt(me if me else (foe if is_instance_valid(foe) else null))
	Mortal.after_blow(self, attacker)
	if given_up:
		return true
	if broke or _attack_kind == "shot":
		_windup_left = 0.0  # a guard break cancels their attack; any blow spoils an aim
		_attack_kind = "punch"
	if _windup_left <= 0.0 and _rig == null:  # (a body shows it by itself)
		_material.albedo_color = flash
		create_tween().tween_property(_material, "albedo_color", _color, 0.15)
	return true


## What a blow sounds like: steel or a fist, on flesh, on a guard, through it.
func _blow_sound(attacker: String, blocked: bool, broke: bool, amount: int) -> String:
	var me := _player()
	var steel: bool = attacker == "player" and me != null and me.has_method("held") and str(me.held().get("kind", "")) == "weapon"
	if blocked or broke:
		return "clang" if steel and _blade() != {} else ("punch_heavy" if broke else "guard")
	return "cut" if steel else ("punch_heavy" if amount * 6 > health.maximum else "punch")


## A blow of `damage` on their guard: some weapons wear it down faster, some go through it. Returns what goes through
## besides (their guard only soaks what is left).
func strain_guard(damage: float, wear: float, pierce: float) -> float:
	if not (action == "block" or (fighter != null and fighter.busy_guard() and _windup_left <= 0.0)) or knocked_out:
		return 0.0
	_guard_used += damage * (wear - 1.0)
	return damage * pierce / 0.2  # (a guard lets a fifth of a blow through: take_hit)


func parries_left() -> int:
	return maxi(int(Combat.rank(power).parries) - _parries_used, 0)


func _parry(by: Node3D, whose := "player") -> void:
	_parries_used += 1
	_windup_left = 0.0
	react("hit_me", whose)  # you (or whoever it was) still went for them
	if by.has_method("thrown_off"):
		by.thrown_off(float(Combat.cfg().parry.enemy_stagger))
	else:
		by.parried(float(Combat.cfg().parry.enemy_stagger))
	FloatText.at(get_parent(), global_position + Vector3.UP * 2.2, tr("Parried!" if parries_left() > 0 else "Their last parry!"), Color("#ff9d5c"))
	Sfx.play(self, "parry")
	preload("res://src/view/sparks.gd").at(get_parent(), global_position + Vector3.UP * 1.3 + global_basis.z * -0.4, 2.0)
	if _rig:
		_rig.once("Block_Hit", 0.4)
	_cooldown_left = minf(_cooldown_left, 0.3)  # and they come back at you


## Parries come back one at a time; a guard fills up again if you let it be.
func _recover(delta: float) -> void:
	_gun_wait = maxf(_gun_wait - delta, 0.0)
	_guard_wait = maxf(_guard_wait - delta, 0.0)
	if _guard_wait == 0.0:
		_guard_used = 0.0
	if _parries_used > 0:
		_parry_clock += delta
		if _parry_clock >= float(Combat.cfg().parry.enemy_refill):
			_parries_used -= 1
			_parry_clock = 0.0


## Trading blows is how you find out how good someone is (information rule).
func _size_up() -> void:
	if Combat.rank_index(power) > 0:
		learn(str(Combat.rank(power).name))


## The player blocked at the last moment: this attack is cancelled and they reel.
func parried(seconds: float) -> void:
	_windup_left = 0.0
	_stagger_left = seconds
	_cooldown_left = maxf(_cooldown_left, seconds)
	if fighter:
		fighter.left_in_chain = 0
		fighter.guard_left = 0.0
	if _rig:
		_rig.once("hit_knockback" if seconds > 1.0 else "Hit_B", minf(seconds, 0.9))
	else:
		_material.albedo_color = Color(0.4, 0.6, 1.0)
		create_tween().tween_property(_material, "albedo_color", _color, 0.4)


## Remember an event if this character cares about it (data "reactions": {event: weight}).
func react(event: String, about: String) -> void:
	var weight: float = _stats.get("reactions", {}).get(event, 0.0)
	if weight != 0.0:
		memory.remember(event, about, weight)


## Called on every character when something happens in the world (mortal.gd).
## culprit = who did it (the id of whoever landed the final hit); you don't "witness" your own deed.
func witness(event: String, where: Vector3, culprit: String = "player") -> void:
	if not dead and culprit != id and (event == "defeated_" + id or sees(where)):  # (your own beating you know of)
		react(event, culprit)


## Can they see that spot: close enough, and no house or hill in between (layer 1 = the world)?
func sees(where: Vector3) -> bool:
	if knocked_out or global_position.distance_to(where) >= WITNESS_RANGE:
		return false
	return Reach.clear(self, global_position + Vector3.UP * 1.6, where + Vector3.UP * 1.2)


## Do they see YOU, and well enough to know it is you (ADR-012: eyes in front, light, grass)? For "did anybody see that?".
func sees_you() -> bool:
	var me := _player()
	return me != null and me.get("stealth") != null and is_physics_processing() and me.stealth.seen_by(self) >= Stealth.KNOWN


const Stealth := preload("res://src/sim/stealth.gd")


## Rumors: characters standing close tell each other strong first-hand memories about the player.
## The listener remembers "heard_<event>" at half weight, once. Rumors of rumors don't spread.
## shortcut: checks every character pair each think; fine for a few dozen, move into the Living sim at M2.3.
func _share_rumors() -> void:
	var world := get_node_or_null("/root/World")
	if world == null or knocked_out:
		return
	var reach: float = world.config.rumor_range
	var min_weight: float = world.config.rumor_min_weight
	# Nothing to tell (most people): don't look round for a listener, there are hundreds of characters to look through.
	var news: Array = memory.entries.filter(func(e: Dictionary) -> bool:
		return e.about == "player" and not e.event.begins_with("heard_") and absf(e.weight) >= min_weight)
	if news.is_empty():
		return
	for other in get_tree().get_nodes_in_group("npc"):
		if other == self or other.knocked_out or global_position.distance_to(other.global_position) > reach:
			continue
		for e: Dictionary in news:
			if not other.memory.has_about(e.event, "player") and not other.memory.has_about("heard_" + e.event, "player"):
				other.memory.remember("heard_" + e.event, "player", e.weight * 0.5)


func _set_action(new_action: String) -> void:
	if new_action == action:
		return
	if fighter and action in ["attack_player", "fight_foe"]:  # out of it: somebody else's turn
		fighter.let_go(_player() if action == "attack_player" else foe)
		fighter.left_in_chain = 0
	action = new_action
	# Group "enemy" = hostile right now; other characters sense it as danger or a fight.
	if action == "attack_player" and not sparring:
		add_to_group("enemy")
	else:
		remove_from_group("enemy")
	_draw_weapon()
	_update_label()


## Steel and pistols come out for a fight and go away after it.
func _draw_weapon() -> void:
	var first := _held == "?"
	_held = _in_hand()
	Weapons.draw(_rig, _held, _on_them(), first)


## What they wear on them and haven't in their hand: their weapon, and by day the tool of their trade.
func _on_them() -> Array:
	var out: Array = []
	if knocked_out:
		return out if weapon == "" else [str(Errands.items.items.get(weapon, {}).get("look", ""))]
	if _abed:
		return out
	var arm := str(Errands.items.items.get(weapon, {}).get("look", "")) if weapon != "" else ""
	if arm != "" and arm != _held:
		out.append(arm)
	var all: Dictionary = Pastime.data().work
	var tool := str(all.get(role if all.has(role) else produces, {}).get("held", "")) if role != "" else ""
	if tool != "" and tool != _held and doing in ["work", "stroll", "eat"]:
		out.append(tool)
	return out


## A weapon in a fight, the tool of their trade at work, else nothing.
func _in_hand() -> String:
	if weapon != "" and action in ["attack_player", "block", "fight_foe"]:
		return str(Errands.items.items.get(weapon, {}).get("look", ""))
	if task == "dig" and action == "idle" and not knocked_out:
		return "hoe"
	if knocked_out or _abed or swimming:
		return ""
	if action == "idle" and pastime.held != "" and (pastime.at_work or pastime.there(self)):
		return pastime.held
	var world := get_node_or_null("/root/World")
	var hour: float = world.clock.hour() if world else 12.0
	if (hour >= 19.5 or hour < 5.5) and doing != "sleep" and pastime.kind in ["", "chat"] and posmod(hash(str(name) + "lantern"), 100) < 45 and action in ["idle", "follow", "approach"]:
		return "lantern"  # a light to see by
	return ""


## Carry out the current decision. Returns the velocity we want.
## Walking routes (src/sim/pathing.gd): the unit direction to take now to reach `target` without walking into walls.
## Plans a route (cached; re-planned when the target moves, the route runs out, or we stop making progress).
static var _plans_this_frame := 0
static var _plan_frame := -1
static var _plan_us := 0
const PLAN_US := 4000  ## (2026-12-17 stutter pass) route planning time per physics frame, everyone together
var _route := PackedVector2Array()
var _route_goal := Vector2(INF, INF)
var _route_age := 0.0
var _progress_at := Vector2.ZERO
var _progress_t := 0.0
## A goal no route gets closer to: given up for GIVE_UP_SECONDS (each futile search cost ~120 ms in a city), unless
## it moves. A partial route that DOES get closer is walked, and the next stretch planned from its end, as before.
const GIVE_UP_GAIN := 2.0
const GIVE_UP_SECONDS := 10.0
var _give_up_goal := Vector2(INF, INF)
var _give_up_until := -INF


func memory_clock() -> float:
	return Time.get_ticks_msec() / 1000.0


func _toward(target: Vector3) -> Vector3:
	var t0 := Spans.start()
	var way := _toward_(target)
	Spans.add("way " + str(name) if Spans.on else "", t0)
	return way


## One more stride that way, and they are in the sea.
func _off_the_edge(way: Vector3) -> bool:
	if swimming or not is_on_floor() or global_position.y < -0.3 or on_a_deck() or action in ["flee", "attack_player", "fight_foe"]:
		return false
	if way == Vector3.ZERO or _goal_left < 2.5 or scaling.goal.y < -0.6:  # (they mean to get in)
		return false
	var p := global_position + way * 0.7
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.terrain == null or gen.terrain.terrain == null or gen.terrain.terrain.height_fast(p.x, p.z) > -0.7:
		return false
	_RAY.from = p + Vector3.UP * 0.8
	_RAY.to = p + Vector3.DOWN * 1.2
	var under := get_world_3d().direct_space_state.intersect_ray(_RAY)
	return under.is_empty() or under.position.y < -0.7


func _toward_(target: Vector3) -> Vector3:
	scaling.goal = target
	scaling.goal_at = memory_clock()
	var here := Vector2(global_position.x, global_position.z)
	var goal := Vector2(target.x, target.z)
	var direct := Vector3(goal.x - here.x, 0.0, goal.y - here.y).normalized()
	var dt := get_physics_process_delta_time() * _stride
	if Engine.get_physics_frames() - _walked_frame > 3 + _stride:  # setting off: nothing to measure yet
		_progress_t = 0.0
		_progress_at = here
	_walked_frame = Engine.get_physics_frames()
	_goal_left = here.distance_to(goal)
	# Indoors with somewhere to be outside: the streets' map sees a house as solid, so the door first (they stood at a wall).
	var house: Node3D = Errands.house_at(global_position + Vector3.UP * 0.3)
	if house != null and house.get_script() == null:
		var half: Vector3 = house.get_meta("half")
		var to := house.to_local(target)
		if absf(to.x) >= half.x or absf(to.z) >= half.z:
			var l := house.to_local(global_position)
			var door := house.to_global(Vector3(0, 0, half.z + (1.2 if absf(l.x) < 0.4 and l.z > half.z - 1.6 else -1.2)))
			_route.clear()
			return _flat(door - global_position).normalized()
	_progress_t += dt
	if _progress_t > 1.0:  # stuck: barely moved in a second while trying to walk
		if here.distance_to(_progress_at) < 0.3:
			_route_goal = Vector2(INF, INF)
			if is_on_wall() and here.distance_to(goal) > 1.5:  # the map called this free, and it isn't: everybody learns it
				var ahead := goal if _route.is_empty() else _route[0]
				_walk_map().bumped(here + (ahead - here).normalized() * 0.75, Time.get_ticks_msec() / 1000.0)
		_progress_at = here
		_progress_t = 0.0
	# Up against something too small for the map of streets (a basket, the end of a bench): along it, to the side that
	# leads on, until it is behind them.
	_held_up = _held_up + dt if is_on_wall() and Vector2(velocity.x, velocity.z).length() < 0.6 else maxf(_held_up - dt, 0.0)
	if on_a_deck() and _held_up > 0.1 and DeckLegs.up(self, direct):
		_held_up = 0.0
		return Vector3.ZERO
	if _held_up > 0.25 and here.distance_to(goal) > 1.2:
		var n := _flat(get_wall_normal()).normalized()
		var on := direct if _route.is_empty() else Vector3(_route[0].x - here.x, 0.0, _route[0].y - here.y).normalized()
		var along := n.cross(Vector3.UP)
		if absf(along.dot(on)) < 0.15:
			_aside = -_aside
			along *= _aside
		elif along.dot(on) < 0.0:
			along = -along
		_aside_left = 0.55
		_wedged = _wedged + 1 if here.distance_to(_wedged_at) < 0.6 else 0
		if _wedged == 0:
			_wedged_at = here
		elif _wedged % 4 >= 2:  # held up here twice already: that side is a gap too narrow for them (a buyer and a barrel): out again, and round the other way
			along = -along
			_aside_left = 1.1
		_aside_way = (along + n * 0.3).normalized()
		_held_up = 0.0
	if _aside_left > 0.0:
		_aside_left -= dt
		return _aside_way
	if on_a_deck():  # on a deck there are no streets: the map of ways calls it all sea, and they stood still (2026-12-28)
		_route.clear()
		if is_on_wall() and DeckLegs.up(self, direct):
			return Vector3.ZERO
		return direct
	# (The last steps to a bench or a counter are walked straight: the streets' map, 1.2 m a square, calls its edge solid.)
	if here.distance_to(goal) < 2.5 and (action != "idle" or pastime._site != null or here.distance_to(goal) < (1.8 if pastime.place != null else 0.9) or _line_clear(here, goal)):
		_route.clear()
		return direct
	_route_age += dt
	if goal.distance_to(_give_up_goal) < 2.5 and memory_clock() < _give_up_until:
		return _follow(here) if not _route.is_empty() and here.distance_to(_route[_route.size() - 1]) > 1.0 else Vector3.ZERO
	# (rough: it had to guess about ground nobody had walked yet; asked again soon, then less and less often: the far end of
	# a long way can wait. And where nothing was found, not again within a third of a second: some asked at every step.)
	var stale := goal.distance_to(_route_goal) > 2.5
	if (stale or _route.is_empty() or _route_age > (minf(0.25 * pow(2.0, _rough_times), 2.0 if here.distance_to(goal) > 15.0 else 0.5) if _route_rough else 4.0)) and (_route_age > 0.33 or not _found_nothing):
		var frame := Engine.get_physics_frames()
		if frame != _plan_frame:
			_plan_frame = frame
			_plans_this_frame = 0
			_plan_us = 0
		if _plans_this_frame >= 1:  # one plan a frame (~1 ms); keep the old route meanwhile
			return _follow(here) if not _route.is_empty() else direct
		_plans_this_frame += 1
		var t0 := Time.get_ticks_usec()
		var map := _walk_map()
		map.begin()
		_route = Pathing.find_on(map, here, goal, _is_blocked_shared, Time.get_ticks_msec() / 1000.0)
		_found_nothing = _route.is_empty()
		_route_rough = map.rough
		_rough_times = (0 if stale else _rough_times + 1) if _route_rough else 0
		_plan_us += Time.get_ticks_usec() - t0
		_route_goal = goal
		_route_age = 0.0
		var end := _route[_route.size() - 1] if not _route.is_empty() else here
		if not _route_rough and end.distance_to(goal) > 1.0 and here.distance_to(goal) - end.distance_to(goal) < GIVE_UP_GAIN:
			_give_up_goal = goal  # no way closer from here (walled in, or out of the search's reach): stop re-planning
			_give_up_until = memory_clock() + GIVE_UP_SECONDS
	return _follow(here) if not _route.is_empty() else direct


var _route_rough := false
var _rough_times := 0
var _found_nothing := false
var _walked_frame := -10
var _aside := 1.0  ## which side they stepped to last (the other one next time)
var _aside_left := 0.0
var _aside_way := Vector3.ZERO
var _held_up := 0.0
var _wedged := 0  ## how often in a row the same spot held them up
var _wedged_at := Vector2(INF, INF)


func _line_clear(a: Vector2, b: Vector2) -> bool:
	_walk_map().begin()
	return Pathing.line_clear_on(_walk_map(), a, b, _is_blocked_shared, Time.get_ticks_msec() / 1000.0)


func _follow(here: Vector2) -> Vector3:
	while _route.size() > 1 and here.distance_to(_route[0]) < 1.0:
		_route.remove_at(0)
	var to := _route[0] - here
	return Vector3(to.x, 0.0, to.y).normalized()


## _is_blocked, with answers shared by every walker: routes re-plan often over the same streets. Forgotten whenever
## anything is added to or removed from the world (a wall, a crate, a chunk of ground) and at least every BLOCK_MEMORY s.
const BLOCK_MEMORY := 2.0
static var _block_memory := {}
static var _block_nodes := -1
static var _block_since := 0


## On island ground the answer doesn't depend on who asks (the ray starts at the terrain's height), so A*'s grid
## points go to the walkability map (src/sim/walk_map.gd): asked once, then read, until something solid near it
## appears or goes (_world_changed). Elsewhere (docks over the sea, the hand-made test islands) the 2 s shared answers.
static var _walk: RefCounted = null
static var _walk_tree: SceneTree = null


func _walk_map() -> RefCounted:
	if _walk == null or _walk_tree != get_tree():
		_walk = WalkMap.new()
		_walk_tree = get_tree()
		_walk_tree.node_added.connect(_world_changed.bind(true))
		_walk_tree.node_removed.connect(_world_changed.bind(false))
	return _walk


## A solid thing (physics layer 1) appeared or went: forget the walkability round it. Added nodes are looked at a
## frame later (callers usually set the position after add_child).
static func _world_changed(n: Node, added: bool) -> void:
	if not n is CollisionObject3D or not ((n as CollisionObject3D).collision_layer & 1):
		return
	if added:
		_forget_round.call_deferred(n)
	else:
		_forget_round(n)


static func _forget_round(n: Variant) -> void:
	if _walk == null or not is_instance_valid(n) or not (n as Node).is_inside_tree():
		return
	var body := n as Node3D
	var reach := 6.0
	for c: Node in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			var sh: Shape3D = (c as CollisionShape3D).shape
			var r := 100.0  # ground chunks (trimesh) and anything else: a wide margin
			if sh is BoxShape3D:
				r = (sh as BoxShape3D).size.length() / 2.0
			elif sh is CylinderShape3D:
				r = maxf((sh as CylinderShape3D).radius, (sh as CylinderShape3D).height / 2.0)
			elif sh is SphereShape3D:
				r = (sh as SphereShape3D).radius
			elif sh is CapsuleShape3D:
				r = (sh as CapsuleShape3D).height / 2.0
			reach = maxf(reach, (c as Node3D).position.length() + r)
	_walk.forget_area(Vector2(body.global_position.x, body.global_position.z), reach + 1.0)


func _is_blocked_shared(p: Vector2) -> bool:
	if on_a_deck():  # planks under that spot, no higher than a step
		var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, global_position.y + 1.2, p.y), Vector3(p.x, global_position.y - 2.0, p.y), 1 | 4 | 32)
		var planks := get_world_3d().direct_space_state.intersect_ray(ray)
		return planks.is_empty() or planks.position.y > global_position.y + STEP_UP
	if WalkMap.on_grid(p):
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen != null and gen.terrain != null and gen.terrain.terrain != null and gen.terrain.terrain.height_fast(p.x, p.y) > -0.4:
			return _walk_map().blocked(p, Time.get_ticks_msec() / 1000.0, _is_blocked, true)
	var now := Time.get_ticks_msec()
	var nodes := get_tree().get_node_count()
	if nodes != _block_nodes or now - _block_since > BLOCK_MEMORY * 1000.0:
		_block_memory.clear()
		_block_nodes = nodes
		_block_since = now
	var key := Vector3(p.x, p.y, snappedf(global_position.y, 2.0))  # (off an island the ray starts at the walker's height)
	var known: Variant = _block_memory.get(key)
	if known == null:
		known = _is_blocked(p)
		_block_memory[key] = known
	return known


## Fighting or walking on a ship: hers, or yours.
const DeckLegs := preload("res://src/view/npcs/deck_legs.gd")


func on_a_deck() -> bool:
	var naval := get_node("/root/Naval")
	return has_meta("on_ship") or not naval.fight.is_empty() and (self in naval.fight.crew or self in naval.fight.mates)


## Is this ground point solid for a walker (a wall, a prop, a trunk, steep ground, or the sea)?
func _is_blocked(p: Vector2) -> bool:
	var space := get_world_3d().direct_space_state
	var ref_y := global_position.y  # where the ground probably is: on a generated island, the terrain's own height there
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen != null and gen.terrain != null and gen.terrain.terrain != null:
		var th: float = gen.terrain.terrain.height_fast(p.x, p.y)  # (only places the ray: a few cm off is fine)
		if th > -0.4:
			ref_y = th
	# Ray from just above that ground: a wall or prop starts the ray inside it (no hit = solid), open ground is hit.
	_RAY.from = Vector3(p.x, ref_y + 1.2, p.y)
	_RAY.to = Vector3(p.x, ref_y - 8.0, p.y)
	var ground := space.intersect_ray(_RAY)
	if ground.is_empty() or ground.position.y < -0.5:
		return true  # inside something solid, a drop into the sea, or nothing underfoot
	if Slope.steep(ground.normal):
		return true  # too steep to walk: routes go round it (the same limit as the body's floor_max_angle)
	var under: Node = ground.collider as Node
	if under != null and under.is_in_group("prop"):
		return true  # the top of a crate, cart, bench or bed: people walk round those, not over them
	if under != null and not (under.is_in_group("walkable") or under.is_in_group("building")) and float(ground.position.y) > ref_y + STEP_UP:
		return true  # the top of something taller than a step (a block, a cart, a low wall): not ground for a walker
	_FEEL.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, ground.position.y + 0.75, p.y))  # low enough to feel a crate beside you
	return not space.intersect_shape(_FEEL, 1).is_empty()


const STEP_UP := 0.45  ## the highest thing a walker steps onto (houses, docks, bridges and the ground itself are walkable)
# (the two questions are kept and asked again: hundreds are asked in a second)
static var _RAY := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1)
static var _FEEL: PhysicsShapeQueryParameters3D = _make_probe()


static func _make_probe() -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.4
	q.shape = sph
	q.collision_mask = 1  # the world: buildings, props, trunks, steep ground
	return q


func _act() -> Vector3:
	var player := _player()
	var to_player := _flat(player.global_position - global_position)
	var speed: float = _stats.move_speed
	match action:
		"fetch_body":
			if fetching:
				var to := _carry_to if _holding else fetching.global_position
				_face(_flat(to - global_position))
				return _toward(to) * speed * (0.5 if _holding else 1.0)
		"attack_player":
			var up := DeckLegs.after(self, player)
			return up if up != Vector3.ZERO else _fighter().act(player, get_physics_process_delta_time())
		"approach":
			_face(to_player)
			if to_player.length() > 2.5:
				return _toward(player.global_position) * speed * 0.6
		"avoid":
			_face(-to_player)
			return -to_player.normalized() * speed
		"flee":
			var threat: Node3D = fright if is_instance_valid(fright) else _hostile_near(global_position, DANGER_RANGE * 2.0)
			if threat:
				var away := _flat(global_position - threat.global_position).normalized()
				var way := _toward(global_position + away * 9.0)  # round the corner, not into the wall
				if way == Vector3.ZERO:
					way = away
				_face(way)
				return way * speed * 1.3
		"search":  # to where they last made you out, and a look round there
			var spot: Vector3 = get_meta("search", global_position)
			if _flat(spot - global_position).length() > 1.8:
				_face(_flat(spot - global_position))
				return _toward(spot) * speed * (1.5 if has_meta("hurry") else 0.55)
		"warn":  # up to you, and wait for an answer (quarrels.gd)
			_face(to_player)
			if to_player.length() > 2.8:
				return _toward(player.global_position) * speed * (0.75 if to_player.length() > 6.0 else 0.45)
		"watch":  # onlookers keep their distance, and don't turn their back on it
			_face(to_player)
			var room := 4.2 + 3.0 * (1.0 - Traits.of(traits, "bravery"))
			if to_player.length() < room:
				return -to_player.normalized() * speed * 0.45
		"block":
			_face_softly(to_player)
		"run_errand":
			if has_meta("errand") and is_instance_valid(get_meta("errand")):
				var to_them := _flat(get_meta("errand").global_position - global_position)
				_face(to_them)
				if to_them.length() > 1.6:
					return _toward(get_meta("errand").global_position) * speed
		"chore":
			if not chore.is_empty():
				return Chore.way(self, get_physics_process_delta_time())
		"fight_foe":
			if is_instance_valid(foe):
				var over := DeckLegs.after(self, foe)
				return over if over != Vector3.ZERO else _fighter().act(foe, get_physics_process_delta_time())
		"obey":
			var post: Vector3 = get_meta("order_at", global_position)
			var to_post := _flat(post - global_position)
			if to_post.length() > 0.9:
				_face(to_post)
				return _toward(post) * speed * (1.3 if get_meta("order_run", false) and to_post.length() > 3.0 else 0.8)
			if has_meta("order_face"):
				_face(_flat((get_meta("order_face") as Vector3) - global_position))
		"follow":
			_face(to_player)
			if to_player.length() > 3.0:
				return _toward(player.global_position) * speed * (1.3 if to_player.length() > 8.0 else 0.8)
		"seek_talk":  # has news: walks over and starts the conversation
			_face(to_player)
			if to_player.length() > TALK_REACH:
				return _toward(player.global_position) * speed * 0.8
			_start_talk()
		"help_player":
			var enemy := _hostile_near(player.global_position, 6.0)
			if enemy:
				var to_enemy := _flat(enemy.global_position - global_position)
				_face(to_enemy)
				if to_enemy.length() > HELP_RANGE:
					return _toward(enemy.global_position) * speed
				if _cooldown_left == 0.0:
					_cooldown_left = 2.0
					_throw_stone(enemy)
		_:  # about their own business
			return _own_business(speed)
	return Vector3.ZERO


## Nothing presses: to bed at night, something to do by day, else a stroll round their spot.
func _own_business(speed: float) -> Vector3:
	if has_meta("leads"):  # showing you the way (talk_acts.gd): ahead of you, and waiting when you fall behind
		var o: Dictionary = get_meta("leads")
		var on := _toward(Vector3(o.x, global_position.y, o.z)) if not o.get("waits", false) else Vector3.ZERO
		_face_softly(on if on != Vector3.ZERO else _flat(_player().global_position - global_position))
		return on * speed * 0.72
	if doing == "sleep" or not _night.is_empty():
		var bedward := _bed_walk(speed)
		if bedward.is_finite():
			return bedward
	elif pastime.kind != "":
		if not pastime.there(self):
			var at: Vector3 = pastime.goal(self)
			var to := _flat(at - global_position)
			var way := _toward(at)
			_face_softly(way if way != Vector3.ZERO else to)
			return way * speed * 0.5 * clampf(to.length() / 1.1, 0.4, 1.0)
		if pastime.kind == "chat" and is_instance_valid(pastime.partner):
			_face_softly(_flat(pastime.partner.global_position - global_position))
		elif attention._before < 0.8:  # (unless you stand in front of them: then they face you)
			rotation.y = pastime.yaw
		return Vector3.ZERO
	var goal := _home
	var stays: bool = has_meta("outing") and get_meta("outing").get("stay", false)  # (at a bench with you, or on an errand: no wandering off)
	if _stats.get("stroll", false) and doing != "sleep" and not stays:
		goal = _stroll_to  # people on the move: a few steps round their spot, then a rest, then somewhere else
		if _stroll_to == Vector3.ZERO or _flat(_stroll_to - _home).length() > 11.0:
			_stroll_to = _home
			goal = _home
	var to_goal := _flat(goal - global_position)
	if to_goal.length() > 0.7:
		var way := _toward(goal)
		_face_softly(way if way != Vector3.ZERO else to_goal)
		return way * speed * 0.5 * clampf(to_goal.length() / 1.1, 0.4, 1.0)
	if _stats.get("stroll", false) and doing != "sleep" and not stays:
		_stroll_wait -= get_physics_process_delta_time() * _stride
		if _stroll_wait <= 0.0:
			_stroll_wait = randf_range(4.0, 14.0)
			for attempt in 4:  # somewhere they can stand: not into a wall, a crate or somebody
				var a := randf() * TAU
				var r := randf_range(3.0, 10.0)
				var to: Vector3 = _home + Vector3(cos(a), 0.0, sin(a)) * r
				if not _is_blocked_shared(Vector2(to.x, to.z)):
					_stroll_to = to
					break
	return Vector3.ZERO


var _blows := 0


func _fighter() -> Fighter:
	if fighter == null:
		fighter = Fighter.new(self)
	return fighter


## A blow begins: the body winds back and brings it down exactly when it lands, and a glint on the blade or the fist says
## what it is: gold = parry it, red = get out of the way.
func _begin_blow(clip: String, wind: float, red: bool) -> void:
	_blows += 1
	tire(float(Bag.cfg().wind.heavy if red else Bag.cfg().wind.blow))
	Happenings.tell("fight", global_position, real_name, false, [self])
	if _rig == null:
		_material.albedo_color = HEAVY_COLOR if red else WINDUP_COLOR
		return
	_rig.blow(clip, wind)
	var hand: Node3D = _rig.body.HandNode(true)
	Glint.warn(hand, Glint.RED if red else Glint.GOLD, Vector3(0, 0.55 if _blade() != {} else 0.05, 0), _till_hit, _swing_at == _player())
	if red:
		Sfx.play(self, "swing")
	if _blade() != {}:
		get_tree().create_timer(maxf(wind - 0.16, 0.01), false, true).timeout.connect(_streak)


func _streak() -> void:
	if _windup_left > 0.0 and _model:
		preload("res://src/view/swing_trail.gd").run(_model.find_child("Held", true, false), 0.30)


## Seconds till what they have begun reaches the other (0 = nothing coming): the warning light goes by this. A lunge
## lands when they arrive, not when the wind-up ends.
func _till_hit() -> float:
	if knocked_out:
		return 0.0
	var dash := fighter != null and fighter._dash_left > 0.0 and fighter._dash_hits > 0.0
	if _windup_left <= 0.0 and not dash:
		return 0.0
	if (dash or _attack_kind == "lunge") and is_instance_valid(_swing_at if not dash else foe_of_dash()):
		var to := _flat((_swing_at if not dash else foe_of_dash()).global_position - global_position).length()
		var there := maxf(to - 1.5, 0.0) / float(Combat.cfg().npc.moves.lunge.speed)
		return maxf(_windup_left, 0.0) + there + (0.02 if dash else 0.0)
	return _windup_left


func foe_of_dash() -> Node3D:
	return fighter.dash_at


## Takes aim at somebody (a red one: a guard is no use against lead).
func aim_at(target: Node3D) -> void:
	_attack_kind = "shot"
	_swing_at = target
	_windup_left = float(Combat.npc_gun(weapon).aim)
	if _rig:
		_rig.once("rifle_idle" if _item().get("long", false) else "pistol_idle_aim", _windup_left)
		Glint.warn(_rig.body.HandNode(true), Glint.RED, Vector3(0, 0, 0.25), _till_hit, _swing_at == _player())
	else:
		_material.albedo_color = HEAVY_COLOR


## A word shouted in a fight (data/combat.json "words"), not too often.
var _shout_wait := 0.0


func shout(kind: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _shout_wait or sparring or knocked_out:
		return
	var words: Array = Fighter.cfg().words.get(kind, [])
	if words.is_empty() or randf() > 0.55:
		return
	_shout_wait = now + randf_range(5.0, 11.0)
	say_line(str(words[randi() % words.size()]), 1.8, false)


const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")


## Their blow found a wall, a fence, a crate instead: it takes it.
func _into_what_stands(heavy: bool) -> void:
	var j: Array = Force.Strength.blow(str(_blade().get("family", "fists")), power, heavy)
	Force.strike(self, _reach() + 0.4, -global_basis.z, float(j[0]), str(j[1]), str(name))


## What their weapon does with a blow on this one (data/combat.json weapons, as with yours): hard on a turned back, hard on a guard.
func _with_weapon(blow: float, at: Node3D) -> float:
	var how: Dictionary = Combat.family(_blade())
	var way := _flat(at.global_position - global_position).normalized()
	var faces: Vector3 = at.fighting_way() if at.has_method("fighting_way") else -at.global_basis.z
	if float(how.back) > 1.0 and faces.dot(way) > 0.45 and (fighter == null or fighter.ease_for(at) <= 1.0):
		blow *= minf(float(how.back), 1.6)
	if at.has_method("strain_guard"):
		blow += at.strain_guard(blow, float(how.guard), float(how.pierce))
	return blow


func _finish_attack() -> void:
	_material.albedo_color = _color
	_cooldown_left = _stats.attack_cooldown
	if not _rig:
		var tween := create_tween()
		tween.tween_property(_fist, "position:z", -1.0, 0.06)
		tween.tween_property(_fist, "position:z", -0.45, 0.15)
	var player := _player()
	var hit := false
	var blow_at := _swing_at if is_instance_valid(_swing_at) else player
	var to_them := _flat(blow_at.global_position - global_position)
	var before_them := to_them.length() < 0.7 or (-global_basis.z).dot(to_them.normalized()) > 0.25  # (step round them and the blow goes by)
	if not _attack_kind in ["shot", "throw"] and before_them and to_them.length() <= _reach() + 0.5 and not Reach.hand(self, global_position, blow_at.global_position):
		before_them = false  # (a wall, a floor, a shut door between: ADR-023, law 2)
		if not (fighter and Combat.cfg().npc.moves.has(_attack_kind)):
			_into_what_stands(_attack_kind in ["heavy", "shove", "knockdown"])
	if _attack_kind == "shot":
		_fire(blow_at)
	elif _attack_kind == "throw":
		if fighter:
			fighter.throw_now(blow_at)
	elif fighter and Combat.cfg().npc.moves.has(_attack_kind):  # a technique of theirs
		_size_up()
		hit = fighter.finish(_attack_kind, blow_at, (float(_stats.attack_damage) + float(_blade().get("damage", 0.0)) * float(Combat.cfg().npc.blade_share)) * _blow_mult)
	elif blow_at != player:  # one of them hits another
		if (not blow_at.out_of_it() or blow_at.given_up and _no_quarter(blow_at)) and before_them and to_them.length() <= _reach() + 0.5:
			var red := _attack_kind in ["heavy", "shove", "knockdown", "grab"]
			var blow := (float(_stats.attack_damage) + float(_blade().get("damage", 0.0)) * float(Combat.cfg().npc.blade_share)) * _blow_mult
			blow = _with_weapon(blow, blow_at)
			hit = blow_at.take_hit(maxi(1, int(round(blow * Order.fight_factor(power, blow_at.power)))), global_position, float(_stats.attack_knockback) * (2.2 if _attack_kind == "shove" else (1.4 if red else 0.5)), str(name), red)
			if hit and _attack_kind in ["knockdown", "grab"]:
				blow_at.knock_down()  # (taken hold of and thrown, or kicked off their feet)
	elif before_them and _flat(player.global_position - global_position).length() <= _reach() + 0.25:
		_size_up()
		var damage := int(round(_with_weapon((float(_stats.attack_damage) + float(_blade().get("damage", 0.0)) * float(Combat.cfg().npc.blade_share)) * _blow_mult, player)))
		hit = true
		match _attack_kind:
			"grab":
				player.grab(self)
			"knockdown":
				hit = player.take_hit(damage, global_position, _stats.attack_knockback * 1.5, self, true)
				if hit:
					player.knock_down()
			"heavy":
				hit = player.take_hit(int(round(damage * float(Combat.cfg().heavy.enemy_damage))), global_position, _stats.attack_knockback * 1.5, self, true)
			"shove":
				hit = player.take_hit(damage, global_position, _stats.attack_knockback * 2.4, self, true)
			_:
				hit = player.take_hit(damage, global_position, float(_stats.attack_knockback) * 0.6, self)
	_attack_kind = "punch"
	_blow_mult = 1.0
	if fighter:
		fighter.after(hit)
	_swing_at = null


func _item() -> Dictionary:
	return Errands.items.items.get(weapon, {})


func has_gun() -> bool:
	return _item().get("kind") == "gun"


## The same weapon in the make somebody of their strength would carry (src/sim/arsenal.gd).
func made_well(id_: String) -> String:
	if id_ == "" or id_.contains("+"):
		return id_
	return id_ + preload("res://src/sim/arsenal.gd").make_for(Combat.rank_index(power), str(id) + real_name)


## The blade in their hand ({} = fists or a gun).
func _blade() -> Dictionary:
	var item: Dictionary = _item()
	return item if item.get("kind") == "weapon" else {}


func _reach() -> float:
	return float(_stats.attack_range) + float(_blade().get("reach", 0.0))


func _can_shoot(player: Node3D, distance: float) -> bool:
	var gun: Dictionary = Combat.npc_gun(weapon)
	return has_gun() and not sparring and _gun_wait == 0.0 and _cooldown_left == 0.0 \
		and distance >= float(gun.min) and distance <= float(gun.range) and _clear_shot(player)


func _clear_shot(player: Node3D) -> bool:
	return _clear_line(global_position, player.global_position)


## Nothing solid between somebody standing at `from` and somebody at `to`.
func _clear_line(from: Vector3, to: Vector3) -> bool:
	return Reach.clear(self, from + Vector3.UP * 1.4, to + Vector3.UP * 1.1)


## The aim is over: one real ball (or a handful of pellets), out of their own bag, along a real line (shot.gd): a dodge, a wall, somebody
## else or a bad hand saves you.
func _fire(target: Node3D) -> void:
	_gun_wait = float(Combat.npc_gun(weapon).reload)
	_face(_flat(target.global_position - global_position))
	if target == _player():
		_size_up()
	preload("res://src/view/npcs/shot.gd").fire(self, target)


## Opens the conversation if nothing else is going on (no menu, no boat, no fight near).
func _start_talk() -> void:
	talked()  # even if it can't open now: don't keep chasing the player
	_set_action("idle")
	var box := get_tree().get_first_node_in_group("dialogue_box")
	var player := _player()
	if box == null or box.is_open() or get_tree().paused or SaveGame.dying or player._boat or player.is_busy():
		return
	if _hostile_near(player.global_position, 12.0):
		return
	box.greet(self)  # they say it over their head; only YOU open the talk box (T)


## The player broke free of this character's grab: they stumble.
func grab_broken() -> void:
	_stagger_left = 1.0
	velocity = _flat(global_position - _player().global_position).normalized() * 4.0
	say_line(tr("Argh! Slippery..."), 2.0)


## Held the player long enough: throw them down.
func grab_finished() -> void:
	var player := _player()
	if player.global_position.distance_to(global_position) > _reach() + 1.2 or not Reach.hand(self, global_position, player.global_position):
		return
	player.take_hit(int(_stats.attack_damage) * 2, global_position, _stats.attack_knockback * 2.0, self)
	player.knock_down()
	say_line(tr("Down you go!"), 2.0)


## Visible help: a stone from the ground at their feet, thrown at the target: it flies like any thrown thing and hits what it meets.
func _throw_stone(target: Node3D) -> void:
	if on_a_deck() or swimming:  # (no stones there)
		return
	var from := global_position + Vector3.UP * 1.5
	var to := target.global_position + Vector3.UP * 1.1
	to += _flat(target.velocity) * (from.distance_to(to) / 16.0) if "velocity" in target else Vector3.ZERO  # (where they will be when it gets there: every stone fell behind whoever ran)
	if not Reach.clear(self, from, to) or fighter != null and fighter.friend_between(target):
		return
	if _rig:
		_rig.once("Throw", 0.5)
	var stone: Node3D = load("res://src/view/player/thrown.gd").new()
	get_parent().add_child(stone)
	stone.fly(self, "stone", {"kind": "stone", "look": "stone", "damage": int(_stats.help_damage), "speed": 16.0}, from, to)


## The one door of death (law 11): health 0, whoever or whatever did it. Never comes back.
func _die(by: String = "player") -> void:
	Mortal.die(self, by)


## Its public name.
func kill(by: String = "player") -> void:
	_die(by)


## They give in (to `to`, or to whoever is there): kneeling, weapon down, alive.
func give_up(to: Node3D = null) -> void:
	Mortal.give_up(self, to)


## Down on the ground, dead or tied up.
func _lie() -> void:
	_falls_count += 1
	chore = {}
	if hidden != null:
		come_out()
	creeps(false)
	_down_left = 0.0
	health.invulnerable = false
	knocked_out = true
	given_up = false
	if Transit.moving(self):
		Transit.stop(self)
	_drop_fetch()
	_set_action("idle")
	_windup_left = 0.0
	velocity = Vector3.ZERO
	pastime.stop(self)
	_abed = false
	_night = {}
	ensure_model()
	_material.albedo_color = _color
	_model.visible = true
	if _rig:
		_rig.awake(true)
		_rig.stance("")
		_rig.look_at(Vector3.INF)
		_rig.mood(0.0, 0.0, 0.0, 0.0)
		_rig.body.OnGround = true
		_rig.once(["death_a", "death_b", "death_c", "death_d"][posmod(hash(str(name)) + _falls_count, 4)])  # ends lying on the ground and stays there
	else:
		_model.rotation.z = PI / 2.0  # lie down
		_model.position.y = 0.4
	set_physics_process(false)
	$CollisionShape3D.set_deferred("disabled", true)
	_update_label()



## Something you talked them into (src/view/deeds.gd): once the one they went after is down, a killer finishes them,
## a robber takes their purse and brings it to you; someone who came along goes home after a day.
func _deed_tick() -> void:
	var world := get_node("/root/World")
	if has_meta("follow_until") and float(world.clock.minutes) > float(get_meta("follow_until")):
		remove_meta("follow_until")
		following = false
		say_line(Talk.line(self, "follow_end"), 5.0)
	if has_meta("leads"):
		TalkActs.leading(self)
		return
	if has_meta("outing") and get_meta("outing").has("told") and (following or float(world.clock.minutes) > float(get_meta("outing").until)):  # sent somewhere by you, long enough
		remove_meta("outing")
		_update_routine()
	var lent: Dictionary = get_meta("swayed", {})
	if int(lent.get("lent", 0)) > 0 and float(world.clock.minutes) > float(lent.get("due", INF)):  # you never paid them back
		lent.due = INF
		memory.remember("never_paid_me_back", "player", -15.0)
	if has_meta("go_find"):  # looking for somebody you sent them to
		Deeds.finding(self)
		return
	if has_meta("news_for_you") and _player().global_position.distance_to(global_position) < 4.0:
		say_line(str(get_meta("news_for_you")), 6.0)
		remove_meta("news_for_you")
		following = false
		return
	if has_meta("trails"):
		Deeds.trailing(self)
		return
	if has_meta("distracts"):
		Deeds.distracting(self)
		return
	if has_meta("errand"):
		var them: Variant = get_meta("errand")
		if not is_instance_valid(them) or them.out_of_it():
			remove_meta("errand")
			remove_meta("deed")
		elif global_position.distance_to(them.global_position) < 2.2 and Reach.hand(self, global_position, them.global_position):
			var what := String(get_meta("deed"))
			remove_meta("errand")
			remove_meta("deed")
			Deeds.arrive(self, what, them)
		return
	if has_meta("loot_item"):
		var owner := _player()
		following = true
		if Bag.count(self, str(get_meta("loot_item"))) < 1:  # (they have lost it)
			remove_meta("loot_item")
			following = false
		elif owner and owner.global_position.distance_to(global_position) < 3.0 and Reach.hand(self, global_position, owner.global_position, [owner._boat]):
			var item := String(get_meta("loot_item"))
			remove_meta("loot_item")
			Bag.use(self, item)
			following = false
			owner.bag[item] = int(owner.bag.get(item, 0)) + 1
			say_line(Talk.line(self, "deed_loot"), 5.0)
			SaveGame.say(tr("%s gave you: %s.") % [display_name, tr(Errands.items.items[item].name)])
		return
	if has_meta("loot"):
		var p := _player()
		following = true
		if p and p.global_position.distance_to(global_position) < 3.0 and Reach.hand(self, global_position, p.global_position, [p._boat]):
			var n := mini(int(get_meta("loot")), int(coins))
			remove_meta("loot")
			following = false
			coins -= n
			p.coins += n
			say_line(Talk.line(self, "deed_loot"), 5.0)
			SaveGame.say(tr("%s gave you %d coins.") % [display_name, n])
		return
	if not has_meta("deed") or not is_instance_valid(foe):
		return
	var deed := String(get_meta("deed"))
	if not foe.dead and (not foe.given_up or deed == "kill"):
		return  # (a killer goes on till it is done)
	remove_meta("deed")
	if deed == "rob":  # out of their hands, or out of their pockets
		var taken := floorf(float(foe.coins) * (1.0 if foe.dead else 0.8))
		foe.coins -= taken
		coins += taken
		if taken > 0.0:
			set_meta("loot", int(taken))
	say_line(Talk.line(self, "deed_done"), 5.0)
	Deeds.caught(self, "kill" if foe.dead else deed, foe)
	foe = null


## Goes to somebody lying there: to bury the dead, to cut the bound loose (src/view/bodies.gd picks who).
func fetch(body: Node3D) -> void:
	fetching = body
	_holding = false
	_dig_left = 0.0
	_fetch_left = FETCH_SECONDS + _flat(body.global_position - global_position).length() / 1.5
	_think_left = 0.0
	if body.dead:
		say_line(tr("Somebody's dead! Help me move them."), 4.0)
	else:
		Mortal._say(self, "unties")


## The fetcher's side: reach them, get the body up, carry it all the way to its grave, and dig.
func _carry(delta: float) -> void:
	if fetching == null or not chore.is_empty():
		return
	if not is_instance_valid(fetching) or not (fetching.dead or fetching.bound) or fetching.gone:
		fetching = null
		_holding = false
		_dig_left = 0.0
		return
	_fetch_left -= delta
	if not _holding:
		if _flat(fetching.global_position - global_position).length() < 1.6 and (fetching.has_meta("stowed") or Reach.hand(self, global_position, fetching.global_position)):
			if fetching.bound:
				var freed := fetching
				fetching = null
				if _rig:
					_rig.once("fixing_kneeling", 1.6)
				Mortal.loosen(freed, self)
				return
			_holding = true
			fetching.set_meta("borne", true)
			_carry_to = Errands.bodies.yard(fetching.global_position)
			_fetch_left = FETCH_SECONDS + _flat(_carry_to - global_position).length() / float(Mortal.Mercy.cfg().body.walk)
		elif _fetch_left <= 0.0:
			fetching.set_meta("no_way", Time.get_ticks_msec() + 240000)  # (walls between: nobody is sent again for a while)
			_drop_fetch()
		return
	if _dig_left > 0.0:  # the body lies beside the hole
		_dig_left -= delta
		if _dig_left <= 0.0:
			var body := fetching
			fetching = null
			_holding = false
			body.remove_meta("borne")
			Errands.bodies.bury(body, _carry_to)
			if randf() < 0.7:
				Mortal._say(self, "grave")
		return
	fetching.global_position = global_position + Vector3.UP * 1.1
	fetching.rotation.y = rotation.y + PI / 2.0
	if _flat(_carry_to - global_position).length() < 1.6 or _fetch_left <= 0.0:  # (no way on: then it is here)
		if _fetch_left <= 0.0:
			if not get_tree().get_first_node_in_group("world_gen").town_at(global_position).is_empty():
				_drop_fetch()
				return
			_carry_to = global_position - global_basis.z * 1.2
		_dig_left = float(Mortal.Mercy.cfg().body.dig_seconds)
		var beside := _carry_to + _flat(global_position - _carry_to).normalized().rotated(Vector3.UP, 1.2) * 1.3
		fetching.global_position = Vector3(beside.x, global_position.y, beside.z)


func _drop_fetch() -> void:
	if _holding and is_instance_valid(fetching):
		fetching.global_position = global_position
		fetching.remove_meta("borne")
		Errands.bodies.let_fall(fetching)
	fetching = null
	_holding = false
	_dig_left = 0.0


func _exit_tree() -> void:
	if (has_meta("purse_of") or has_meta("arms_of") or bag_from != "") and is_queued_for_deletion():
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen and not gen.is_queued_for_deletion():
			Bag.close(self)
			gen.hand_back(self)


## In the ground, or the sea's: out of the world, and the island hears of the death (src/view/bodies.gd).
func take_away() -> void:
	if not dead or gone:
		return
	gone = true
	visible = false
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen:
		gen.buried(self)  # (last: one of the crowd leaves the tree here)


## Back on their feet at `where`, with the health they have: the bound set free, or anybody made ready by a load (never the dead in play).
func _rise(where: Vector3) -> void:
	global_position = where
	velocity = Vector3.ZERO
	if has_meta("stowed"):
		remove_meta("stowed")
		visible = true
	remove_meta("told")
	remove_meta("borne")
	_model.basis = Basis.IDENTITY
	_model.position.y = 0.0
	pastime.stop(self)
	_abed = false
	_night = {}
	if _rig and knocked_out:
		_rig.once("Lie_StandUp", 1.6)
	knocked_out = false
	dead = false
	bound = false
	given_up = false
	_gave_to = null
	Errands.bodies.drop(self)
	if gone:
		gone = false
		visible = true
	$CollisionShape3D.set_deferred("disabled", false)
	set_physics_process(true)
	_update_label()


## Save/load (src/view/save_game.gd). Whoever lies there is saved where they lie, bound (and until when) or dead.
func save_state() -> Dictionary:
	return {"position": Save.vec_to(global_position if hidden == null else _hid_from),
		"bound_until": _bound_until if bound else 0.0, "given_up": given_up, "bandaged": has_meta("bandaged"), "loot": get_meta("loot", 0), "leaves": has_meta("leaves"), "counted": has_meta("counted"), "head_off": has_meta("head_off"), "settled_on": get_meta("settled_on", ""), "loot_item": get_meta("loot_item", ""), "dead": dead, "gone": gone, "died": _died_minutes,
		"health": health.current, "memory": Save.memory_to(memory),
		"needs": needs.duplicate(), "goal": goal, "last_reflection_day": last_reflection_day,
		"coins": coins, "following": following, "last_talk_minutes": _last_talk_minutes,
		"last_seen_minutes": last_seen_minutes, "last_seen_pos": Save.vec_to(last_seen_pos), "known": known.duplicate(),
		"debts": debts.duplicate(), "life_log": life_log.duplicate(true), "ate_day": ate_day, "goods": goods.duplicate(),
		"island": island, "routine": _routine.duplicate(true), "home": Save.vec_to(_home),
		"weapon": "" if has_meta("arms_of") else weapon, "bag": bag.duplicate(), "bag_from": bag_from, "trained": trained, "aboard": aboard, "home_island": home_island, "told_me": get_meta("told_me", []), "swayed": get_meta("swayed", {}),
		"health_max": health.maximum, "disarmed": weapon != born_weapon and not has_meta("arms_of"), "lived_at": get_node("/root/World").clock.minutes, "voyage": Voyages.save_of(self),
		"lives": [_stats.home[0], _stats.home[1], float(_stats.get("home_y", 0.0))] if _stats.get("home") is Array else []}


func load_state(data: Dictionary) -> void:
	_windup_left = 0.0
	_stagger_left = 0.0
	_afloat = 0.0
	_set_action("idle")
	_rise(Save.vec_from(data.get("position"), _home))
	health.current = clampi(int(Save.number(data.get("health"), health.maximum)), 1, health.maximum)
	for m: String in ["counted", "crew_counted", "ran", "let_be", "struck_you", "struck_first", "led", "bandaged", "go_find", "carries_for", "loot", "loot_item", "leaves", "head_off", "settled_on", "crew_was"]:
		remove_meta(m)
	for m: String in ["counted", "head_off"]:
		if data.get(m) == true:
			set_meta(m, true)
	if data.get("settled_on") is String and data.settled_on != "":
		set_meta("settled_on", data.settled_on)
	if data.get("leaves") == true:
		set_meta("leaves", true)
	if Save.number(data.get("loot"), 0.0) >= 1.0:
		set_meta("loot", maxi(int(data.loot), 0))
	if data.get("loot_item") is String and Errands.items.items.has(data.loot_item):
		set_meta("loot_item", data.loot_item)
	if data.get("bandaged") == true:
		set_meta("bandaged", true)
	Save.memory_from(memory, data.get("memory"))
	var saved_needs: Variant = data.get("needs")
	if saved_needs is Dictionary:
		for k: String in ["hunger", "rest"]:
			needs[k] = clampf(Save.number(saved_needs.get(k), needs[k]), 0.0, 1.0)
	var sw: Variant = data.get("swayed")
	if sw is Dictionary and sw.get("used") is Dictionary and sw.get("moved") is Dictionary and sw.moved.values().all(func(m: Variant) -> bool: return m is Array and m.size() == 2):
		set_meta("swayed", sw.duplicate(true))
	var told: Variant = data.get("told_me")
	if told is Array and not told.is_empty():
		set_meta("told_me", told.filter(func(x: Variant) -> bool: return x is String).map(func(x: String) -> String: return x.left(160)).slice(-6))
	var saved_goal: Variant = data.get("goal")
	goal = saved_goal if saved_goal is String and talk.get("goals", {}).has(saved_goal) else "none"
	last_reflection_day = int(Save.number(data.get("last_reflection_day"), 0))
	_refresh_name()
	coins = maxf(Save.number(data.get("coins"), coins), 0.0)
	following = data.get("following") == true
	sparring = false
	_last_talk_minutes = Save.number(data.get("last_talk_minutes"), -1.0)
	last_seen_minutes = Save.number(data.get("last_seen_minutes"), -1.0)
	last_seen_pos = Save.vec_from(data.get("last_seen_pos"), global_position)
	debts = {}
	var saved_debts: Variant = data.get("debts")
	if saved_debts is Dictionary:
		for k: Variant in saved_debts:
			if k is String and (saved_debts[k] is float or saved_debts[k] is int):
				debts[k] = maxf(float(saved_debts[k]), 0.0)
	life_log = []
	for e: Variant in data.get("life_log", []) if data.get("life_log") is Array else []:
		if e is Dictionary and e.get("text") is String and (e.get("minutes") is float or e.get("minutes") is int):
			life_log.append({"minutes": float(e.minutes), "text": e.text, "with": str(e.get("with", ""))})
	ate_day = int(Save.number(data.get("ate_day"), -1))
	goods = {}
	var saved_goods: Variant = data.get("goods")
	if saved_goods is Dictionary:
		for g: Variant in saved_goods:
			if g is String and (saved_goods[g] is float or saved_goods[g] is int):
				goods[g] = maxf(float(saved_goods[g]), 0.0)
	if data.get("island") is String and not island.is_empty():  # they may have moved island (migration)
		island = data.island
	if data.get("weapon") is String and (data.weapon == "" or Errands.items.items.has(data.weapon)):
		weapon = data.weapon  # (one you took from them stays taken)
	chore = {}
	hidden = null
	_in_hay = false
	creeps(false)
	bag = Bag.clean(self, data.get("bag"))
	bag_from = str(data.bag_from) if data.get("bag_from") is String else ""
	trained = clampf(Save.number(data.get("trained"), 0.0), 0.0, 1000000.0)
	power = _own_power + trained
	home_island = data.home_island if data.get("home_island") is String and data.home_island != "" else island
	if data.get("aboard") == true:
		_set_aboard(true)
	elif aboard:
		_set_aboard(false)
	if Routine.valid(data.get("routine")):
		_routine = data.routine
	_home = Save.vec_from(data.get("home"), _home)
	var lives: Variant = data.get("lives")
	if lives is Array and lives.size() == 3 and lives.all(func(v: Variant) -> bool: return v is float or v is int) and _stats.has("home"):
		_stats.home = [float(lives[0]), float(lives[1])]  # (they may have moved house)
		_stats.home_y = float(lives[2])
	Voyages.load_into(self, data.get("voyage"))
	known.clear()
	for f: Variant in data.get("known", []) if data.get("known") is Array else []:
		if f is String:
			known.append(f)
	_last_minutes = -1.0  # don't count the time jump of a load as hours of hunger
	set_meta("frozen_at", get_node("/root/World").clock.minutes)  # (and they stand where the save says)
	_died_minutes = Save.number(data.get("died"), 0.0)
	_knowers = []  # shortcut: who knew isn't saved; whoever sees the body again finds it
	if data.get("dead") == true:
		dead = true
		health.current = 0
		_lie()
		if data.get("gone") == true:
			gone = true
			visible = false
		else:
			Errands.bodies.add(self)
	else:
		# (a save from before law 11 has people lying "out cold": they are simply tired, and up)
		var until := Save.number(data.get("bound_until"), 0.0)
		if until > get_node("/root/World").clock.minutes:
			Mortal.bind(self, "", (until - float(get_node("/root/World").clock.minutes)) / 60.0)
		elif data.get("given_up") == true:
			Mortal.give_up(self, null, true)
	_update_label()


func _update_label() -> void:
	if _stats.get("hidden_name", false):  # only what you've discovered: the name by talking, the rest by seeing
		var parts: Array = []
		if memory.has("introduced"):
			parts.append(real_name)
		var trade := shown()
		if not trade.is_empty() and not has_meta("soldier_of"):  # (in ranks the uniform says it: only the officer is named)
			parts.append(", ".join(trade.map(func(f: String) -> String: return tr(f))))
		if out_of_it():
			parts.append(tr("dead" if dead else ("tied up" if bound else "given in")))
		_label.text = "  ·  ".join(parts)
		return
	if has_meta("unit") and health.current == health.maximum and not knocked_out:  # an officer at ease: rank and name only
		_label.text = display_name
		return
	_label.text = display_name + ("  ·  " + tr("dead" if dead else ("tied up" if bound else "given in")) if out_of_it() else "")


## What may stand over their head: whom they serve and what they do. What they are LIKE is for you to find out (developer, 2026-12-27:
## "friendly or not or angry, those should be for the player to discover, not labels everywhere").
func shown() -> Array:
	return known.filter(func(f: String) -> bool: return f in [str(_stats.get("role", "")), str(_stats.get("faction_label", faction)), "marine", "pirate", "sailor"])


func _hostile_near(point: Vector3, radius: float) -> Node3D:
	for other: Node3D in get_tree().get_nodes_in_group("enemy"):
		if other != self and other.global_position.distance_to(point) < radius:
			return other
	return null


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


## Turning as people do: a moment, not a jump.
func _face_softly(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-9.0 * get_physics_process_delta_time() * _stride))


func _face(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001:
		rotation.y = atan2(-direction.x, -direction.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
