extends RefCounted
## Sparks where steel meets steel (2026-12-16, review vs other games: blocks and parries felt soft). Looks only.


static func at(parent: Node, pos: Vector3, power: float = 1.0) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var p := CPUParticles3D.new()
	p.top_level = true
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(10 + 14 * power)
	p.lifetime = 0.35
	p.spread = 70.0
	p.direction = Vector3.UP
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0 * power
	p.gravity = Vector3(0, -14.0, 0)
	p.particle_flag_align_y = true  # (streaks along the way they fly, not squares)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.0
	var quad := BoxMesh.new()
	quad.size = Vector3(0.012, 0.18, 0.012)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.75, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.2)
	m.emission_energy_multiplier = 4.0  # (bright enough to bloom)
	quad.material = m
	p.mesh = quad
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	parent.get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)
