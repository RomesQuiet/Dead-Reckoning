extends CharacterBody3D
## Sailboat. While a driver is aboard: W = sail (wind-powered, or row if the wind is against you),
## S = row backwards, A/D = steer, Z/X = ease the sail out / pull it in (trim; pad LB/RB).
## Rules: src/sim/sailing.gd. Stats: data/boats/sloop.json. Wind: World autoload.
## The physics body stays level on the flat sea; the model, the helm and you ride the waves (floating.gd).
## A bigger ship is heavier: slower to gather way and to come about, she carries her way and slips to leeward.

const WORLD_RADIUS := 100700.0  ## keep boats in the sea the islands are in (data/worldgen.json world_radius + margin)
const Save := preload("res://src/sim/save.gd")
const Data := preload("res://src/sim/data.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const Sfx := preload("res://src/view/sfx.gd")
const STORM_START := 100300.0  ## the storm wall: from here the boat is pushed back and battered (world_gen.gd draws it)
const STORM_PUSH := 18.0  ## m/s of push back at the wall's heart
const STORM_DAMAGE := 4.0  ## hull per second inside the storm

var stats: Dictionary = Data.load_json("res://data/boats/sloop.json")
const Order := preload("res://src/sim/order.gd")
var ship_class := "boat"  ## ADR-005: bought at a shipyard (data/order.json ships); apply_class() refits the boat
var guns := 6
var gun_damage := 1.0
var _base: Dictionary = {}
var _style: Dictionary = {}
var driver: Node3D = null
var trim: float = 0.5  ## 0 = sail out (downwind), 1 = sail in (close to the wind)
var hull: float = 100.0
var cargo: Dictionary = {}  ## {good: units} in the hold (taken from merchant ships: ADR-001), saved
var bought: Dictionary = {}  ## {good: units} of the cargo you paid for (the rest is stolen: only a fence takes it), saved
var moored: bool = false  ## tied to a dock: repairs, doesn't move
var _speed: float = 0.0
var _start_transform: Transform3D
var _storm_damage := 0.0
var _squall_damage := 0.0
var _squall_said := 0.0
var _hands_off := 0.0  ## seconds since you last touched the sheets
var _thin := false  ## her sails let you see through them round the middle of the screen
var cheat_speed := 1.0  ## cheat console: multiplies sailing speed
var _storm_said := 0.0
var _yaw_rate := 0.0
var _riders: Array = []  ## [node, where it stands on a level boat]: they move with the hull
var _sails: Array = []
const Deck := preload("res://src/view/boat/deck.gd")
var deck := Deck.new()  ## where you walk, and the cannons
var holding := false  ## nobody at the helm while under way: she runs on as she was
var _wheel: Node3D
var _wheel_angle := 0.0
const ShipModel := preload("res://src/view/ship_model.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
const WreckPose := preload("res://src/view/wreck_pose.gd")
const SEA := -0.4
var sinking := -1.0  ## seconds she has been going down (-1 = afloat). She stays yours, helm and all, until the water takes you.
var _list := 0.0
var _sink_trim := 0.0
var prize := false  ## a ship you (or someone) took: she stays where left, and is gone for good once sunk
var gift := false  ## given to you and not yet boarded: marked (src/view/ship_gifts.gd)
var kept := {}  ## {upgrades, look} of a ship that was your own once
var slot := ""  ## her looks (data/assets.json), so a saved prize comes back the same
var captor: Node3D = null  ## the ship whose prize crew is sailing her
var souls: Array = []  ## [person, where on her]: still aboard a taken or sinking ship
var hand: Node3D = null  ## whoever took her helm (developer, 2026-12-13: anyone may)
const Helm := preload("res://src/sim/helm.gd")
var _fend := Vector3.ZERO  ## how she is being pushed clear of what she touches (m/s)
const HULLS := 64  ## collision layer 7: boats against boats
var touch: StaticBody3D  ## what others can touch of her
var _helm := Helm.new()
var _route: PackedVector2Array = []  ## where the hand is taking her
var _adrift := 0.0  ## seconds she has lain with nobody at her helm
var _helmsman: Node3D
var _tag: Node3D

@onready var seat: Node3D = $Seat
@onready var _float_height: float = global_position.y
@onready var _model: Node3D = _make_model_pivot()
@onready var _sail: Node3D = $Model/Sail


func _ready() -> void:
	_base = stats.duplicate(true)
	_make_wheel()
	_find_sails()
	add_to_group("hull")  # cannonballs hit it (ADR-002)
	hull = stats.hull
	_start_transform = global_transform
	deck.name = "Deck"
	add_child(deck)
	deck.fit(ship_class, guns, seat.position)
	_fit_hull()
	_tag = HeadTag.on(self, 250.0)


## Her solid shape is her hull's own outline (developer, 2026-12-13: the box didn't fit).
func _fit_hull() -> void:
	var m := ShipModel.model_of(self)
	if m:
		ShipModel.fit(get_node("CollisionShape3D") as CollisionShape3D, self, -0.3, float(ShipModel.CLASSES[m.get_meta("kind")].rail) * 0.5)
		# That one has no hollows and stays level: it pushes against docks, rocks and other ships only. What people, balls and
		# climbers meet is her real shape, which rolls with her (2026-12-27: from outside she was a closed block to half her rail).
		if touch == null:
			touch = StaticBody3D.new()
			touch.name = "Touch"
			touch.collision_layer = 4
			touch.collision_mask = 0
			touch.add_child(CollisionShape3D.new())
			add_child(touch)
			collision_layer = HULLS
			collision_mask |= HULLS
		(touch.get_child(0) as CollisionShape3D).shape = ShipModel.solid(m)
		m.solid = touch
		for other: Node in get_tree().get_nodes_in_group("boat") + [self]:
			if other.get("touch") != null:
				add_collision_exception_with(other.touch)
				(other as PhysicsBody3D).add_collision_exception_with(touch)
	if _tag:
		_tag.fit()


## The level of whoever commands her: you, the one who took her helm, or nobody (0).
func captain_level() -> int:
	if is_instance_valid(hand):
		return hand.level()
	var p := get_tree().get_first_node_in_group("player")
	if p and (driver != null or not prize):
		return preload("res://src/sim/progression.gd").level_for(p.xp)
	return 0


## How near her middle you must be to take hold of her.
func reach() -> float:
	return maxf(6.0, float(Order.ship(ship_class).length) * 0.5 + 2.0)


## The helm: a post and a spoked wheel in front of where the skipper stands; it turns as you steer.
func _make_wheel() -> void:
	var wood: Material = preload("res://src/view/prop_maker.gd").material("dark")
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.14, 1.0, 0.14)
	post.mesh = pm
	post.material_override = wood
	post.position = Vector3(0, 0.55, 1.86)
	post.name = "WheelPost"
	add_child(post)
	_wheel = Node3D.new()
	_wheel.position = Vector3(0, 1.15, 1.81)
	add_child(_wheel)
	for k in 4:  # four spokes through the middle = eight handles, plus a rim
		var spoke := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.7, 0.05, 0.05)
		spoke.mesh = sm
		spoke.material_override = wood
		spoke.rotation.z = k * PI / 4.0
		_wheel.add_child(spoke)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.28
	tm.outer_radius = 0.34
	rim.mesh = tm
	rim.rotation.x = PI / 2.0
	rim.material_override = wood
	_wheel.add_child(rim)


