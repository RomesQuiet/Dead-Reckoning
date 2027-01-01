extends RefCounted
## Fighters on a ship get from her waist up onto the quarterdeck or the forecastle (ADR-023: everybody starts from where they stand, so
## somebody may be up there): a break in the deck too high to walk up is taken with a step and a hand. character.gd, on a deck, held up.

const Transit := preload("res://src/view/transit.gd")
const LOW := 0.3
const HIGH := 1.5


## Up onto what holds them up on the way `dir`, if there are planks on top of it. True = they are on their way.
static func up(who: CharacterBody3D, dir: Vector3) -> bool:
	if dir == Vector3.ZERO or Transit.moving(who):
		return false
	var space := who.get_world_3d().direct_space_state
	var feet := who.global_position
	var over := feet + dir * 0.95 + Vector3.UP * (HIGH + 0.2)
	var q := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * (HIGH + 0.1), 1 | 4 | 32, [who.get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.75 or hit.position.y - feet.y < LOW or hit.position.y - feet.y > HIGH:
		return false
	q = PhysicsRayQueryParameters3D.create(hit.position + Vector3.UP * 0.25, hit.position + Vector3.UP * 1.6, 1 | 4 | 32, [who.get_rid()])
	if not space.intersect_ray(q).is_empty():
		return false
	var on: Variant = who.get_node("/root/Naval").fight.get("field")
	Transit.go(who, [Transit.leg(hit.position + Vector3.UP * 0.05, "jump", on if is_instance_valid(on) else null)])
	return true


## Whoever they are after stands on a deck above them: to the break below, and up. ZERO = nothing of the kind, fight as ever.
static func after(who: CharacterBody3D, target: Node3D) -> Vector3:
	var off := target.global_position - who.global_position
	if off.y < 0.45 or off.y > HIGH + 1.0 or not who.on_a_deck():
		return Vector3.ZERO
	var dir := Vector3(off.x, 0.0, off.z).normalized()
	if up(who, dir):
		return Vector3.ZERO
	return who._toward(target.global_position) * float(who._stats.move_speed)
