extends Node3D
## A thrown knife (flies nearly straight, sticks where it lands, can be picked up again) or a grenade (falls in an arc, rolls to
## a stop, its fuse hisses, and then everybody within its blast is hurt, you as well). Made by gunplay.gd throw().

const Sfx := preload("res://src/view/sfx.gd")
const Cannonball := preload("res://src/view/cannonball.gd")
const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
const Strength := preload("res://src/sim/strength.gd")
var it: Dictionary
var id := ""
var who: Node3D
var velocity := Vector3.ZERO
var _fuse := 0.0
var _lies := false
var _pull := 9.8
var _age := 0.0
var _on: Node3D = null  ## the moving thing it came to rest on (a ship): it goes with her
var _there := Vector3.ZERO  ## where on her
var landed := Callable()  ## called with the place where it first strikes something (a stone thrown to draw somebody)


func _yours() -> bool:
	return is_instance_valid(who) and who.is_in_group("player")


func fly(thrower: Node3D, item: String, how: Dictionary, from: Vector3, to: Vector3) -> void:
	who = thrower
	id = item
	it = how
	global_position = from
	if how.get("kind") == "stone":
		_pebble()
	else:
		preload("res://src/view/weapons.gd").fill(self, str(how.look))
	_fuse = float(how.get("fuse", 0.0))
	_pull = 9.8 if how.has("blast") or how.get("kind") == "stone" else 3.0
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var t := clampf(flat / float(how.get("speed", 17.0)), 0.12, 2.0)
	velocity = Vector3((to.x - from.x) / t, (to.y - from.y) / t + 0.5 * _pull * t, (to.z - from.z) / t)


static var _stone_mesh: SphereMesh


func _pebble() -> void:
	if _stone_mesh == null:
		_stone_mesh = SphereMesh.new()
		_stone_mesh.radius = 0.05
		_stone_mesh.height = 0.085
		_stone_mesh.radial_segments = 8
		_stone_mesh.rings = 4
	var bit := MeshInstance3D.new()
	bit.mesh = _stone_mesh
	bit.material_override = preload("res://src/view/prop_maker.gd").material("rubble")
	add_child(bit)


func _physics_process(delta: float) -> void:
	_age += delta
	if it.has("blast"):
		_fuse -= delta
		if _fuse <= 0.0:
			_burst()
			return
	if _lies:
		if is_instance_valid(_on):
			global_position = _on.global_transform * _there
		if _age > (12.0 if it.get("kind") == "stone" else (90.0 if _yours() else 1.0)):
			_stay()
		elif not it.has("blast") and it.get("kind") != "stone" and _yours() and who._boat == null and _age > 1.0 and who.global_position.distance_to(global_position) < 1.3:  # yours again
			who.bag[id] = int(who.bag.get(id, 0)) + 1
			Sfx.play(who, "draw")
			queue_free()
		return
	velocity.y -= _pull * delta
	var was := global_position
	var now := was + velocity * delta
	if not it.has("blast"):
		var before_them := Reach.first(self, was, now, [who])
		var far := was.distance_to(now) if before_them.is_empty() else was.distance_to(before_them.position)
		for n: Node3D in get_tree().get_nodes_in_group("npc") + get_tree().get_nodes_in_group("player"):
			if n == who or n.get("knocked_out") == true or n.get("dead") == true or not n.visible or n.get("aboard") == true or n.global_position.distance_squared_to(now) > 16.0:
				continue
			var pts := Geometry3D.get_closest_points_between_segments(was, now, n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.75)
			if pts[0].distance_to(pts[1]) < 0.36 and pts[0].distance_to(was) <= far + 0.1:
				var back: bool = -n.global_basis.z.dot(velocity.normalized()) > 0.4  # (they never saw it)
				if _yours() and it.get("kind") != "stone":
					who.fight.landed("blades")
					n.take_hit(int(round(float(it.damage) * (2.0 if back else 1.0) * who.fight.damage_mult("blades"))), was, 1.5, "player")
				elif n.is_in_group("player"):
					n.take_hit(int(it.damage), was, 1.5, who if is_instance_valid(who) else null)
				else:
					n.take_hit(int(it.damage), was, 1.0, "player" if _yours() else (str(who.name) if is_instance_valid(who) else "accident"))
				global_position = n.global_position + Vector3.UP * 0.05  # it falls at their feet
				if landed.is_valid():
					landed.call(global_position)
				_land()
				return
		if velocity.length() > 0.5:
			look_at(now + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)
			rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	else:
		rotate_object_local(Vector3.RIGHT, delta * 9.0)
	var hit := Reach.first(self, was, now, [who])
	if hit.is_empty():
		global_position = now
		if now.y < -0.4 and was.y >= -0.4 and landed.is_valid():
			landed.call(Vector3(now.x, -0.4, now.z))  # (a splash is a noise too)
		if now.y < -3.0:
			queue_free()
		return
	global_position = hit.position + hit.normal * 0.04
	if it.has("blast"):  # it bounces, a little less each time
		velocity = velocity.bounce(hit.normal) * 0.34
		if not _warned:
			_warn()
		Sfx.play(global_position, "step_stone", 2.0, 0.8)
		if velocity.length() < 0.8:
			_lies = true
			_rest_on(hit.collider)
	else:
		Force.hit(hit.collider, hit.position, velocity, 60.0 if it.get("kind") == "stone" else 45.0, "player" if _yours() else "somebody", "blunt" if it.get("kind") == "stone" else "blade", int(hit.shape))
		Sfx.play(global_position, "step_stone" if it.get("kind") == "stone" else "guard", -6.0, 1.7 if it.get("kind") != "stone" else 1.0)
		if landed.is_valid():
			landed.call(global_position)
		_rest_on(hit.collider)
		_land()


