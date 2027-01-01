extends RefCounted
## Pictures of the things you carry for the menus: weapons are photographed once from their own model (so the picture is
## the thing), the rest is drawn in a few lines (hud_frame.gd picture). Without a graphics card: always the drawing.

const Weapons := preload("res://src/view/weapons.gd")
const Arms := preload("res://src/view/arms_maker.gd")
const Frame := preload("res://src/view/hud_frame.gd")
const Ui := preload("res://src/view/ui_theme.gd")

static var _made := {}  ## look -> Texture2D


## A control that shows it; `size` wide and high.
static func control(look: String, size: Vector2, hot := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.draw.connect(func() -> void:
		var t: Texture2D = _made.get(look)
		if t:
			var side := minf(c.size.x, c.size.y)
			var wide := side * t.get_width() / t.get_height()
			var fit := minf(1.0, c.size.x / wide)
			var r := Vector2(wide, side) * fit
			c.draw_texture_rect(t, Rect2((c.size - r) / 2.0, r), false, Color.WHITE if hot else Color(1, 1, 1, 0.85))
		else:
			c.draw_set_transform(c.size / 2.0, 0.0, Vector2.ONE * minf(c.size.x, c.size.y) / 42.0)
			Frame.picture(c, Vector2.ZERO, look, Ui.BRASS_LIGHT if hot else Ui.TEXT)
			c.draw_set_transform(Vector2.ZERO))
	if not _made.has(look):
		_photograph(look, c)
	return c


static func _photograph(look: String, on: Control) -> void:
	if DisplayServer.get_name() == "headless" or not (Arms.has(look) or Weapons.REAL.has(look)):
		_made[look] = null
		return
	on.tree_entered.connect(func() -> void:
		if _made.has(look):
			on.queue_redraw()
			return
		var tree := on.get_tree()
		var s: Control = load("res://src/view/menu/stage.gd").thing(look)
		s.spin = 0.0
		s.turn = 0.0
		s._now = 0.0
		s.stretch = false
		s.view.size = Vector2i(512, 512)
		s.view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		s.on.rotation = Vector3(0, s.turn, -PI / 2.0 + 0.32)
		s.set_process(false)
		s.position = Vector2(-4000, -4000)
		tree.root.add_child(s)
		for i in 3:
			await RenderingServer.frame_post_draw
		if not _made.has(look):
			var im: Image = s.view.get_texture().get_image()
			var used := im.get_used_rect()
			if used.size.x > 4 and used.size.y > 4:
				im = im.get_region(used)
			im.generate_mipmaps()
			_made[look] = ImageTexture.create_from_image(im)
		s.queue_free()
		if is_instance_valid(on):
			on.queue_redraw(), CONNECT_ONE_SHOT)
