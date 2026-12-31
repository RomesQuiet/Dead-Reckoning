extends Node3D
## A cannonball (ADR-002): a real projectile on a ballistic arc. It hits the first hull it reaches (group "hull":
## your boat, merchant, pirate and navy ships) and splashes into the sea if it misses. Fired by src/view/naval.gd.

const ShipModel := preload("res://src/view/ship_model.gd")
const GRAVITY := 9.8
const LIFE := 8.0
var velocity := Vector3.ZERO
var shooter: Node  ## never hits the ship that fired it
var damage := 12
var by_player := false
var kind := "round"  ## (2026-12-16) round: the hull; chain: the rigging (she lies still a while); grape: the crew (close in)
var _age := 0.0
var _own: Array[RID] = []  ## the bodies of the ship that fired it


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.25
	ball.height = 0.5
	mi.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#202020")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


var _sang := false


func _physics_process(delta: float) -> void:
	_age += delta
	var cam := get_viewport().get_camera_3d()
	if not _sang and not by_player and cam and _age > 0.15 and cam.global_position.distance_to(global_position) < 45.0:  # you hear it coming
		_sang = true
		preload("res://src/view/sfx.gd").play(global_position, "ball")
	velocity.y -= GRAVITY * delta
	var before := global_position
	global_position += velocity * delta
	for h in get_tree().get_nodes_in_group("hull"):  # untyped: a ship sunk this frame may be in the list, freed
		if not is_instance_valid(h) or h.is_queued_for_deletion() or h == shooter:
			continue
		if h.global_position.distance_to(global_position) < h.hit_radius() + 30.0 and _strikes(h, before):
			var raked := rakes(h)
			if raked:
				damage = int(ceil(damage * RAKED))
			h.hit(damage, by_player)
			preload("res://src/view/sfx.gd").play(global_position, "crash")
			_shot_effect(h)
			puff(get_parent(), global_position, Vector3.UP * 3.0, Color(0.45, 0.3, 0.18), 0.5)  # splinters
			queue_free()
			return
	if _hits_land(before):  # (after the ships: a hull is solid too, and a hit on it is the ship's)
		queue_free()
		return
	if global_position.y < -1.0 or _age > LIFE:
		if global_position.y < -1.0:
			load("res://src/view/splash.gd").burst(get_tree(), Vector3(global_position.x, -0.4, global_position.z), 0.9)
		queue_free()  # a splash: missed