## Nobody has come for it: it lies there as anything put down does, for whoever finds it (drops.gd). A stone is a stone among others.
func _stay() -> void:
	var p := get_tree().get_first_node_in_group("player")
	if it.get("kind") != "stone" and not it.has("blast") and p and not (is_instance_valid(_on) and _on.is_in_group("hull")):
		preload("res://src/view/drops.gd").left(p, id, 1, global_position, "player" if _yours() else "")
	queue_free()


## A grenade with its fuse burning at their feet: whoever sees it runs.
var _warned := false
func _warn() -> void:
	_warned = true
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.is_physics_processing() and not n.out_of_it() and n.global_position.distance_to(global_position) < float(it.blast) * 1.3 and not n.has_meta("on_ship"):
			n.scare(self, 2.2)


## On a ship's deck it goes where she goes (it used to be left behind in the air).
func _rest_on(what: Object) -> void:
	if what is Node3D and is_instance_valid(what) and not str(what.name).begins_with("Chunk_") and not what is RigidBody3D:
		_on = what
		_there = _on.global_transform.affine_inverse() * global_position


func _land() -> void:
	_lies = true
	_age = 0.0


func _burst() -> void:
	var at := global_position + Vector3.UP * 0.3
	Sfx.play(at, "cannon", 2.0, 1.35)
	Cannonball.puff(get_parent(), at, Vector3.UP * 5.0, Color(0.32, 0.3, 0.28, 0.9), 1.5)
	Cannonball.puff(get_parent(), at, Vector3.UP * 7.0, Color(1.0, 0.62, 0.22), 0.5)
	preload("res://src/view/people/attention.gd").alarm(get_tree(), "shot", at, 70.0, who)
	var mine := _yours()
	Force.blast(at, float(it.blast), Strength.GRENADE_J, float(it.damage), "player" if mine else (str(who.name) if is_instance_valid(who) else "somebody"), self, func(n: Node3D, harm: float) -> void:
		if n.get("aboard") == true or n.get("knocked_out") == true and n.get("dead") != true and not n.is_in_group("npc"):
			return
		if n.is_in_group("player"):
			n.take_hit(int(harm * (0.6 if mine else 1.0)), at, 9.0, null, true)
			return
		if mine:
			who.fight.landed("guns")
		n.take_hit(int(round(harm)), at, 10.0, "player" if mine else (str(who.name) if is_instance_valid(who) else "somebody"), true))
	var keeper: Node = get_tree().get_first_node_in_group("breakage")
	if keeper and randf() < 0.4:
		keeper.fires.catch_near(at, 2.2, "player" if mine else "")
	queue_free()