## Where the skipper's hands lie on the wheel's rim (left, right): they turn with it a little, then take a new hold.
func wheel_hands() -> Array:
	var b := deck.global_basis.orthonormalized()
	var turn := clampf(_wheel_angle, -0.55, 0.55)
	return [PI - 0.4 + turn, 0.4 + turn].map(func(a: float) -> Vector3: return _wheel.global_position + (b.x * cos(a) + b.y * sin(a)) * 0.34 + b.z * 0.04)


## Hull/Mast/Sail go under one "Model" node (looks only, separate from the physics body).
func _make_model_pivot() -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Model"
	add_child(pivot)
	for part in ["Hull", "Mast", "Sail"]:
		var n: Node3D = get_node(part)
		n.reparent(pivot, false)
	preload("res://src/view/assets.gd").dress(pivot, "boat_player", 0)
	return pivot


## The model's sails (nodes called Sail... inside the dressed "Model") and the things that stand on its deck.
func _find_sails() -> void:
	var dressed := _model.get_node_or_null("Model")
	_sails = dressed.find_children("Sail*", "Node3D", true, false) if dressed else []
	_riders = []
	for n: Node3D in [seat, get_node_or_null("WheelPost"), _wheel]:
		if n:
			_riders.append([n, Transform3D(Basis.IDENTITY, n.position)])


func forward_2d() -> Vector2:
	var f := -global_basis.z
	return Vector2(f.x, f.z)


const ShipWounds := preload("res://src/view/ship_wounds.gd")
const Force := preload("res://src/view/force.gd")
const MEND_HANDS := 1.2  ## points of hull a second at a quay, by one pair of hands
const MEND_SHARE := 0.5  ## a hull shot to nothing takes this share of the timber she was built of
const RAM_SHARE := 0.25  ## of the energy of two hulls meeting goes into breaking wood, the rest into shoving ships and water
var _wood := 0.0  ## timber already cut up and not yet nailed on


func _hands() -> int:
	var p := get_tree().get_first_node_in_group("player")
	return p.hands() if p and p.has_method("hands") and not prize else 0


## Units of timber one point of her hull takes.
func timber_a_point() -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var need: float = gen.order.Need(ship_class, "timber") if gen and gen.get("order") != null else 40.0
	return maxf(need, 10.0) * MEND_SHARE / maxf(float(stats.hull), 1.0)


## Planks her over: up to `points` of hull, as far as the timber in her hold (or on your back) goes. Returns what was mended.
func mend(points: float) -> float:
	points = minf(points, float(stats.hull) - hull)
	if points <= 0.0 or sinking >= 0.0:
		return 0.0
	var each := timber_a_point()
	while _wood < points * each:
		if not _take_timber():
			points = _wood / each
			break
	if points <= 0.0:
		return 0.0
	_wood -= points * each
	var was := hull
	hull = minf(hull + points, stats.hull)
	if int(hull / stats.hull * 14.0) > int(was / stats.hull * 14.0) or hull >= stats.hull:
		ShipWounds.mended(self, hull >= stats.hull)
	return points


