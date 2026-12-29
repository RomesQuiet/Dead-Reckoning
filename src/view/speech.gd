extends RefCounted
## Everything anyone SAYS floats over them (developer, 2026-12-10): the talk box only holds what YOU say.


const REACH := 20.0  ## metres from which you can still read what somebody says (2026-12-27: words hung in the air across half the island)


## A speech bubble that grows upward from its spot, same size on screen near or far.
static func make(height: float) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = Vector3(0, height, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.font_size = 36
	l.outline_size = 10
	l.pixel_size = 0.0007
	l.fixed_size = true
	l.width = 520.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.visible = false
	l.visibility_range_end = REACH
	l.visibility_range_end_margin = 2.0
	preload("res://src/view/overhead.gd").hold(l)
	return l


## For things that talk but aren't characters (a captain hailing from a ship, a shipwright at the yard).
static func over(node: Node3D, text: String, height: float, seconds: float = 6.0) -> Label3D:
	var l: Label3D = node.get_node_or_null("Speech")
	if l == null:
		l = make(height)
		l.name = "Speech"
		l.no_depth_test = true  # a mast or a roof must not hide it
		l.visibility_range_end = 220.0  # (shouted across the water)
		node.add_child(l)
	l.text = text
	l.visible = true
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	l.set_meta("until", until)
	node.get_tree().create_timer(seconds, true).timeout.connect(func() -> void:
		if is_instance_valid(l) and int(l.get_meta("until")) <= until:
			l.visible = false)
	return l
