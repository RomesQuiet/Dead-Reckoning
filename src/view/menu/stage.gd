extends SubViewportContainer
## A small stage in a menu (2026-12-31): a person as they are now, or a thing, lit from a window, that you can turn with
## the mouse. The world stands still behind the menu; this keeps moving.

const Rig := preload("res://src/view/rig.gd")
const Weapons := preload("res://src/view/weapons.gd")

var view: SubViewport
var on: Node3D  ## what stands there hangs from this
var rig: Rig
var cam: Camera3D
var face := 0.0  ## 0 = all of them, 1 = the face
var turn := 0.35
var spin := 0.0  ## turns by itself, radians a second
var _now := 0.35
var _dragging := false
var _reach := 0.0  ## a thing's half size: the camera stands back for it


static func person(look: Dictionary, close := 0.0, held := "") -> Control:
	var s: Control = load("res://src/view/menu/stage.gd").new()
	s.face = close
	s._build()
	s.rig = Rig.attach(s.on, look)
	s.rig.body.Always = true
	s.rig.body.TurnOnSpot(false)
	s.hold(held)
	return s


## A weapon by itself, slowly turning.
static func thing(look: String) -> Control:
	var s: Control = load("res://src/view/menu/stage.gd").new()
	s.spin = 0.5
	s._build()
	s.show_thing(look)
	return s


func hold(look: String) -> void:
	if rig:
		Weapons.hold(rig, look)


func show_thing(look: String) -> void:
	for c in on.get_children():
		on.remove_child(c)
		c.queue_free()
	var it := Node3D.new()
	on.add_child(it)
	Weapons.fill(it, look)
	var box := AABB()
	for m: MeshInstance3D in it.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n != it and n is Node3D:
			t = n.transform * t
			n = n.get_parent()
		var b: AABB = t * m.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	it.position = -box.get_center()
	_reach = maxf(box.size.length() / 2.0, 0.05)
	if box.size.z > box.size.x:  # its broad side to us (blades are thin seen from the front)
		it.position = -(Basis(Vector3.UP, PI / 2.0) * box.get_center())
		it.rotation.y = PI / 2.0
	on.rotation = Vector3(0, 0, -0.9)
	_place()


func _build() -> void:
	stretch = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	process_mode = Node.PROCESS_MODE_ALWAYS
	gui_input.connect(_input_here)
	view = SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(view)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.66, 0.67, 0.72)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = e
	view.add_child(we)
	for l: Array in [[Vector3(-28, 215, 0), Color(1.0, 0.95, 0.87), 1.8, true], [Vector3(-12, 100, 0), Color(0.62, 0.74, 1.0), 0.5, false], [Vector3(-25, -20, 0), Color(1.0, 0.76, 0.5), 1.1, false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		sun.shadow_enabled = l[3]
		sun.shadow_blur = 1.5
		sun.directional_shadow_max_distance = 9.0
		view.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 26.0
	view.add_child(cam)
	cam.current = true
	on = Node3D.new()
	view.add_child(on)


func _input_here(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		turn += event.relative.x * 0.010


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if spin != 0.0 and not _dragging:
		turn += spin * delta
	_now = lerpf(_now, turn, 1.0 - exp(-delta * 12.0))
	if rig:
		rig.move(Vector3.ZERO, _now)
		rig.body.Snap(_now)
	else:
		on.rotation.y = _now
	_place()


func _place() -> void:
	if rig == null:
		cam.position = Vector3(0, 0, -_reach / tan(deg_to_rad(cam.fov / 2.0)) * 1.05)
		cam.look_at_from_position(cam.position, Vector3.ZERO)
		return
	var tall: float = rig.body.Tall
	var eye := lerpf(tall * 0.5, tall - 0.13, face)
	cam.look_at_from_position(Vector3(0.0, eye + 0.06 * (1.0 - face), -lerpf(tall * 2.45, 1.25, face)), Vector3(0.0, eye, 0.0))
	rig.look_at(cam.position if absf(angle_difference(_now, 0.0)) < 1.3 else Vector3.INF)
