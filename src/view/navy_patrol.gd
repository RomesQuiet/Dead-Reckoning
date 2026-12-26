extends Node3D
## Phase 1.6 D5: the navy comes after you at sea. A patrol ship (data/factions.json "patrol") that chases your
## boat while your navy bounty is high, steers round islands, and fires at your hull when it's close.
## It gives up when you're far enough away, go ashore, or your bounty is paid. Errands (src/view/errands.gd) sends it.

const WATER_Y := -0.3
const HeadTag := preload("res://src/view/head_tag.gd")
const Progression := preload("res://src/sim/progression.gd")
const Combat := preload("res://src/sim/combat.gd")
var _tag: Node3D
var config: Dictionary
var _fire_left := 0.0
const HULL := 150.0
var hull := HULL  ## ADR-002: you can fight it off (sinking it is a serious crime)
var _heading := Vector3.FORWARD


var _still := false
var _boarded := false
const DISABLED := 0.3  ## crippled: it stops and can be boarded (its navy sailors fight you on deck)


func _ready() -> void:
	add_to_group("hull")
	add_to_group("boardable")
	add_to_group("navy_patrol")
	_model()
	_tag = HeadTag.on(self)


func hit_radius() -> float:
	return 14.5  # a 32 m sloop-of-war


func can_board() -> bool:
	return hull <= HULL * DISABLED


func on_boarded() -> void:
	if not _boarded:
		_boarded = true
		get_node("/root/Errands")._player().change_reputation("navy", -20.0)  # boarding a navy ship


func hold_still(on: bool) -> void:
	_still = on


func crew_size() -> int:
	return 4


func crew_home() -> String:  # navy sailors come from the capital (the government's island)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.politics.factions.has("government"):
		return ""
	return gen.ledger.get(gen.politics.factions.government.home, {}).get("name", "")


func crew_faction() -> String:
	return "navy"


func prize_value() -> float:
	return 8000.0


func give_up(p: Node3D) -> String:
	p.coins += 8000
	get_node("/root/Naval").abandon(self)
	return tr("You took the navy ship's pay chest: 8000 coins. The navy will hunt you for this.")


func hit(damage: int, by_player: bool) -> void:
	hull -= damage
	if hull <= 0.0:
		if by_player:
			get_node("/root/Errands")._player().change_reputation("navy", get_node("/root/Naval").SINK_NAVY_REP)
		get_node("/root/SaveGame").say(tr("You sank the navy ship! They won't forget this."))
		if by_player:
			get_node("/root/Errands")._player().deed_of_note("sink")
		load("res://src/view/wreck.gd").sink(self)
		queue_free()


func _physics_process(delta: float) -> void:
	_tag.say(tr("Marine ship"), hull / HULL, Progression.level_of_power(float(Combat.cfg().role_power.soldier)))
	if _still or get_node("/root/Naval").boarding(self):
		return  # grappled: you're fighting on its deck (it doesn't "give up the chase")
	var player := get_tree().get_first_node_in_group("player")
	var boat: Node3D = player._boat if player else null
	var gen := get_tree().get_first_node_in_group("world_gen")
	var wanted: float = gen.known_at(gen.island_near(boat.global_position)).bounty.get("navy", 0.0) if gen and boat else 0.0
	if boat == null or wanted < float(config.bounty) or global_position.distance_to(boat.global_position) > float(config.lose_at):
		get_node("/root/SaveGame").say(tr("The navy ship gives up the chase.") if boat else tr("The navy ship turns back: you made it ashore."))
		queue_free()
		return
	if _still or hull <= HULL * DISABLED:
		return  # crippled or grappled: dead in the water
	# (2026-12-17) she sails at you like a ship: broadside on at gun range, firing when her side bears (Naval.sail_at)
	var bears: bool = get_node("/root/Naval").sail_at(self, boat.global_position, float(config.speed), float(config.fire_range), hit_radius(), delta)
	_heading = -global_basis.z
	global_position.y = WATER_Y
	_fire_left -= delta
	if bears and _fire_left <= 0.0:
		_fire_left = float(config.fire_every)
		get_node("/root/Naval").fire(self, boat, int(config.damage), false)  # real cannonballs: they can miss (ADR-002)
		get_node("/root/SaveGame").say(tr("Cannon fire! The navy is shooting at you."))


## The heading toward `want`, turned away from land if land is just ahead (tries both sides, wider and wider).
func _clear_way(want: Vector3) -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null:
		return want
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var dir := want.rotated(Vector3.UP, turn)
		var ahead := global_position + dir * 25.0
		if gen.terrain.terrain.height(ahead.x, ahead.z) < -1.0:
			return dir
	return -want  # boxed in: back off


## Hull, mast and a white sail with the navy's blue stripe (no collision: it never touches you, its guns do).
func _model() -> void:
	for part: Array in [[Vector3(3.2, 1.4, 9.0), Vector3(0, 0.4, 0), "#e8e8f0"], [Vector3(0.25, 8.0, 0.25), Vector3(0, 4.5, 0), "#5c3a1e"],
			[Vector3(0.1, 5.0, 4.5), Vector3(0, 5.0, 0.4), "#f4f4f4"], [Vector3(0.12, 0.8, 4.5), Vector3(0, 6.2, 0.4), "#2a4fa0"]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		mi.material_override = mat
		add_child(mi)
	preload("res://src/view/assets.gd").dress(self, "ship_navy", hash(name))  # a real ship model if a pack gives one
