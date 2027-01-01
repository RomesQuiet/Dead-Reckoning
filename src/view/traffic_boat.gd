extends Node3D
## A fishing boat of the sea's traffic (src/sim/traffic.gd): solid (your boat crashes into it), and a hull for the guns:
## a few hits sink it. A very small crew (a skipper and maybe one hand, ADR-005): cripple it and you can board it for
## its catch and the purse aboard; it's a crime against its island's law.

const WATER_Y := -0.3
const ShipModel := preload("res://src/view/ship_model.gd")
const HeadTag := preload("res://src/view/head_tag.gd")
var _tag: Node3D
var track: Dictionary = {}
var islands: Array = []
var hull := 24.0
var _alarm := 0.0
var _flee := Vector2.ZERO
var _flee_vel := Vector2.ZERO
const FLEE_SPEED := 6.0


const Helm := preload("res://src/sim/helm.gd")
var _helm := Helm.new()
const MAX_HULL := 24.0
const DISABLED := 0.4
var _held := false
var _robbed := false
var _tag_left := 0.0
var _close: Array = []  ## the islands she could run into (asked once a second: she needs no list of the whole sea twice a step)
var _close_left := 0.0


func _ready() -> void:
	add_to_group("hull")
	add_to_group("traffic_boat")
	add_to_group("boardable")
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.0, 5.5)
	shape.shape = box
	shape.position.y = 0.6
	body.add_child(shape)
	add_child(body)
	_place()
	_dressed.call_deferred(shape)


## The model is put on after _ready (ambient_ships.gd): shape and tag follow it.
func _dressed(shape: CollisionShape3D) -> void:
	ShipModel.fit(shape, self, -0.5)
	_tag = HeadTag.on(self, 150.0)


func _physics_process(delta: float) -> void:
	_tag_left -= delta / maxf(Engine.time_scale, 1.0)
	if _tag and _tag_left <= 0.0:  # (four times a second, like the other ships: order_ship.gd)
		_tag_left = 0.25
		_tag.say("", hull / MAX_HULL, 1)
	if _held or disabled():
		return  # grappled, or crippled and drifting
	var T := preload("res://src/sim/traffic.gd")
	_alarm = maxf(_alarm - delta, 0.0)
	var before := _flee
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var threat := Vector2.INF
	if p:
		var at: Vector3 = p._boat.global_position if p.get("_boat") else p.global_position
		threat = Vector2(at.x, at.z)
	_flee = T.flee_step(_flee, Vector2(global_position.x, global_position.z), threat, _alarm > 0.0, FLEE_SPEED, delta)
	_flee_vel = (_flee - before) / maxf(delta, 0.0001)
	_place(delta)


func _place(delta := 0.0) -> void:
	if track.is_empty():
		return
	var T := preload("res://src/sim/traffic.gd")
	_close_left -= delta
	if delta <= 0.0:
		_close = islands  # (just made: she stands nowhere yet)
	elif _close_left <= 0.0:
		_close_left = 1.0
		var here := Vector2(global_position.x, global_position.z)
		_close = islands.filter(func(i: Dictionary) -> bool: return here.distance_to(Vector2(i.pos[0], i.pos[1])) < float(i.radius) + 1500.0)
	var w: Dictionary = T.where(track, get_node("/root/World").clock.minutes, _close)
	var p: Vector2 = T.push_out(w.pos + _flee, _close, track.c if track.kind == "fish" else Vector2.INF)
	_helm.follow(self, p, w.dir, hit_radius(), delta)
	global_position.y = WATER_Y
	get_node("/root/Naval").give_way(self, delta)


func hit_radius() -> float:
	return 3.5


func lead() -> Vector3:
	return Vector3.ZERO if _held or disabled() else _helm.way(self)


func hit(damage: int, by_player: bool) -> void:
	var was := disabled()
	hull -= damage
	if by_player:
		_alarm = 25.0
	if hull <= 0.0:
		if by_player:
			get_node("/root/Errands")._player().deed_of_note("sink")
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen and gen.get("order"):
			if by_player and int(track.get("island", -1)) >= 0:
				gen.Wrongs.note(gen, str(gen.world.islands[int(track.island)].name), {"kind": "sunk", "crew": -1, "name": "you", "minutes": get_node("/root/World").clock.minutes})
			lost_to_owner()  # (one fishing boat fewer, till a yard builds another: ADR-009)
		load("res://src/view/wreck.gd").sink(self)
		queue_free()
	elif disabled() and by_player and not was:
		get_node("/root/SaveGame").say(tr("The fishing boat is crippled. Board it (E)!"))


## One fishing boat fewer for her island.
func lost_to_owner() -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.get("order"):
		gen.order.BoatLost(int(track.get("island", -1)), true)


func disabled() -> bool:
	return hull <= MAX_HULL * DISABLED


func can_board() -> bool:
	return disabled() and not _robbed


func surrendered() -> bool:
	return false


func hold_still(on: bool) -> void:
	_held = on


func on_boarded() -> void:
	var errands := get_node("/root/Errands")
	var law: String = errands.law_of(crew_home())
	if law != "":
		errands._player().change_reputation(law, float(errands.ROB_REP) * 0.5)  # robbing fisherfolk: a smaller crime


## Its skipper and maybe one hand, from the island it fishes off.
func crew_size() -> int:
	return 1 + absi(hash(track.get("id", ""))) % 2


func crew_home() -> String:
	var i := int(track.get("island", -1))
	return String(islands[i].name) if i >= 0 and i < islands.size() else ""


func crew_faction() -> String:
	return ""


func arm_fighter(npc: Node, k: int) -> void:
	if k == 0:
		npc.display_name = tr("Skipper %s") % String(npc.real_name)


func prize_value() -> float:
	return 300.0 + float(absi(hash(track.get("id", ""))) % 500)


## Beaten: the catch and the purse aboard are yours; the boat limps home (gone from the sea this session).
func give_up(p: Node3D) -> String:
	var coins := int(prize_value())
	var errands := get_node("/root/Errands")
	coins = errands.Books.take(errands._region_named(crew_home()), float(coins))  # (what the island's fishers earned)
	p.coins += coins
	_robbed = true
	lost_to_owner()
	get_node("/root/Naval").abandon(self)
	return tr("You took the fishing boat's catch and purse: %d coins.") % coins
