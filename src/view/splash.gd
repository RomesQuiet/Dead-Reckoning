extends RefCounted
## Splashes (developer, 2026-12-12: "water splash and motion physics"): something hits the water and throws up droplets
## (spray.gd) and a ring of ripple that spreads and fades (water_sim.gd). Looks only; `power` 0..1 (a stone .. a cannonball .. a man falling off a mast).


static func burst(_tree: SceneTree, at: Vector3, power: float) -> void:
	# The real water takes the blow: a crater that rings outward (water_sim.gd), with foam.
	var sim := load("res://src/view/water_sim.gd")
	sim.poke(at, 0.5 + 1.3 * clampf(power, 0.1, 1.5), -0.22 * clampf(power, 0.1, 1.5), 1.2)
	preload("res://src/view/sfx.gd").play(at, "splash" if power < 0.6 else "splash_big", clampf(power * 6.0 - 4.0, -4.0, 4.0))
	preload("res://src/view/spray.gd").crown(at, clampf(power, 0.1, 1.5))
