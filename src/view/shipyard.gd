extends StaticBody3D
## A shipyard (ADR-005, ADR-009; placed by src/sim/sites.gd, dressed by site_style.gd `yard`): a ship house over a slipway
## running into the sea. The ship on it is a real order of the world's books (csharp/Sim/Harbour.cs): somebody paid for
## her, she takes the island's own timber, iron and cloth day by day, and when she is done she slides into the water and
## belongs to them. You see her keel, then her frames from the middle out, then her planks rising; masts are stepped
## afloat. No timber on the island: the stacks are empty and the work stands still. E at the sign = the shipwright.

const ShipModel := preload("res://src/view/ship_model.gd")
const Bridge := preload("res://src/bridge/ShipBridge.cs")
const Order := preload("res://src/sim/order.gd")
const NEAR := 260.0  ## metres: the ship is only made when somebody is about

var length := 26.0
var island := -1
var _hull: Node3D
var _frames: MeshInstance3D
var _skin: MeshInstance3D
var _shown := -1.0
var _shown_class := ""
var _shown_for := ""
var _built_class := ""  ## what stands on the slip, for whoever sails her off it
var _built_for := ""
var _check := 0.0
var _label: Label3D
var _logs := -1
static var _mat: ShaderMaterial


func _ready() -> void:
	add_to_group("building")
	add_to_group("shipyard")
	var mat := _wood("#8b6a48")
	var ramp := MeshInstance3D.new()  # the slipway: a plank ramp from the yard down into the water
	var box := BoxMesh.new()
	box.size = Vector3(9.0, 0.4, length)
	ramp.mesh = box
	ramp.material_override = preload("res://src/view/prop_maker.gd").material("wood")
	var tilt := atan2(2.6, length)
	ramp.rotation.x = tilt
	ramp.position = Vector3(0, -0.6, length * 0.5 - 4.0)
	add_child(ramp)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	col.shape = shape
	col.transform = ramp.transform
	add_child(col)
	_hull = Node3D.new()
	_hull.name = "Hull"
	_hull.rotation.x = tilt
	add_child(_hull)
	var sign := Node3D.new()
	sign.name = "Sign"
	sign.position = Vector3(-6.0, 0.0, -11.0)
	add_child(sign)
	sign.add_to_group("interactable")
	sign.set_meta("kind", "shipyard")
	sign.set_meta("yard", name)
	for part: Array in [[Vector3(1.7, 0.9, 0.08), Vector3(0, 1.75, 0)], [Vector3(0.12, 2.3, 0.12), Vector3(-0.8, 1.15, 0)], [Vector3(0.12, 2.3, 0.12), Vector3(0.8, 1.15, 0)]]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = part[0]
		post.mesh = pm
		post.material_override = preload("res://src/view/prop_maker.gd").material("wood")
		post.position = part[1]
		sign.add_child(post)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0006
	_label.font_size = 30
	_label.position = Vector3(0, 3.0, 0)
	_label.visibility_range_end = 60.0
	sign.add_child(_label)
	preload("res://src/view/overhead.gd").hold(_label)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 2.0
	var gen := get_tree().get_first_node_in_group("world_gen")
	var cam := get_viewport().get_camera_3d()
	if gen == null or not gen.has_method("yard") or (cam and cam.global_position.distance_to(global_position) > NEAR):
		return
	var y: Dictionary = gen.yard(name, island)
	show_work(y)
	_hands(gen, y, cam)


var _crew: Array = []


## The shipwrights: people of this island, at work here by day while there is something to work with.
func _hands(gen: Node, y: Dictionary, cam: Camera3D) -> void:
	_crew = _crew.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree())
	var hour: float = get_node("/root/World").clock.hour()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or gen.population == null or gen.population.Busy or y.get("ship", "") == "" or y.get("short", "") != "" or hour < 6.5 or hour > 19.0 \
			or _crew.size() >= 4 or island < 0 or player.global_position.distance_to(global_position) > 105.0 or not gen.ground_ready(global_position.x, global_position.z):
		return
	var spots := get_children().filter(func(c: Node) -> bool: return c.is_in_group("spot"))
	if spots.is_empty():
		return
	var spot: Node3D = spots[_crew.size() % spots.size()]
	if player.global_position.distance_to(global_position) < 45.0 and not gen._out_of_sight(Vector2(spot.global_position.x, spot.global_position.z), cam):
		return  # (they don't appear before your eyes)
	for row: int in gen.population.Pick(gen.world.islands[island].name, 12, hash([str(name), "hands"])):
		if gen._bg.has(row):
			continue
		var n: Node3D = gen._spawn(row, spot.global_position + Vector3.UP * 0.3)
		if n:
			n.set_meta("shipwright", true)
			n._stats["stroll"] = true
			n.errands = [{"from": 6, "to": 20, "place": [spot.global_position.x, spot.global_position.z]}]
			_crew.append(n)
		return


