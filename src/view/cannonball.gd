extends Node3D
## A cannonball (ADR-002): a real projectile on a ballistic arc. It hits the first hull it reaches (group "hull":
## your boat, merchant, pirate and navy ships) and splashes into the sea if it misses. Fired by src/view/naval.gd.

const GRAVITY := 9.8
const LIFE := 8.0
var velocity := Vector3.ZERO
var shooter: Node  ## never hits the ship that fired it
var damage := 12
var by_player := false
var _age := 0.0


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


func _physics_process(delta: float) -> void:
	_age += delta
	velocity.y -= GRAVITY * delta
	var before := global_position
	global_position += velocity * delta
	for h in get_tree().get_nodes_in_group("hull"):  # untyped: a ship sunk this frame may be in the list, freed
		if not is_instance_valid(h) or h.is_queued_for_deletion() or h == shooter:
			continue
		var d := Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length()
		if d < h.hit_radius() and global_position.y < h.global_position.y + 4.0 and global_position.y > h.global_position.y - 1.5:
			h.hit(damage, by_player)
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


const BLAST := 3.0  ## metres round the impact that hurt


## The ground, a wall or a person in the way: dust and splinters, and everyone close is hurt.
func _hits_land(before: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(before, global_position, 1)
	if shooter is CollisionObject3D:
		q.exclude = [shooter.get_rid()]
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
	puff(get_parent(), at, Vector3.UP * 4.0, Color(0.5, 0.42, 0.3, 0.9), 1.1)
	return true


## Starting velocity to land on `target` from `from` with a fixed level speed (solves the arc for the distance).
static func aim(from: Vector3, target: Vector3, level_speed: float) -> Vector3:
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := maxf(flat.length() / level_speed, 0.05)
	var vy := (target.y - from.y) / t + 0.5 * GRAVITY * t
	return flat.normalized() * level_speed + Vector3.UP * vy


## A short burst: powder smoke at a muzzle, splinters off a hull, water where a ball falls. Gone in two seconds.
static func puff(parent: Node, at: Vector3, drift: Vector3, color: Color, size: float) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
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
	quad.material = mat
	p.mesh = quad
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)  # (a new gradient starts black)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.amount = 12
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = drift.normalized()
	p.spread = 25.0
	p.initial_velocity_min = drift.length() * 0.4
	p.initial_velocity_max = drift.length()
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.gravity = Vector3(0, -9.0 if color.b > color.r or size < 0.55 else 0.4, 0)  # water and wood fall, smoke hangs
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	parent.add_child(p)
	p.emitting = true
	p.get_tree().create_timer(2.0).timeout.connect(p.queue_free)