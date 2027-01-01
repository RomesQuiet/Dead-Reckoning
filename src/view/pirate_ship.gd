extends Node3D
## A pirate crew's ship (ADR-002, sent by src/view/naval.gd). It sails near its hideout; if you're not one of the
## crew it comes for you and fires broadsides. Beat its hull to DISABLED and it stops: board it for its plunder
## (its crew fights you on deck). Sink it and it's gone.

const WATER_Y := -0.3
const SPEED := 10.0
const FIRE_RANGE := 45.0
const FIRE_EVERY := 4.0
const HULL := 100.0
const DISABLED := 0.3  ## share of hull at which it stops fighting and can be boarded
var crew_id := ""
var crew_name := ""
var home := Vector2.ZERO
var home_radius := 300.0
var home_name := ""  ## the hideout island: its crew are people from there
var hull := HULL
var _fire_left := 2.0
var _still := false
const SEES := 700.0
var _prey: Node3D = null  ## the trader they are after (ship_life.gd: alongside, they board her)
var _prey_left := 0.0
const Helm := preload("res://src/sim/helm.gd")
var _helm := Helm.new()
const ShipModel := preload("res://src/view/ship_model.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
const Progression := preload("res://src/sim/progression.gd")
const Combat := preload("res://src/sim/combat.gd")
var _tag: Node3D


func _ready() -> void:
	add_to_group("pirate_ship")
	add_to_group("hull")
	add_to_group("boardable")
	for part: Array in [[Vector3(3.0, 1.3, 9.0), Vector3(0, 0.4, 0), "#2a2a2a"], [Vector3(0.25, 8.0, 0.25), Vector3(0, 4.5, 0), "#3a2a1a"],
			[Vector3(0.1, 5.0, 4.4), Vector3(0, 5.0, 0.4), "#1a1a1a"], [Vector3(0.12, 1.4, 1.8), Vector3(0, 8.0, 0.4), "#e8e8e8"]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	preload("res://src/view/assets.gd").dress(self, "ship_pirate", hash(name))  # a real ship model if a pack gives one
	var body := StaticBody3D.new()  # (ADR-023: she was looks only, you sailed through her and boarders had no deck)
	body.name = "Solid"
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(4.0, 4.0, 17.0)
	shape.shape = block
	shape.position = Vector3(0, 0.5, 0)
	body.add_child(shape)
	add_child(body)
	ShipModel.fit(shape, self)
	_tag = HeadTag.on(self, 300.0)


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var boat: Node3D = player._boat if player else null
	var friendly: bool = player != null and crew_id in player.member_of
	_tag.say("%s%s" % [crew_name.capitalize(), "  DISABLED" if disabled() else ""], hull / HULL, Progression.level_of_power(float(Combat.cfg().role_power.pirate)))
	if _still or disabled():
		return
	if boat == null or friendly:  # nobody of yours to go for: a trader passing by will do
		_prey_left -= delta
		if _prey_left <= 0.0:
			_prey_left = 2.0
			_prey = null
			for m: Node3D in get_tree().get_nodes_in_group("merchant_ship"):
				if m.port.is_empty() and not m.ship.robbed and not m.is_queued_for_deletion() and m.global_position.distance_to(global_position) < SEES and (_prey == null or m.global_position.distance_to(global_position) < _prey.global_position.distance_to(global_position)):
					_prey = m
		if is_instance_valid(_prey) and not _prey.is_queued_for_deletion() and global_position.distance_to(_prey.global_position) > 30.0:
			get_node("/root/Naval").sail_at(self, _prey.global_position, SPEED, 14.0, hit_radius(), delta)
			global_position.y = WATER_Y
			return
	var want: Vector3
	if boat and not friendly:
		want = boat.global_position - global_position
	else:  # patrol: circle the hideout
		var c := Vector3(home.x, 0, home.y)
		var out := (global_position - c)
		out.y = 0.0
		want = out.normalized().cross(Vector3.UP) * 10.0 + (out.normalized() * (home_radius + 150.0) - out) * 0.05
	want.y = 0.0
	var bears := false
	if boat and not friendly:  # (2026-12-17) a fight: she sails at you like a ship and fires when her side bears
		bears = get_node("/root/Naval").sail_at(self, boat.global_position, SPEED, FIRE_RANGE, hit_radius(), delta)
	elif want.length() > 14.0:
		if has_meta("way"):  # (back from a chase)
			_helm.resume((get_meta("way") as Vector3).length())
			remove_meta("way")
		var dir := _clear_way(want.normalized())
		var to := global_position + dir * 60.0
		_helm.speed = maxf(_helm.speed, 0.0)
		var at := Helm.step(Vector2(global_position.x, global_position.z), Vector2(-global_basis.z.x, -global_basis.z.z).normalized(), _helm.speed,
			Vector2(to.x, to.z), Vector2(dir.x, dir.z) * SPEED * 0.7, Vector2.ZERO, hit_radius(), delta)
		_helm.speed = minf(at[2], SPEED)
		Helm._put(self, at[0], at[1])
		get_node("/root/Naval").give_way(self, delta)
	global_position.y = WATER_Y
	_fire_left -= delta
	if bears and _fire_left <= 0.0:
		_fire_left = FIRE_EVERY
		get_node("/root/Naval").fire(self, boat, 10, false)


func hit_radius() -> float:
	return 9.5


func hit(damage: int, by_player: bool) -> void:
	hull -= damage
	if hull <= 0.0:
		get_node("/root/SaveGame").say(tr("You sank %s's ship!") % crew_name)
		if by_player:
			get_node("/root/Errands")._player().deed_of_note("sink")
		load("res://src/view/wreck.gd").sink(self)
		queue_free()
	elif disabled() and by_player:
		get_node("/root/SaveGame").say(tr("%s's ship is crippled. Board it (E) for its plunder!") % crew_name.capitalize())


func disabled() -> bool:
	return hull <= HULL * DISABLED


func can_board() -> bool:
	return disabled()


func on_boarded() -> void:
	pass  # boarding pirates is no crime


func hold_still(on: bool) -> void:
	_still = on


func crew_size() -> int:
	return 3


func crew_home() -> String:
	return home_name


func crew_faction() -> String:
	return crew_id


func prize_value() -> float:
	var gen := get_tree().get_first_node_in_group("world_gen")
	return clampf(float(gen.politics.factions[crew_id].wealth) * 0.05, 2000.0, 200000.0) if gen and gen.politics.factions.has(crew_id) else 2000.0


func give_up(p: Node3D) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var loot := 2000
	if gen and gen.politics.factions.has(crew_id):
		var f: Dictionary = gen.politics.factions[crew_id]
		loot = int(clampf(float(f.wealth) * 0.05, 2000.0, 200000.0))
		loot = mini(loot, int(maxf(float(f.wealth), 0.0)))
		f.wealth = float(f.wealth) - loot
	p.coins += loot
	get_node("/root/Naval").abandon(self)
	return tr("You took the pirates' plunder: %d coins!") % loot


func _clear_way(want: Vector3) -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null:
		return want
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var dir := want.rotated(Vector3.UP, turn)
		var ahead := global_position + dir * 25.0
		if gen.terrain.terrain.height(ahead.x, ahead.z) < -1.0:
			return dir
	return -want
