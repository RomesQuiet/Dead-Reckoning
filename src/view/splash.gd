extends RefCounted
## Splashes (developer, 2026-12-12: "water splash and motion physics"): something hits the water and throws up droplets
## and a ring of ripple that spreads and fades. Looks only; `power` 0..1 (a stone .. a cannonball .. a man falling off a mast).

const LIFE := 1.6


static func burst(tree: SceneTree, at: Vector3, power: float) -> void:
	# The real water takes the blow: a crater that rings outward (water_sim.gd), with foam.
	var sim := load("res://src/view/water_sim.gd")
	sim.poke(at, 0.5 + 1.3 * clampf(power, 0.1, 1.5), -0.22 * clampf(power, 0.1, 1.5), 1.2)
	preload("res://src/view/sfx.gd").play(at, "splash" if power < 0.6 else "splash_big", clampf(power * 6.0 - 4.0, -4.0, 4.0))
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	if root == null:
		return
	power = clampf(power, 0.1, 1.5)
	var drops := CPUParticles3D.new()
	drops.top_level = true
	drops.one_shot = true
	drops.emitting = true
	drops.amount = int(10 + 50 * power)
	drops.lifetime = 0.5 + 0.5 * power
	drops.explosiveness = 0.95
	drops.direction = Vector3.UP
	drops.spread = 32.0
	drops.initial_velocity_min = 2.0 + 3.0 * power
	drops.initial_velocity_max = 4.0 + 6.0 * power
	drops.gravity = Vector3(0, -12.0, 0)
	drops.scale_amount_min = 0.5
	drops.scale_amount_max = 1.3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14) * (0.7 + 0.5 * power)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.92, 0.97, 1.0, 0.85)
	quad.material = m
	drops.mesh = quad
	root.add_child(drops)
	drops.global_position = at
	tree.create_timer(LIFE + 0.5).timeout.connect(drops.queue_free)
	if sim.live and sim.live.bridge:
		return  # (the simulated water makes the ring itself)
	# the ring: a flat torus-ish disc growing from the point
	var ring := MeshInstance3D.new()
	var disc := TorusMesh.new()
	disc.inner_radius = 0.9
	disc.outer_radius = 1.0
	disc.rings = 24
	disc.ring_segments = 4
	ring.mesh = disc
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.95, 0.99, 1.0, 0.7)
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3(0.2, 0.05, 0.2)
	root.add_child(ring)
	ring.global_position = at + Vector3(0, 0.03, 0)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(1.0 + 3.0 * power, 0.05, 1.0 + 3.0 * power), LIFE)
	tw.tween_property(rm, "albedo_color:a", 0.0, LIFE)
	tw.chain().tween_callback(ring.queue_free)
