extends RefCounted
## You at a cannon on land (developer, 2026-12-10: "cannons on land should be usable by the player"): E at a gun,
## look where you want it, attack fires, E or jump steps away. Like the deck guns: it swings only so far, the arc
## shows where the ball will go, and nothing picks a target for you.

const Cannonball := preload("res://src/view/cannonball.gd")
const Deck := preload("res://src/view/boat/deck.gd")
const SPEED := 45.0
const RANGE := 140.0
const SWING := 1.05  ## radians either side of where the carriage faces
const RELOAD := 4.0
const DAMAGE := 30

var p: CharacterBody3D
var post: Node3D = null  ## the cannon you're at, or null
var _facing := 0.0  ## the carriage's own yaw
var _arc: Node3D = null


func _init(player: CharacterBody3D) -> void:
	p = player


## The way its carriage stands.
static func faces(cannon: Node3D) -> float:
	if not cannon.has_meta("facing"):
		cannon.set_meta("facing", cannon.global_rotation.y)
	return float(cannon.get_meta("facing"))


func man(cannon: Node3D) -> void:
	post = cannon
	_facing = faces(cannon)
	_arc = Deck.new()
	p.get_parent().add_child(_arc)
	p._yaw = _facing + PI  # looking down the barrel (it points along +Z)
	p._pitch = -0.2
	p._apply_camera_rotation()


func leave() -> void:
	if is_instance_valid(post):
		post.remove_meta("reported")
	post = null
	if is_instance_valid(_arc):
		_arc.queue_free()
	_arc = null


func reload_left() -> float:
	return maxf(float(post.get_meta("ready_at", 0.0)) - Time.get_ticks_msec() / 1000.0, 0.0) if post else 0.0


## True while you're at a gun (the player does nothing else that frame).
func tick() -> bool:
	if post == null:
		return false
	if not is_instance_valid(post) or p.global_position.distance_to(post.global_position) > 5.0 or Input.is_action_just_pressed("jump"):
		leave()
		return false
	var at := aim_point()
	var shot := lay(at)
	var behind: Vector3 = post.global_position - post.global_basis.z * 1.7
	var to := Vector3(behind.x - p.global_position.x, 0.0, behind.z - p.global_position.z)  # (round to the breech, on your feet, and with the gun as it swings)
	p.velocity = to.normalized() * minf(to.length() / maxf(p.get_physics_process_delta_time(), 0.001), 3.4) + Vector3.DOWN
	p.move_and_slide()
	if to.length() > 0.5:
		p._face(to, 0.3)
	else:
		p._face(post.global_basis.z, 1.0)
	if p._rig:
		p._rig.move(p.velocity * Vector3(1, 0, 1) if to.length() > 0.1 else Vector3.ZERO, p._model.global_rotation.y)
		p._rig.loop("Unarmed_Idle")
	_arc.show_arc(shot)
	if Input.is_action_just_pressed("attack"):
		fire(at)
	return true


## What the middle of the screen is on: ground, a wall, a person, the sea, or as far as the gun reaches.
func aim_point() -> Vector3:
	var cam: Camera3D = p.get_viewport().get_camera_3d()
	var middle: Vector2 = p.get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(middle)
	var dir := cam.project_ray_normal(middle)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, 1 | 8, [p.get_rid(), post.get_rid()])
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return hit.position
	if dir.y < 0.0:
		var t := (-0.4 - from.y) / dir.y
		if t < RANGE:
			return from + dir * t
	return from + dir * RANGE


## Swing the gun toward `at` (as far as it goes) and say how the ball would fly: {start, velocity}.
func lay(at: Vector3) -> Dictionary:
	return aimed(post, at)


## The same for whoever stands at it (batteries.gd: the Marines' own gunners).
static func aimed(post: Node3D, at: Vector3) -> Dictionary:
	var to := at - post.global_position
	var facing := faces(post)
	var swing := clampf(angle_difference(facing, atan2(to.x, to.z)), -SWING, SWING)
	post.global_rotation.y = facing + swing
	var out: Vector3 = post.global_basis.z
	var start: Vector3 = post.global_position + out * 1.4 + Vector3.UP * 0.9
	var far := clampf(Vector2(to.x, to.z).length(), 6.0, RANGE)
	var target := post.global_position + Vector3(out.x, 0.0, out.z).normalized() * far
	target.y = at.y
	return {"start": start, "velocity": Cannonball.aim(start, target, SPEED)}


func fire(at: Vector3) -> bool:
	if post == null or reload_left() > 0.0:
		return false
	if not ball_ready(post):
		p.get_node("/root/SaveGame").say(p.tr("No shot left by this gun."))
		return false
	touch_off(post, at, true, RELOAD, p.get_parent())
	p._shake_left = 0.2
	_report()
	return true


const READY := 12  ## balls a battery keeps by each gun


## A ball off the heap by this gun. Once a day the garrison fills it up again with iron of the island, which the Marines pay for.
static func ball_ready(post: Node3D) -> bool:
	var gen: Node = post.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("order") == null:
		return true
	var key := "%d_%d" % [int(post.global_position.x), int(post.global_position.z)]
	var day: int = post.get_node("/root/World").clock.day()
	var heap: Array = gen.racks.get_or_add(key, [0, -1])
	if int(heap[1]) != day:
		heap[1] = day
		var r: Dictionary = post.get_node("/root/Errands")._region_named(gen.island_near(post.global_position))
		var n := mini(READY - int(heap[0]), int(gen.Books.stock(r, "iron") * 0.2 * 10.0))
		if n > 0:
			gen.Books.give(r, gen.order.Spend(n / 10.0 * preload("res://src/sim/market.gd").price(r, "iron")))
			gen.Books.draw(r, "iron", n / 10.0)
			heap[0] = int(heap[0]) + n
	if int(heap[0]) <= 0:
		return false
	heap[0] = int(heap[0]) - 1
	return true


## The gun goes off. reload: seconds until it can again.
static func touch_off(post: Node3D, at: Vector3, by_player: bool, reload: float, world: Node) -> void:
	post.set_meta("ready_at", Time.get_ticks_msec() / 1000.0 + reload)
	var shot := aimed(post, at)
	var ball := Cannonball.new()
	ball.shooter = post
	ball.damage = DAMAGE
	ball.by_player = by_player
	ball.iron = 0.1
	world.add_child(ball)
	ball.global_position = shot.start
	ball.velocity = shot.velocity
	preload("res://src/view/sfx.gd").gun(post.global_position)
	Cannonball.puff(world, shot.start, post.global_basis.z * 5.0, Color(0.85, 0.83, 0.8, 0.8), 1.4)


## Every battery is the Marines' (ADR-005): one who sees you fire their gun holds it against you (and only then).
func _report() -> void:
	if "navy" in p.member_of or post.get_meta("reported", false):
		return
	for n: Node in p.get_tree().get_nodes_in_group("npc"):
		if n.faction == "navy" and n.sees(p.global_position):
			post.set_meta("reported", true)
			n.memory.remember("fired_our_guns", "player", -40.0)
			n._think_left = 0.0
			n.say_line(p.tr("Get away from that gun!"))
			p.change_reputation("navy", -10.0)
			return