## One unit of timber out of the hold, else out of your bag.
func _take_timber() -> bool:
	if int(cargo.get("timber", 0)) > 0:
		cargo.timber = int(cargo.timber) - 1
		if cargo.timber <= 0:
			cargo.erase("timber")
		if int(bought.get("timber", 0)) > int(cargo.get("timber", 0)):
			bought.timber = int(cargo.get("timber", 0))
	else:
		var p := get_tree().get_first_node_in_group("player")
		if p == null or prize or int(p.bag.get("wood", 0)) <= 0 or p._boat != self and p.global_position.distance_to(global_position) > 30.0:
			return false
		preload("res://src/sim/trade.gd").take(p.bag, "wood")
	_wood += 1.0
	return true


## She ran into something at speed: what she hit takes its share, by how squarely she struck it (src/view/force.gd).
func _bump(what: Object, at: Vector3, normal: Vector3, way: Vector3) -> void:
	if not what is Node3D or not is_instance_valid(what):
		return
	var other: Node = what
	while other != null and not other.is_in_group("hull"):
		other = other.get_parent()
	if other == self:
		return
	var closing: float = -(way - (other.lead() if other and other.has_method("lead") else Vector3.ZERO)).dot(Vector3(normal.x, 0.0, normal.z))
	if closing <= float(stats.damage_above_speed):
		return
	var long := float(Order.ship(ship_class).length)
	var theirs := float(other.hit_radius()) / 0.45 if other and other.has_method("hit_radius") else 0.0
	Force.hit(what, at, way, Force.Strength.ram(closing, long, theirs) * RAM_SHARE, "player" if driver != null else "", "ram")


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if driver:
		moored = false
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left") * minf(25.0 / maxf(Engine.time_scale, 0.01), 1.0)  # (50 and 75 times: the helm answers as at 25, or a tap turns her about)
		var haul := Input.get_axis("trim_out", "trim_in")
		_hands_off = 0.0 if haul != 0.0 else _hands_off + delta
		trim = clampf(trim + haul * 0.6 * delta, 0.0, 1.0)
		var sailors: int = driver.hands() if driver.has_method("hands") else 0
		if sailors > 0 and _hands_off > 1.5 - 0.35 * int(stats.get("rigging", 0)):  # a crew trims her for you, the quicker the more hands; take a sheet yourself and they leave it
			trim = move_toward(trim, Sailing.ideal_trim(Sailing.wind_angle(forward_2d(), World.wind_at(Vector2(global_position.x, global_position.z)))), minf(0.06 + 0.05 * (sailors + 2 * Errands.mates.posted("sails")), 0.5) * delta)
	if moored:
		if hull < stats.hull:
			mend(MEND_HANDS * (1.0 + 0.3 * mini(_hands(), 6)) * delta)  # (with timber you have: planks don't grow on her)
		if driver == null:  # tied up: it goes nowhere, and being put against a dock can't wreck it (fast travel sank boats)
			_speed = 0.0
			velocity = Vector3.ZERO
			return

	var flat_here := Vector2(global_position.x, global_position.z)
	var wind: Vector2 = World.wind_at(flat_here)  # the wind HERE (it differs from place to place)
	var drift: Vector2 = World.current_at(flat_here)  # the sea itself moves
	if sinking >= 0.0:
		_founder(delta)
		if sinking < 0.0:
			return  # gone
	elif captor != null and driver == null:
		_follow_captor(delta)
		return
	elif hand != null and driver == null:
		_follow_hand(delta)
		return
	var target := _speed if holding and driver == null else 0.0
	if throttle > 0.0:
		target = Sailing.target_speed(stats, forward_2d(), wind, trim) * throttle * cheat_speed * _seamanship() * (1.0 + 0.03 * mini(Errands.mates.posted("sails"), 3))
	elif throttle < 0.0:
		target = throttle * stats.reverse_speed
	if sinking >= 0.0:  # water in her: the helm still answers, but she is slower every moment
		target *= maxf(1.0 - sinking / _sink_time() * 1.6, 0.0)
	target *= get_node("/root/Naval").rigging(self)  # (chain shot in her sails)
	var weight := clampf(sqrt(7.0 / float(Order.ship(ship_class).length)), 0.35, 1.0)
	if target > 0.0:  # a big sea slows her, most heading into it, and a small hull suffers far more than a big ship
		var Waves := preload("res://src/sim/waves.gd")
		var into := maxf(-forward_2d().dot(Vector2.from_angle(Waves.swell)), 0.0)
		var size_share := clampf(float(Order.ship(ship_class).length) / 70.0, 0.0, 1.0)
		target *= 1.0 - clampf(clampf(Waves.state / 6.0, 0.0, 1.0) * (0.12 + 0.38 * into) * lerpf(1.5, 0.45, size_share), 0.0, 0.65)
	var push: float = stats.acceleration * weight
	if throttle >= 0.0 and absf(target) < absf(_speed):
		push *= 0.6  # sails off, she carries her way and slows only by the water's drag
	_speed = move_toward(_speed, target, push * delta)
	# The rudder bites with way on; a hull takes a moment to start swinging and to stop.
	var swing_rate: float = steer * stats.turn_rate * weight * clampf(absf(_speed) / 4.0, 0.3, 1.0)
	_yaw_rate = move_toward(_yaw_rate, swing_rate, stats.turn_rate * 3.0 * weight * delta)
	rotate_y(_yaw_rate * delta)

	var speed_before := absf(_speed)
	var own_way := _speed
	velocity = -global_basis.z * _speed  # stays flat on the water: no gravity
	if driver:  # leeway: a wind on the beam slips her sideways a little
		var side := global_basis.x
		velocity += side * wind.dot(Vector2(side.x, side.z)) * 0.05 * absf(_speed)
	var carried := Vector3(drift.x, 0.0, drift.y) if driver != null or holding else Vector3.ZERO  # (nobody aboard and not running on: she lies at anchor)
	if _fend != Vector3.ZERO:  # fended off: she comes away from what she lies against, and her bow with her
		carried += _fend
		var fwd := -global_basis.z
		var along := fwd - _fend.normalized() * fwd.dot(_fend.normalized())
		if fwd.dot(_fend) < 0.0 and along.length() > 0.05:
			rotate_y(clampf(fwd.signed_angle_to(along, Vector3.UP), -1.0, 1.0) * 0.6 * delta)
	velocity += carried  # the current carries the hull (and everyone aboard) along
	# Fast-forward: one step is metres long, so she slipped up gentle beaches the engine stops her on at usual speed (and outran the
	# ground being built). She grounds where it gets too shallow under her bow.
	if driver and Engine.time_scale > 1.0 and Vector2(velocity.x, velocity.z).length() > 0.1:
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen and gen.terrain:
			var way := Vector3(velocity.x, 0.0, velocity.z)
			var tip := global_position + way.normalized() * hit_radius()
			var next := tip + way * delta
			gen.terrain.stand_on(Vector2(next.x, next.z))
			var there: float = gen.terrain.terrain.height(next.x, next.z)
			if there > _float_height - 0.7 and there > gen.terrain.terrain.height(tip.x, tip.z):
				velocity = Vector3.ZERO
	var was_at := global_position
	move_and_slide()
	global_position.y = _float_height  # collisions must never lift or sink the boat
	# Hitting land/characters costs speed instead of keeping full throttle; hard hits damage the hull. The speed is how far
	# she really went this step (pushed up a beach and dropped back to the water, she went nowhere, whatever the slide said).
	var went := (global_position - was_at) / maxf(delta, 0.0001)
	went.y = 0.0
	_speed = (went - carried).dot(-global_basis.z)  # (speed through the water: the current is not her own way)
	if get_slide_collision_count() > 0 and absf(went.dot(-global_basis.z)) < absf(_speed):
		_speed = went.dot(-global_basis.z)  # aground or against a hull: the water running past is not way on her
	# (being shoved is not way of her own: a hull pressed against another took each push for speed and shot off, 2026-12-27)
	_speed = clampf(_speed, 0.0, speed_before) if own_way >= 0.0 else clampf(_speed, -speed_before, 0.0)
	if driver and driver.get("sailed") != null:
		driver.sailed += absf(_speed) * delta  # experience: every metre sailed makes you a better navigator
	if get_slide_collision_count() > 0:
		if speed_before - absf(_speed) > float(stats.damage_above_speed):
			var met := {}
			for k in get_slide_collision_count():
				var c := get_slide_collision(k)
				if not met.has(c.get_collider_id()):
					met[c.get_collider_id()] = true
					_bump(c.get_collider(), c.get_position(), c.get_normal(), -global_basis.z * own_way)
		take_damage(Sailing.crash_damage(stats, speed_before - absf(_speed)))
	# Pushing against a dock, a rock or a beach with the sail up: the hands shove her off (2026-12-27: she stuck there for good).
	var off := Vector3.ZERO
	if driver != null and throttle != 0.0 and absf(_speed) < 1.5:
		for k in get_slide_collision_count():
			off += get_slide_collision(k).get_normal()
		off.y = 0.0
	_fend = _fend.move_toward(off.normalized() * 1.1 if off.length() > 0.05 else Vector3.ZERO, delta * (4.0 if off != Vector3.ZERO else 1.2))

	var flat := Vector2(global_position.x, global_position.z)
	_storm(flat, delta)
	_squall(flat, delta)
	if flat.length() > WORLD_RADIUS:
		flat = flat.limit_length(WORLD_RADIUS)
		global_position = Vector3(flat.x, _float_height, flat.y)
		_speed = 0.0


