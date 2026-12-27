extends Node3D
## A thrown knife (flies nearly straight, sticks where it lands, can be picked up again) or a grenade (falls in an arc, rolls to
## a stop, its fuse hisses, and then everybody within its blast is hurt, you as well). Made by gunplay.gd throw().

const Sfx := preload("res://src/view/sfx.gd")
const Cannonball := preload("res://src/view/cannonball.gd")
var it: Dictionary
var id := ""
var who: Node3D
var velocity := Vector3.ZERO
var _fuse := 0.0
var _lies := false
var _pull := 9.8
var _age := 0.0


func fly(thrower: Node3D, item: String, how: Dictionary, from: Vector3, to: Vector3) -> void:
	who = thrower
	id = item
	it = how
	global_position = from
	preload("res://src/view/weapons.gd").fill(self, str(how.look))
	_fuse = float(how.get("fuse", 0.0))
	_pull = 9.8 if how.has("blast") else 3.0
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var t := clampf(flat / float(how.get("speed", 17.0)), 0.12, 2.0)
	velocity = Vector3((to.x - from.x) / t, (to.y - from.y) / t + 0.5 * _pull * t, (to.z - from.z) / t)


func _physics_process(delta: float) -> void:
	_age += delta
	if it.has("blast"):
		_fuse -= delta
		if _fuse <= 0.0:
			_burst()
			return
	if _lies:
		if _age > 90.0:
			queue_free()
		elif not it.has("blast") and is_instance_valid(who) and who._boat == null and _age > 1.0 and who.global_position.distance_to(global_position) < 1.3:  # yours again
			who.bag[id] = int(who.bag.get(id, 0)) + 1
			Sfx.play(who, "draw")
			queue_free()
		return
	velocity.y -= _pull * delta
	var was := global_position
	var now := was + velocity * delta
	if not it.has("blast"):
		for n: Node3D in get_tree().get_nodes_in_group("npc"):
			if n.knocked_out or not n.visible or n.aboard or n.global_position.distance_squared_to(now) > 16.0:
				continue
			var pts := Geometry3D.get_closest_points_between_segments(was, now, n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.75)
			if pts[0].distance_to(pts[1]) < 0.36:
				var back: bool = -n.global_basis.z.dot(velocity.normalized()) > 0.4  # (they never saw it)
				who.fight.landed("blades")
				n.take_hit(int(round(float(it.damage) * (2.0 if back else 1.0) * who.fight.damage_mult("blades"))), was, 1.5, "player")
				global_position = n.global_position + Vector3.UP * 0.05  # it falls at their feet
				_land()
				return
		if velocity.length() > 0.5:
			look_at(now + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)
			rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	else:
		rotate_object_local(Vector3.RIGHT, delta * 9.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(was, now, 1))
	if hit.is_empty():
		global_position = now
		if now.y < -3.0:
			queue_free()
		return
	global_position = hit.position + hit.normal * 0.04
	if it.has("blast"):  # it bounces, a little less each time
		velocity = velocity.bounce(hit.normal) * 0.34
		Sfx.play(global_position, "step_stone", 2.0, 0.8)
		if velocity.length() < 0.8:
			_lies = true
	else:
		Sfx.play(global_position, "guard", -6.0, 1.7)
		_land()


func _land() -> void:
	_lies = true
	_age = 0.0


func _burst() -> void:
	var at := global_position + Vector3.UP * 0.3
	Sfx.play(at, "cannon", 2.0, 1.35)
	Cannonball.puff(get_parent(), at, Vector3.UP * 5.0, Color(0.32, 0.3, 0.28, 0.9), 1.5)
	Cannonball.puff(get_parent(), at, Vector3.UP * 7.0, Color(1.0, 0.62, 0.22), 0.5)
	preload("res://src/view/people/attention.gd").alarm(get_tree(), "shot", at, 70.0, who)
	var wide := float(it.blast)
	var space := get_world_3d().direct_space_state
	for n: Node3D in get_tree().get_nodes_in_group("npc") + [who]:
		if not is_instance_valid(n) or n != who and (n.knocked_out or n.aboard):
			continue
		var d := (n.global_position + Vector3.UP).distance_to(at)
		if d > wide or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, n.global_position + Vector3.UP * 1.2, 1)).is_empty():
			continue
		var harm := int(round(float(it.damage) * lerpf(1.0, 0.3, d / wide)))
		if n == who:
			who.take_hit(int(harm * 0.6), at, 9.0, null, true)
		else:
			who.fight.landed("guns")
			n.take_hit(harm, at, 10.0, "player", true)
	queue_free()