## What the books say is on the slip: {ship, label, length, share, for, owner, short, queue, stock}; "ship" "" = nothing.
func show_work(y: Dictionary) -> void:
	var p := float(y.get("share", 0.0))
	if y.get("ship", "") == "":
		_label.text = "%s\n%s" % [tr("Shipyard"), tr("The slip is empty")]
	else:
		_label.text = "%s\n%s %s: %d%%" % [tr("Shipyard"), tr(String(y.label)), tr("for %s") % y.owner, int(p * 100.0)]
		if y.get("short", "") != "":
			_label.text += "\n" + (tr("The work stands still: no %s") % y.short)
	var logs := int(round(clampf(float(y.get("stock", 1.0)), 0.0, 1.0) * 18.0))
	if logs != _logs:
		_logs = logs
		for i in 18:
			var l := get_node_or_null("Log%d" % i) as Node3D
			if l:
				l.visible = i < logs
		var pile := get_node_or_null("Timber") as CollisionShape3D
		if pile:
			var rows := ceili(logs / 6.0)
			pile.disabled = rows == 0
			pile.shape.size.y = maxf(0.31 * rows, 0.1)
			pile.position.y = pile.shape.size.y / 2.0
	var changed: bool = str(y.get("ship", "")) != _shown_class or str(y.get("for", "")) != _shown_for or p < _shown - 0.02
	if not changed and absf(p - _shown) < 0.02:
		return
	if changed and _shown > 0.6 and _hull.get_child_count() > 0:
		_launch()
	_shown = p
	_built_class = str(y.get("ship", ""))
	_built_for = str(y.get("for", ""))
	_shown_class = str(y.get("ship", ""))
	_shown_for = str(y.get("for", ""))
	_build(changed)


## The ship at `_shown` of the work: frames up to 0.45, planks and decks from there to 0.95.
func _build(anew: bool) -> void:
	if anew:
		for c in _hull.get_children():
			_hull.remove_child(c)
			c.queue_free()
		_frames = null
		_skin = null
	if _shown_class == "":
		return
	var cls := Order.ship(_shown_class)
	var kind := {"cutter": "cutter", "dinghy": "dinghy"}.get(_shown_class, _shown_class) as String
	var l := float(cls.length)
	var plan := ShipModel.plan(kind, l, "navy" if _shown_for.begins_with("unit") else ("pirate" if _shown_for.begins_with("crew") else "merchant"), 0, {})
	var c: Dictionary = ShipModel.CLASSES[kind]
	var deep := l * float(c.draft)
	# her keel lies along the slip, her bow inland; a long ship reaches out over the water
	_hull.position = Vector3(0, -0.35, -6.0) + Basis(Vector3.RIGHT, _hull.rotation.x) * Vector3(0, deep + l * 0.03 + 0.1, l * 0.5)
	if _frames == null:
		_frames = MeshInstance3D.new()
		_frames.name = "Frames"
		_frames.material_override = _material()
		_hull.add_child(_frames)
	if _shown > 0.12 and not _hull.has_node("Solid"):  # (you walked through the ship on the slip)
		var solid := StaticBody3D.new()
		solid.name = "Solid"
		solid.add_to_group("building")
		var shape := ConvexPolygonShape3D.new()
		shape.points = Bridge.Round(plan, -deep, 0.0)
		var col := CollisionShape3D.new()
		col.shape = shape
		solid.add_child(col)
		_hull.add_child(solid)
	var bones := clampf(_shown / 0.45, 0.02, 1.0)
	if not _frames.has_meta("share") or absf(float(_frames.get_meta("share")) - bones) > 0.04:
		_frames.set_meta("share", bones)
		_frames.mesh = Bridge.Frames(plan, bones)
	if _shown > 0.45:
		if _skin == null:
			_skin = MeshInstance3D.new()
			_skin.name = "Planks"
			_skin.mesh = Bridge.Build(plan, false).hull
			_skin.material_override = _material()
			_hull.add_child(_skin)
		var top := float(c.deck) + float(c.rail) + maxf(float(c.fore), float(c.aft)) + 0.6  # (no higher: masts are stepped afloat)
		_skin.set_instance_shader_parameter("built", lerpf(-deep, top, clampf((_shown - 0.45) / 0.5, 0.0, 1.0)))
		_skin.set_instance_shader_parameter("worn", 0.0)


var _for: Node3D  ## your new ship: she takes over from what slides down the slip
var _afloat := Callable()


## You take her over: down she goes, and `then` she floats there, a ship like any other.
func launch_her(boat: Node3D, then: Callable) -> void:
	_for = boat
	_afloat = then
	boat.visible = false
	boat.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), _in_the_water(boat.global_position.y))
	boat.moored = true
	if _hull.get_child_count() == 0:
		_shown_class = boat.ship_class
		_shown = 0.99
		_build(true)
	_launch()
	_build(true)


func _in_the_water(y: float) -> Vector3:
	var at := to_global(_hull.position + _hull.basis.z * (length + 26.0))
	return Vector3(at.x, y, at.z)


## Done: she slides down into the water, and from there somebody sails her away.
func _launch() -> void:
	var gone := Node3D.new()
	add_child(gone)
	gone.transform = _hull.transform
	for c in _hull.get_children():
		if c is StaticBody3D:
			c.free()
			continue
		c.reparent(gone, false)
		if c.name == "Planks":
			(c as MeshInstance3D).set_instance_shader_parameter("built", 99.0 if _shown_class == "" else 12.0)
	_frames = null
	_skin = null
	var down := gone.position + gone.basis.z * (length + 26.0)
	var t := create_tween()
	t.tween_property(gone, "position", down, 9.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(gone, "rotation:x", 0.0, 9.0).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		preload("res://src/view/splash.gd").burst(get_tree(), gone.global_position, 3.0))
	var mine := _for
	var then := _afloat
	var cls := _built_class
	var owner_ := _built_for
	_for = null
	_afloat = Callable()
	t.tween_callback(func() -> void:
		gone.queue_free()
		if is_instance_valid(mine):
			mine.visible = true
			mine.reset_physics_interpolation()
			then.call()
		elif island >= 0 and cls != "":
			get_node("/root/Errands").ferries.launched(cls, owner_, Transform3D(Basis(Vector3.UP, global_rotation.y), Vector3(gone.global_position.x, -0.3, gone.global_position.z)), island))
	preload("res://src/view/happenings.gd").tell("launch", global_position, str(Order.ship(_shown_class).label).to_lower(), false)


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/hull_build.gdshader")
	return _mat


static func _wood(color: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.roughness = 0.9
	return m