func _process(_delta: float) -> void:
	var right := Vector2(global_basis.x.x, global_basis.x.z)
	var local_wind: Vector2 = World.wind_at(Vector2(global_position.x, global_position.z))
	var swing := (1.0 - trim) * 1.2 * (1.0 if local_wind.dot(right) >= 0.0 else -1.0)  # eased = swung out
	_sail.rotation.y = swing
	if _wheel:
		_wheel_angle = lerpf(_wheel_angle, (Input.get_axis("move_right", "move_left") * 1.4) if driver else 0.0, clampf(_delta * 6.0, 0.0, 1.0))
	var thin: bool = driver != null or (get_tree().get_first_node_in_group("player") != null and get_tree().get_first_node_in_group("player")._boat == self)
	if thin != _thin:  # aboard, your own sail must never hide where you are going (2026-12-26)
		_thin = thin
		for s: Node3D in _sails:
			for m: Node in [s] + s.find_children("*", "GeometryInstance3D", true, false):
				if m is GeometryInstance3D:
					m.set_instance_shader_parameter("thin", 1.0 if thin else 0.0)
	for s: Node3D in _sails:  # each sail swings round its mast: yards less than a boom
		s.rotation.y = swing * float(s.get_meta("swing", 1.0))
	var dressed := _model.get_node_or_null("Model")
	var motion: Transform3D = dressed.motion if dressed and "motion" in dressed else Transform3D.IDENTITY
	var down := _sink_pose()
	_model.transform = down
	var flag := get_node_or_null("Flag") as Node3D
	if flag and sinking >= 0.0 and flag.has_meta("level"):
		flag.set_deferred("transform", down * motion * (flag.get_meta("level") as Transform3D))
	motion = down * motion
	for r: Array in _riders:
		(r[0] as Node3D).transform = motion * (r[1] as Transform3D)
	deck.transform = motion
	if _wheel:
		_wheel.rotate_object_local(Vector3.BACK, _wheel_angle)
	if sinking >= 0.0 and driver and not driver.at_helm:  # walking her deck as it goes under
		driver.position.y = (motion * Vector3(driver.position.x, deck.helm.y, driver.position.z)).y
	_carry_souls(motion)
	if _tag:
		var share := hull / float(stats.hull)
		var shown := driver == null or share < 0.999  # (at your own helm and unhurt, nothing hangs in your view)
		_tag.say("", share if shown else 0.0, captain_level() if shown else 0)