## Does the ball's way through this step meet her planks? (2026-12-26: an outline fatter and taller than she is was used: a ball
## burst in the air before a small boat in 7 shots of 10.) A ship without a body of her own: the outline.
func _strikes(ship: Node3D, before: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(before, global_position, 0xffff)
	for tries in 4:
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		if hit.collider == ship or ship.is_ancestor_of(hit.collider):
			global_position = hit.position
			return true
		q.exclude = q.exclude + [hit.rid]
	return not ship is CollisionObject3D and ship.find_children("*", "CollisionObject3D", true, false).is_empty() and ShipModel.hits(ship, global_position)


const BLAST := 3.0  ## metres round the impact that hurt


## The ground, a wall or a person in the way: dust and splinters, and everyone close is hurt.
func _hits_land(before: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(before, global_position, 1)
	if _own.is_empty() and is_instance_valid(shooter):  # (her own sides are solid since 1.5.2: every ball stopped in the ship that fired it)
		for b: Node in [shooter] + shooter.find_children("*", "CollisionObject3D", true, false):
			if b is CollisionObject3D:
				_own.append(b.get_rid())
	q.exclude = _own
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and _age < 0.2 and "Wall" in String(hit.collider.name):
		hit = {}  # a gun on a battery fires through the gap in its own parapet
	var at: Vector3 = hit.position if not hit.is_empty() else global_position
	if hit.is_empty():
		var direct := false
		for n: Node3D in get_tree().get_nodes_in_group("npc"):
			if not n.knocked_out and _age > 0.15 and (n.global_position + Vector3.UP).distance_to(at) < 1.1:
				direct = true
				break
		if not direct:
			return false
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if not n.knocked_out and (n.global_position + Vector3.UP).distance_to(at) < BLAST:
			n.take_hit(damage, at, 7.0, "player" if by_player else "cannon", true)
	preload("res://src/view/sfx.gd").play(at, "splinter", 3.0, 0.85)
	puff(get_parent(), at, Vector3.UP * 4.0, Color(0.5, 0.42, 0.3, 0.9), 1.1)
	if not hit.is_empty() and hit.collider is Node3D and (hit.collider.has_meta("half") or hit.collider.is_in_group("shipyard")):
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen and gen.has_method("struck"):
			gen.struck(hit.collider, float(damage), by_player)  # (walls come down: ADR-009)
	return true


## Starting velocity to land on `target` from `from` with a fixed level speed (solves the arc for the distance).
static func aim(from: Vector3, target: Vector3, level_speed: float) -> Vector3:
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := maxf(flat.length() / level_speed, 0.05)
	var vy := (target.y - from.y) / t + 0.5 * GRAVITY * t
	return flat.normalized() * level_speed + Vector3.UP * vy


static var _look: StandardMaterial3D


## One look for all puffs (a new picture for each of them was work for nothing).
static func _puff_look() -> StandardMaterial3D:
	if _look != null:
		return _look
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()  # round and soft, not a square
	dot.gradient = Gradient.new()
	dot.gradient.set_color(0, Color.WHITE)
	dot.gradient.set_color(1, Color(1, 1, 1, 0))
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	mat.albedo_texture = dot
	mat.render_priority = 3  # (after the sea, which is see-through too and was painted over every puff with water behind it)
	_look = mat
	return mat


## A short burst: powder smoke at a muzzle, splinters off a hull, water where a ball falls. Gone in two seconds.
static func puff(parent: Node, at: Vector3, drift: Vector3, color: Color, size: float, life := 1.4, drag := 1.0) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _puff_look()
	p.mesh = quad
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)  # (a new gradient starts black)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.amount = 12
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = drift.normalized()
	p.spread = 25.0
	p.initial_velocity_min = drift.length() * 0.4
	p.initial_velocity_max = drift.length()
	p.damping_min = 2.0 * drag
	p.damping_max = 4.0 * drag
	p.gravity = Vector3(0, -9.0 if color.b > color.r or size < 0.55 else 0.4, 0)  # water and wood fall, smoke hangs
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	parent.add_child(p)
	p.emitting = true
	p.get_tree().create_timer(life + 0.6).timeout.connect(p.queue_free)

const DISMAST_SECONDS := 25.0
const GRAPE_RANGE := 90.0  ## metres: further than this grape shot has spread too thin to hurt anyone


const RAKED := 1.5
const RIG_CUT_SECONDS := 18.0


## Down her whole length, through bow or stern: the worst shot a ship can take. Get across her bow, and keep your side to her guns.
func rakes(h: Node3D) -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z).normalized()
	return absf(flat.dot(h.global_basis.z.normalized())) > 0.86 and h.is_in_group("hull")


## Chain shot the first time: sails and ropes cut, she goes on at half her speed. Hit again before it is mended, she lies still.
func _cut(h: Node3D, say: String) -> void:
	h.set_meta("rig_cut_until", Time.get_ticks_msec() + int(RIG_CUT_SECONDS * 1000.0))
	get_tree().create_timer(RIG_CUT_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(h) and h.has_meta("rig_cut_until") and int(h.get_meta("rig_cut_until")) <= Time.get_ticks_msec() + 50:
			h.remove_meta("rig_cut_until"))
	if by_player:
		preload("res://src/view/float_text.gd").at(get_parent(), global_position + Vector3.UP * 3.0, say + "  " + tr("Sails cut: she is slower"), Color("#ffd34d"))
	elif h.is_in_group("boat") and h.get("driver") != null:
		get_node("/root/SaveGame").say(tr("Chain shot! Your sails are cut: half speed until your hands have mended them."))


## What a chain or grape shot does besides the hole (2026-12-16, developer: "enhance sea combat"), and the number you see.
func _shot_effect(h: Node3D) -> void:
	var say := "-%d" % damage + ("  " + tr("Raked!") if rakes(h) else "")
	if kind == "chain" and (h.is_in_group("order_ship") or h.is_in_group("pirate_ship") or h.is_in_group("boat")) and not h.has_meta("rig_cut_until"):
		_cut(h, say)
		return
	if kind == "chain" and h.has_method("hold_still") and not h.is_in_group("boat"):
		h.hold_still(true)  # rigging cut: she loses way (catch her, board her)
		h.set_meta("dismasted_until", Time.get_ticks_msec() + int(DISMAST_SECONDS * 1000.0))
		say += "  " + tr("Rigging cut!")
	elif kind == "grape" and h.has_method("crew_size") and is_instance_valid(shooter) and shooter.global_position.distance_to(h.global_position) < GRAPE_RANGE:
		var gen := get_tree().get_first_node_in_group("world_gen")
		var life: Node = gen.get_node_or_null("ShipLife") if gen else null
		if life and life.grape(h, global_position, by_player) > 0:  # (the people who really stand there: law 11)
			say += "  " + tr("Crew hit!")
	if by_player:
		preload("res://src/view/float_text.gd").at(get_parent(), global_position + Vector3.UP * 3.0, say, Color("#ffd34d"))
