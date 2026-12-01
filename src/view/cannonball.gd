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
	global_position += velocity * delta
	for h in get_tree().get_nodes_in_group("hull"):  # untyped: a ship sunk this frame may be in the list, freed
		if not is_instance_valid(h) or h.is_queued_for_deletion() or h == shooter:
			continue
		var d := Vector2(h.global_position.x - global_position.x, h.global_position.z - global_position.z).length()
		if d < h.hit_radius() and global_position.y < h.global_position.y + 4.0 and global_position.y > h.global_position.y - 1.5:
			h.hit(damage, by_player)
			queue_free()
			return
	if global_position.y < -1.0 or _age > LIFE:
		queue_free()  # a splash: missed


## Starting velocity to land on `target` from `from` with a fixed level speed (solves the arc for the distance).
static func aim(from: Vector3, target: Vector3, level_speed: float) -> Vector3:
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var t := maxf(flat.length() / level_speed, 0.05)
	var vy := (target.y - from.y) / t + 0.5 * GRAVITY * t
	return flat.normalized() * level_speed + Vector3.UP * vy