## The barrier: a cursed storm wall rings the sea (the fixed heart of the story: uncover why, spec §9).
## Inside it the wind throws the boat back toward the middle and batters the hull.
func _storm(flat: Vector2, delta: float) -> void:
	var into := flat.length() - STORM_START
	_storm_said -= delta
	if into <= 0.0:
		return
	var strength := clampf(into / (WORLD_RADIUS - STORM_START), 0.0, 1.0)
	var push := -flat.normalized() * STORM_PUSH * strength * delta
	global_position += Vector3(push.x, 0.0, push.y)
	_storm_damage += STORM_DAMAGE * delta
	if _storm_damage >= 1.0:
		take_damage(int(_storm_damage))
		_storm_damage -= int(_storm_damage)
	if driver and _storm_said <= 0.0:
		_storm_said = 6.0
		SaveGame.say(tr("The cursed storm throws you back. Nobody knows what lies beyond it..."))


## Squalls (src/sim/navigation.gd, drawn by hazards.gd): they shove the boat, slow it and batter the hull.
func _squall(flat: Vector2, delta: float) -> void:
	_squall_said -= delta
	var hz := get_tree().get_first_node_in_group("hazards")
	if hz == null:
		return
	var e: Dictionary = hz.squall_at(flat)
	if e.is_empty():
		return
	global_position += Vector3(e.push.x, 0.0, e.push.y) * delta
	_speed *= 1.0 - minf(e.slow * 2.0 * delta, 0.5)
	_squall_damage += e.damage * delta
	if _squall_damage >= 1.0:
		take_damage(int(_squall_damage))
		_squall_damage -= int(_squall_damage)
	if driver and _squall_said <= 0.0:
		_squall_said = 8.0
		SaveGame.say(tr("A squall! The wind shoves the boat; get out of it."))


func hit_radius() -> float:
	return maxf(4.5, float(Order.ship(ship_class).length) * 0.45)


