extends RefCounted
## Floating text over the 3D world (damage numbers, "PARRY"): rises and fades. Pure view; the rules never see it.


static func at(world: Node, pos: Vector3, text: String, color: Color = Color.WHITE, size: int = 44) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.outline_size = 12
	l.font_size = size
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	world.add_child(l)
	l.global_position = pos
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "global_position:y", pos.y + 1.2, 0.8)
	t.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	t.chain().tween_callback(l.queue_free)
