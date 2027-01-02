extends Node3D
## A cannonball (ADR-002): a real projectile on a ballistic arc. It hits the first hull it reaches (group "hull":
## your boat, merchant, pirate and navy ships) and splashes into the sea if it misses. Fired by src/view/naval.gd.

const ShipModel := preload("res://src/view/ship_model.gd")
const Reach := preload("res://src/view/reach.gd")
const GRAVITY := 9.8
const LIFE := 8.0
var velocity := Vector3.ZERO
var shooter: Node  ## never hits the ship that fired it
var damage := 12
var by_player := false
var kind := "round"  ## (2026-12-16) round: the hull; chain: the rigging (she lies still a while); grape: the crew (close in)
var iron := 0.0  ## units of iron in it, out of the locker of whoever fired it (0 = of nobody's books)
var _age := 0.0
var _own: Array[RID] = []  ## the bodies of the ship that fired it


func _ready() -> void:
	add_to_group("cannonball")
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
			_through_the_crew(h)
			_strike_ship(h)
			preload("res://src/view/sfx.gd").play(global_position, "crash")
			_shot_effect(h)
			puff(get_parent(), global_position, Vector3.UP * 3.0, Color(0.45, 0.3, 0.18), 0.5)  # splinters
			_spent()
			queue_free()
			return
	if _hits_people(before) or _hits_land(before):  # (after the ships: a hull is solid too, and a hit on it is the ship's)
		_spent()
		queue_free()
		return
	if global_position.y < -1.0 or _age > LIFE:
		if global_position.y < -1.0:
			load("res://src/view/splash.gd").burst(get_tree(), Vector3(global_position.x, -0.4, global_position.z), 0.9)
		_spent()
		queue_free()  # a splash: missed


## Where the iron is now: on the sea floor, or on an island, where somebody gathers it.
func _spent() -> void:
	if iron <= 0.0:
		return
	var mess := get_tree().get_first_node_in_group("breakage")
	if mess:
		mess.to_books(global_position, "iron", iron)
	else:
		load("res://src/view/flotsam.gd").down(get_tree(), "iron", iron)
	iron = 0.0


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


const BLAST := 3.0  ## metres round the impact where splinters and stones fly


## Round shot and grape go into her planks (src/view/force.gd: a hole, a mast, water in her); chain shot takes her rigging.
func _strike_ship(h: Node3D) -> void:
	if kind == "chain" and h.has_method("hit"):
		h.hit(damage, by_player)
		if is_instance_valid(h):
			load("res://src/view/ship_wounds.gd").tatter(h, true)
		return
	load("res://src/view/force.gd").hit(h, global_position, velocity, damage * load("res://src/sim/strength.gd").SHOT_J, "player" if by_player else "cannon", "cannon")


## Whoever of her people is in the ball's way (yours, theirs, you): the ball itself kills, the splinters it throws wound.
func _through_the_crew(h: Node3D) -> void:
	var from := global_position - velocity.normalized() * 1.5
	var to := global_position + velocity.normalized() * minf(h.hit_radius() * 0.9, 9.0)
	var struck := 0
	for n: Node3D in get_tree().get_nodes_in_group("npc") + get_tree().get_nodes_in_group("player"):
		if n.get("dead") == true or not n.visible or n.global_position.distance_squared_to(global_position) > 400.0 or struck >= (4 if kind == "grape" else 2):
			continue
		var pts := Geometry3D.get_closest_points_between_segments(from, to, n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.7)
		var d := pts[0].distance_to(pts[1])
		if d < (2.6 if kind == "grape" else 1.3):
			struck += 1
			_hurt(n, float(damage) * (1.6 if d < 0.5 else 0.6), pts[0])


func _hurt(n: Node3D, harm: float, from: Vector3) -> void:
	if n.is_in_group("player"):
		n.take_hit(int(round(harm)), from, 7.0, null, true)
	else:
		n.take_hit(int(round(harm)), from, 7.0, "player" if by_player else "cannon", true)


## Somebody in the open who stands in the way of it. (Not whoever fired it, and not in its first moments.)
func _hits_people(before: Vector3) -> bool:
	if _age < 0.12:
		return false
	for n: Node3D in get_tree().get_nodes_in_group("npc") + get_tree().get_nodes_in_group("player"):
		if n.get("dead") == true or n.get("knocked_out") == true or not n.visible or n.global_position.distance_squared_to(global_position) > 64.0:
			continue
		if by_player and n.is_in_group("player") and _age < 0.6:
			continue
		var pts := Geometry3D.get_closest_points_between_segments(before, global_position, n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.7)
		if pts[0].distance_to(pts[1]) < 0.55:
			_hurt(n, float(damage), before)
			preload("res://src/view/sfx.gd").play(n.global_position, "punch_heavy", 2.0, 0.8)
			puff(get_parent(), pts[0], Vector3.UP * 2.0, Color(0.4, 0.3, 0.24, 0.8), 0.4)
			return true
	return false