## Refits the boat as a ship class with upgrades (ADR-005): hull, speed, hold, crew room, guns, rudder, rigging; a bigger
## class gets its model, a longer hull and the helm further aft. Same class = upgrades only (the hull keeps its damage).
## style = your own paint, sails, figurehead, name (src/sim/ship_style.gd dressed(); {} = as the yard made her).
func apply_class(cls: String, levels: Dictionary, style: Dictionary = {}) -> void:
	if _base.is_empty():
		_base = stats.duplicate(true)
	var c := Order.ship(cls)
	var u := Order.with_upgrades(cls, levels, int(_base.get("hold", 40)))
	var changed := cls != ship_class
	stats = _base.duplicate(true)
	stats.hull = u.hull
	stats.max_speed = float(_base.max_speed) * float(u.speed)
	stats.turn_rate = float(_base.turn_rate) * float(u.turn)
	stats.acceleration = float(_base.acceleration) * float(u.gather)
	stats.hold = int(u.hold)
	stats.crew = int(c.crew)
	stats.rigging = int(levels.get("rigging", 0))
	var more_guns := guns != int(u.guns)
	guns = int(u.guns)
	gun_damage = float(u.damage)
	hull = stats.hull if changed else minf(hull, stats.hull)
	if not changed and style.hash() == _style.hash():
		if more_guns:
			deck.fit(ship_class, guns, seat.position)
		return
	ship_class = cls
	_style = style
	var dressed := _model.get_node_or_null("Model")
	if dressed:
		_model.remove_child(dressed)
		dressed.queue_free()
	_thin = false
	var made: Node3D = preload("res://src/view/assets.gd").dress(_model, slot if slot != "" else ("boat_player" if cls == "boat" else "pirate_" + cls), 0, style)
	var helm: Vector3 = made.get_meta("helm", Vector3(0, 0.3, 2.3)) if made else Vector3(0, 0.3, 2.3)
	if cls == "boat":
		helm = Vector3(0, 0.3, 2.3)
	seat.position = helm
	seat.basis = Basis.IDENTITY
	var wp := get_node_or_null("WheelPost") as Node3D
	if wp:
		wp.transform = Transform3D(Basis.IDENTITY, helm + Vector3(0, 0.25, -0.44))
	if _wheel:
		_wheel.transform = Transform3D(Basis.IDENTITY, helm + Vector3(0, 0.85, -0.49))
	_find_sails()
	deck.fit(ship_class, guns, helm)
	_fit_hull()
	if has_meta("wounds"):  # (a coat of paint mends no holes; another ship has none of the old one's)
		if changed:
			remove_meta("wounds")
			remove_meta("rig_cut_until")
		elif not ShipWounds.of(self).lost.is_empty():
			ShipWounds.redress(self)
		else:
			ShipWounds.show_all(self)


func hit(damage: int, _by_player: bool) -> void:
	take_damage(damage)


## Units of goods the hold can still take (data/boats/sloop.json "hold").
func hold_free() -> int:
	var used := 0
	for g: String in cargo:
		used += int(cargo[g])
	return maxi(int(stats.get("hold", 40)) - used, 0)


## Where she is going, for gunners who aim ahead of her.
func lead() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func take_damage(amount: int) -> void:
	if amount <= 0 or sinking >= 0.0:
		return
	var p := get_tree().get_first_node_in_group("player")
	if p and p.god:
		return
	Sfx.play(self, "crash")
	hull -= amount
	if hull <= 0.0:
		_sink()


## Destroyed: she fills and goes down where she is, with whoever is aboard (developer, 2026-12-13).
func _sink() -> void:
	hull = 0.0
	sinking = 0.0
	captor = null
	moored = false
	_list = randf_range(0.25, 0.7) * (1.0 if randf() < 0.5 else -1.0)
	_sink_trim = randf_range(0.15, 0.45) * (1.0 if randf() < 0.6 else -1.0)
	SaveGame.say(tr("The ship is going down!"))


func _sink_time() -> float:
	return WreckPose.duration(float(Order.ship(ship_class).length))


## How far down and over she is, on top of what the waves do.
func _sink_pose() -> Transform3D:
	if sinking < 0.0:
		return Transform3D.IDENTITY
	var k := clampf(sinking / _sink_time(), 0.0, 1.0)
	var lean := Basis.from_euler(Vector3(_sink_trim * smoothstep(0.3, 1.0, k), 0.0, _list * smoothstep(0.0, 0.7, k)))
	return Transform3D(lean, Vector3(0.0, -WreckPose.depth(float(Order.ship(ship_class).length), k), 0.0))


func _founder(delta: float) -> void:
	sinking += delta
	var down := _sink_pose()
	(get_node("CollisionShape3D") as CollisionShape3D).position.y = down.origin.y  # her shape goes down with her
	var WaterSim := preload("res://src/view/water_sim.gd")
	var length := float(Order.ship(ship_class).length)
	WaterSim.poke(global_position, clampf(length * 0.2, 1.5, 8.0), -0.03, 0.05 * delta * 60.0)
	if driver and driver.global_position.y < SEA - 1.2:
		driver.leave_sinking()  # the water has you: swim
	if sinking >= _sink_time():
		_gone_under()


## She is under. A prize is lost for good; your own boat is salvaged and towed back to the start.
func _gone_under() -> void:
	if driver:
		driver.leave_sinking()
	_carry_souls(_sink_pose())
	sinking = -1.0
	if prize:
		queue_free()
		return
	(get_node("CollisionShape3D") as CollisionShape3D).position.y = 0.0
	_model.transform = Transform3D.IDENTITY
	global_transform = _start_transform
	_speed = 0.0
	hull = stats.hull
	SaveGame.say(tr("Your boat sank! It was towed back to the start."))


## A prize crew takes her and sails after their own ship.
func captured_by(ship: Node3D) -> void:
	captor = ship
	moored = false
	if _helmsman == null:
		_helmsman = Node3D.new()
		seat.add_child(_helmsman)
		var rig := preload("res://src/view/rig.gd").attach(_helmsman, preload("res://src/view/people/looks.gd").person("prize hand %s" % name, {"role": "pirate"}))
		if rig:
			rig.loop("Unarmed_Idle")


func release_captor() -> void:
	captor = null
	if _helmsman:
		_helmsman.queue_free()
		_helmsman = null


