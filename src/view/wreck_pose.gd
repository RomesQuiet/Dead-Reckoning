extends RefCounted
## How a sinking hull moves (shared by your boat, boat.gd, and every other ship's wreck, wreck.gd): she floats on
## the waves at first, rolls to one side, goes down by the head or stern, faster at the end.

const Waves := preload("res://src/sim/waves.gd")


static func duration(length: float) -> float:
	return lerpf(18.0, 55.0, clampf(length / 70.0, 0.0, 1.0))


static func depth(length: float, k: float) -> float:
	return pow(k, 1.6) * (length * 0.55 + 6.0)


## The hull's offset from floating level at `k` (0 afloat .. 1 gone), with the sea under her at `at`.
static func pose(k: float, length: float, list: float, trim: float, at: Vector3, basis: Basis) -> Transform3D:
	var waves := Waves.uniforms_at(at.x, at.z)
	var fwd := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized() * length * 0.4
	var side := Vector3(basis.x.x, 0.0, basis.x.z).normalized() * length * 0.15
	var h := func(p: Vector3) -> float: return Waves.height(p.x, p.z, waves)
	var afloat := 1.0 - smoothstep(0.5, 1.0, k)  # once she is under, the waves roll over her
	var bow: float = h.call(at + fwd)
	var stern: float = h.call(at - fwd)
	var right: float = h.call(at + side)
	var left: float = h.call(at - side)
	var pitch := atan2(bow - stern, length * 0.8) * afloat + trim * smoothstep(0.3, 1.0, k)
	var roll := atan2(right - left, length * 0.3) * afloat * 0.7 + list * smoothstep(0.0, 0.7, k)
	var heave := (bow + stern + right + left) * 0.25 * afloat
	return Transform3D(Basis.from_euler(Vector3(pitch, 0.0, roll)), Vector3(0.0, heave - depth(length, k), 0.0))