## The ground or a wall in the way: it takes the ball's force (force.gd), what flies off it hurts everyone near who can be reached.
func _hits_land(before: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(before, global_position, Reach.SOLID)
	if _own.is_empty() and is_instance_valid(shooter):  # (her own sides are solid since 1.5.2: every ball stopped in the ship that fired it)
		for b: Node in [shooter] + shooter.find_children("*", "CollisionObject3D", true, false):
			if b is CollisionObject3D:
				_own.append(b.get_rid())
	q.exclude = _own
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and _age < 0.2 and String(hit.collider.name).begins_with("Marine") and "Wall" in String(hit.collider.name):
		return false  # a gun on a battery fires through the gap in its own parapet
	if hit.is_empty():
		return false
	var at: Vector3 = hit.position
	var out: Vector3 = at + (hit.normal as Vector3) * 0.15  # (just off the wall: a ray from its face would start in it)
	preload("res://src/view/sfx.gd").play(at, "splinter", 3.0, 0.85)
	puff(get_parent(), at, Vector3.UP * 4.0, Color(0.5, 0.42, 0.3, 0.9), 1.1)
	var Force: GDScript = load("res://src/view/force.gd")
	var joules: float = damage * load("res://src/sim/strength.gd").SHOT_J
	Force.hit(hit.collider, at, velocity, joules, "player" if by_player else "cannon", "cannon", int(hit.shape))
	Force.blast(out, BLAST, 0.0, float(damage), "player" if by_player else "cannon", self, func(n: Node3D, harm: float) -> void: _hurt(n, harm, at))
	return true


## Starting velocity to land on `target` from `from` with a fixed level speed (solves the arc for the distance).
static func aim(from: Vector3, target: Vector3, level_speed: float) -> Vector3:
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := maxf(flat.length() / level_speed, 0.05)
	var vy := (target.y - from.y) / t + 0.5 * GRAVITY * t
	return flat.normalized() * level_speed + Vector3.UP * vy


static var _looks := {}


## The three looks (2027-01-02, developer: "particles are a mess": every puff was the same twelve flat glowing discs):
## "smoke" (smoke and dust: ragged, lit by the sun, dark at night), "fire" (glows), "chips" (solid splinters).
static func _puff_look(kind: String) -> StandardMaterial3D:
	if _looks.has(kind):
		return _looks[kind]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	if kind != "chips":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.albedo_texture = preload("res://src/view/ambience_view.gd")._ragged()
		mat.render_priority = 3  # (after the sea, which is see-through too and was painted over every puff with water behind it)
		if kind == "fire":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			mat.proximity_fade_enabled = true  # (no hard edge where it meets the ground or a wall)
			mat.proximity_fade_distance = 0.5
			mat.backlight_enabled = true
			mat.backlight = Color(0.45, 0.45, 0.45)
	_looks[kind] = mat
	return mat


## A short burst: powder smoke at a muzzle, splinters off a hull, water where a ball falls. Gone in two seconds.
static func puff(parent: Node, at: Vector3, drift: Vector3, color: Color, size: float, life := 1.4, drag := 1.0) -> void:
	var fire := size > 0.15 and color.r > 0.9 and color.b < 0.4
	var chips := not fire and (size <= 0.15 or color.a >= 1.0)
	var p := CPUParticles3D.new()
	if chips:
		var bit := BoxMesh.new()
		var s := clampf(size, 0.06, 0.22)
		bit.size = Vector3(s * 0.25, s, s * 0.12)
		bit.material = _puff_look("chips")
		p.mesh = bit
		p.particle_flag_align_y = true  # (a splinter flies end first)
		p.amount = 14
		p.spread = 55.0
		p.gravity = Vector3(0, -9.0, 0)
		p.damping_max = 1.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.3
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size)
		quad.material = _puff_look("fire" if fire else "smoke")
		p.mesh = quad
		p.amount = 16
		p.spread = 35.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE  # (not all out of one point)
		p.emission_sphere_radius = size * 0.2
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.damping_min = 2.0 * drag
		p.damping_max = 4.0 * drag
		p.gravity = Vector3(0, -9.0 if color.b > color.r else 0.4, 0)  # water falls, smoke hangs
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.3
		var grow := Curve.new()  # it swells as it thins out
		grow.max_value = 1.6
		grow.add_point(Vector2(0.0, 0.35))
		grow.add_point(Vector2(0.25, 1.0))
		grow.add_point(Vector2(1.0, 1.5))
		p.scale_amount_curve = grow
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)  # (a new gradient starts black)
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.7 if chips else 0.35, Color(1, 1, 1, 1.0 if chips else 0.65))
	p.color_ramp = fade
	p.lifetime = life * 0.25 if fire else life
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = drift.normalized()
	p.initial_velocity_min = drift.length() * (0.15 if fire else 0.4)
	p.initial_velocity_max = drift.length() * (1.6 if chips else (0.45 if fire else 1.0))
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
	var alone: bool = h.is_in_group("boat") and h.get("driver") != null and h.driver.hands() == 0  # (nobody aboard to splice it but you)
	var takes := RIG_CUT_SECONDS * (3.0 if alone else 1.0)
	h.set_meta("rig_cut_until", Time.get_ticks_msec() + int(takes * 1000.0))
	get_tree().create_timer(takes).timeout.connect(func() -> void:
		if is_instance_valid(h) and h.has_meta("rig_cut_until") and int(h.get_meta("rig_cut_until")) <= Time.get_ticks_msec() + 50:
			h.remove_meta("rig_cut_until")
			load("res://src/view/ship_wounds.gd").tatter(h, false))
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