func _follow_captor(delta: float) -> void:
	if not is_instance_valid(captor) or captor.is_queued_for_deletion():
		release_captor()
		return
	var to: Vector3 = captor.global_position + captor.global_basis.z * (captor.hit_radius() + hit_radius() + 8.0) - global_position
	to.y = 0.0
	if to.length() > 3.0:
		_steer_for(global_position + to, 9.0, delta)


## Someone takes her helm and sails her to the nearest dock.
func take_helm_by(who: Node3D) -> void:
	if not souls.any(func(r: Array) -> bool: return r[0] == who):
		souls.append([who, Vector3.ZERO])
	for r: Array in souls:
		if r[0] == who:
			r[1] = Vector3(deck.helm.x, deck.helm.y, deck.helm.z)
	who.given_up = false
	who.set_meta("on_ship", true)
	who.set_physics_process(false)
	var rig: Variant = who.get("_rig")
	if rig:
		rig.loop("Unarmed_Idle")
	hand = who
	moored = false
	_route = []
	var dock := _nearest_dock()
	if dock:
		var from: Vector3 = dock.get_meta("from")
		var to: Vector3 = dock.get_meta("to")
		var berth: Vector3 = to + (to - from).normalized() * reach()
		var here := Vector2(global_position.x, global_position.z)
		var there := Vector2(berth.x, berth.z)
		var gen := get_tree().get_first_node_in_group("world_gen")
		var router: Variant = gen.get("router") if gen else null
		_route = router.plan(here, there, World.clock.minutes) if router else PackedVector2Array([here, there])
		if not _route.is_empty():
			_route.remove_at(0)


func _nearest_dock() -> Node3D:
	var docks := get_tree().get_nodes_in_group("dock")
	docks.sort_custom(func(a: Node3D, b: Node3D) -> bool: return global_position.distance_squared_to(a.get_meta("to")) < global_position.distance_squared_to(b.get_meta("to")))
	return docks[0] if not docks.is_empty() else null


func _follow_hand(delta: float) -> void:
	if not is_instance_valid(hand) or hand.knocked_out:  # the helm is free again
		hand = null
		return
	if _route.is_empty():
		_step_ashore()
		return
	var to := Vector3(_route[0].x - global_position.x, 0.0, _route[0].y - global_position.z)
	if to.length() < (3.0 if _route.size() == 1 else 3.0 + hit_radius()):
		_route.remove_at(0)
		return
	_steer_for(global_position + to, float(stats.max_speed) * 0.6, delta)


## Whoever has her helm: she turns as fast as a hull her size can, slows where the turn is sharp, and stops against what is in the way.
func _steer_for(at: Vector3, fast: float, delta: float) -> void:
	var to := at - global_position
	var fwd := -global_basis.z
	var off := fwd.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)
	var turn := Helm.rate(hit_radius()) * 1.4 * delta
	rotate_y(clampf(off, -turn, turn))
	_speed = move_toward(_speed, minf(fast * clampf(1.15 - absf(off) / 1.6, 0.15, 1.0), to.length()), 2.0 * delta)
	var met := move_and_collide(-global_basis.z * _speed * delta)
	global_position.y = _float_height
	if met != null and _speed > 1.0:
		var square := absf(met.get_normal().dot(global_basis.z))
		if _speed * square > float(stats.damage_above_speed):
			_bump(met.get_collider(), met.get_position(), met.get_normal(), -global_basis.z * _speed)
			take_damage(Sailing.crash_damage(stats, _speed * square))
		_speed *= 1.0 - square


## In port: she is tied up, and whoever brought her in goes ashore.
func _step_ashore() -> void:
	moored = true
	var dock := _nearest_dock()
	var who := hand
	hand = null
	souls = souls.filter(func(r: Array) -> bool: return r[0] != who)
	who.remove_meta("on_ship")
	if dock:
		who.global_position = dock.get_meta("from") + Vector3.UP * 0.2
	who.set_physics_process(true)


## Tied up with somebody else's sailors on her deck: they walk off, glad to.
func _put_ashore() -> void:
	var dock := _nearest_dock()
	if dock == null or (dock.get_meta("to") as Vector3).distance_to(global_position) > 60.0:
		return
	var k := 0
	for r: Array in souls.duplicate():
		var n: Variant = r[0]
		if not is_instance_valid(n) or n.knocked_out or n == hand:
			continue
		souls.erase(r)
		n.remove_meta("on_ship")
		n.given_up = false
		n.global_position = (dock.get_meta("from") as Vector3).lerp(dock.get_meta("to"), 0.2 + 0.1 * k) + Vector3.UP * 0.2
		n.set_physics_process(true)
		k = mini(k + 1, 6)


## Adrift for a while: anyone aboard or swimming alongside takes her. Those on her go first.
func look_for_hand(seconds: float) -> void:
	if driver or captor or hand or sinking >= 0.0 or moored or not prize:
		_adrift = 0.0
		return
	_adrift += seconds
	if _adrift < 8.0:  # (time for you to get there first)
		return
	var on_her: Array = souls.map(func(r: Array) -> Variant: return r[0])
	var near: Array = on_her + get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return not n in on_her and not n.has_meta("on_ship") and Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length() < reach() + 2.0 and absf(n.global_position.y - global_position.y) < 8.0)
	for n: Variant in near:
		if is_instance_valid(n) and n.given_up and _adrift < 45.0:
			continue  # (they gave her up to you: only once you have clearly left her to them)
		if is_instance_valid(n) and not n.knocked_out and not n.dead and not n.following and not n.aboard and not n.has_meta("deckhand") and not str(n.id).begins_with("start_"):
			take_helm_by(n)
			return


