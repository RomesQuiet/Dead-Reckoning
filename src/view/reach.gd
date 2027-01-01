extends RefCounted
## Nothing hits, takes, sees or hands over through a solid thing (ADR-023, law 2): the one question everybody asks first.
## Layers: 1 the world, 4 ships and boats as they stand, 32 the deck of your own boat in a fight, 128 a house door that is shut.

const WORLD := 1
const SHIPS := 4
const OWN_DECK := 32
const DOOR := 128  ## walkers' maps do not know this layer: doors are opened, not walked round
const SOLID := WORLD | SHIPS | OWN_DECK | DOOR
const FLOOR := 1.3  ## metres of height between two people who can still reach each other with their hands


## Nothing solid between two points. `not_these`: bodies (or nodes with bodies: your own boat) that don't count.
static func clear(who: Node3D, from: Vector3, to: Vector3, not_these: Array = [], mask := SOLID) -> bool:
	return first(who, from, to, not_these, mask).is_empty()


## The first solid thing on the way (the engine's own answer, {} = none).
static func first(who: Node3D, from: Vector3, to: Vector3, not_these: Array = [], mask := SOLID) -> Dictionary:
	if from.distance_squared_to(to) < 0.0001:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, rids(not_these))
	return who.get_world_3d().direct_space_state.intersect_ray(q)


static func rids(list: Array) -> Array[RID]:
	var out: Array[RID] = []
	for n: Variant in list:
		if n is RID:
			out.append(n)
		elif is_instance_valid(n) and n is CollisionObject3D:
			out.append(n.get_rid())
			if n.get("touch") is CollisionObject3D:  # (a boat: what others touch of her is a body of its own)
				out.append(n.touch.get_rid())
	return out


## Can a hand, a foot or a blade of somebody at `me` get at somebody at `them` (feet)? Tried at two heights, so that a thin post
## or the edge of a stall does not eat it. Cheap tests first.
static func hand(who: Node3D, me: Vector3, them: Vector3, not_these: Array = []) -> bool:
	if absf(them.y - me.y) > FLOOR + 0.35:
		return false
	return clear(who, me + Vector3.UP * 1.35, them + Vector3.UP * 1.35, not_these) or clear(who, me + Vector3.UP * 1.15, them + Vector3.UP * 0.75, not_these)


## Reach for a THING standing at `at` (its own body, and what it stands on, don't count).
static func thing(who: Node3D, me: Vector3, node: Node3D) -> bool:
	var hit := first(who, me + Vector3.UP * 1.3, node.global_position + Vector3.UP * 0.45)
	return hit.is_empty() or hit.collider == node or node.is_ancestor_of(hit.collider) or (hit.collider as Node).is_ancestor_of(node) and not hit.collider.has_meta("half") \
		or (hit.position as Vector3).distance_to(node.global_position) < 0.75