## The people still on her go where she goes, and swim once the deck is under.
func _carry_souls(motion: Transform3D) -> void:
	if moored and not souls.is_empty() and sinking < 0.0:
		_put_ashore()
	for r: Array in souls.duplicate():
		var n: Variant = r[0]
		if not is_instance_valid(n):
			souls.erase(r)
			continue
		var at: Vector3 = global_transform * (motion * (r[1] as Vector3))
		n.global_position = at
		if sinking >= 0.0 and at.y < SEA - 1.0:
			souls.erase(r)
			n.remove_meta("on_ship")
			n.given_up = false
			n.set_physics_process(not n.knocked_out)
			if n.knocked_out:
				get_node("/root/Errands").bodies.let_fall(n)


## Tie up alongside a dock (called when the driver gets off near one).
func moor_at(where: Vector3, yaw: float) -> void:
	global_position = Vector3(where.x, _float_height, where.z)
	rotation.y = yaw
	_speed = 0.0
	velocity = Vector3.ZERO
	moored = true


func save_state() -> Dictionary:
	var out := {"position": Save.vec_to(global_position), "rotation_y": rotation.y, "hull": hull, "trim": trim, "moored": moored, "cargo": cargo.duplicate(), "bought": bought.duplicate(), "wounds": ShipWounds.save(self), "wood": _wood}
	if sinking >= 0.0:
		out.sinking = [sinking, _list, _sink_trim]
	var aboard_her: Array = []
	for r: Array in souls:
		if is_instance_valid(r[0]):
			aboard_her.append({"row": int(r[0].get_meta("row", -1)), "at": Save.vec_to(r[1]), "helm": r[0] == hand, "state": r[0].save_state()})
	if not aboard_her.is_empty():
		out.souls = aboard_her
	if prize:
		out.prize = {"class": ship_class, "slot": slot, "gift": gift, "kept": kept.duplicate(true)}
	return out


func load_state(data: Dictionary) -> void:
	var p := Save.vec_from(data.get("position"), global_position)
	var flat := Vector2(p.x, p.z).limit_length(WORLD_RADIUS)  # a hand-edited save can't put it off the map
	global_position = Vector3(flat.x, _float_height, flat.y)
	rotation.y = Save.number(data.get("rotation_y"), rotation.y)
	hull = clampf(Save.number(data.get("hull"), stats.hull), 1.0, stats.hull)
	trim = clampf(Save.number(data.get("trim"), 0.5), 0.0, 1.0)
	moored = data.get("moored") == true
	cargo = Save.counts(data.get("cargo"))
	bought = Save.counts(data.get("bought"))
	_wood = clampf(Save.number(data.get("wood"), 0.0), 0.0, 1.0)
	ShipWounds.load_state(self, data.get("wounds"))
	_speed = 0.0
	velocity = Vector3.ZERO
	sinking = -1.0
	var going: Variant = data.get("sinking")
	if going is Array and going.size() == 3:  # saved while going down: she goes on going down
		hull = 0.0
		sinking = maxf(Save.number(going[0], 0.0), 0.0)
		_list = clampf(Save.number(going[1], 0.3), -1.0, 1.0)
		_sink_trim = clampf(Save.number(going[2], 0.2), -1.0, 1.0)
	_load_souls(data.get("souls"))


## The people who were on her deck, back where they lay or stood.
func _load_souls(saved: Variant) -> void:
	souls = []
	hand = null
	var gen := get_tree().get_first_node_in_group("world_gen")
	var k := 0
	for e: Variant in saved if saved is Array else []:
		if not (e is Dictionary and e.get("state") is Dictionary):
			continue
		var at := Save.vec_from(e.get("at"), Vector3.ZERO)
		var where := global_transform * at
		var row := int(Save.number(e.get("row"), -1))
		var npc: Node3D = null
		if row >= 0 and gen and gen.population != null and row < gen.population.Count:
			npc = gen._bg[row] if gen._bg.has(row) else gen._spawn(row, where)
		elif row < 0:
			npc = get_node("/root/Naval").hand(100 + get_tree().get_nodes_in_group("npc").size() + k, where)  # an outsider
		k += 1
		if npc == null:
			continue
		npc.load_state(e.state)
		npc.set_meta("on_ship", true)
		npc.set_physics_process(false)
		npc.global_position = where
		souls.append([npc, at])
		if e.get("helm") == true:
			take_helm_by(npc)


## The skipper's Seamanship (ADR-004 R1): a better sailor gets more out of the same wind.
func _seamanship() -> float:
	var p := get_tree().get_first_node_in_group("player")
	return preload("res://src/sim/progression.gd").sail_mult(p.stats) if p and p._boat == self else 1.0
