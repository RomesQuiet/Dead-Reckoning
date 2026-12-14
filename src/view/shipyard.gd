extends StaticBody3D
## A shipyard (ADR-005, placed by src/sim/sites.gd, built by island_builder.gd): a slipway down into the sea with a
## ship on it. What is being built and how far along it is lives in world_gen.gd `yards` (saved): its keel, then its
## ribs, then its planks and mast appear as the work goes on. E at the sign = the shipwright's menu (src/view/errands.gd):
## buy a new ship, order upgrades.

var length := 26.0
var island := -1
var _hull: Node3D
var _shown := -1.0
var _shown_class := ""
var _check := 0.0
var _label: Label3D
const RIBS := 14


func _ready() -> void:
	add_to_group("building")
	add_to_group("shipyard")
	var mat := _mat("#8b6a48")
	# the slipway: a plank ramp from the yard down into the water, on posts
	var ramp := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(9.0, 0.4, length)
	ramp.mesh = box
	ramp.material_override = mat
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
	_hull.position = Vector3(0, -0.2, length * 0.5 - 4.0)
	add_child(_hull)
	var sign := Node3D.new()
	sign.name = "Sign"
	sign.position = Vector3(-6.5, 0.0, -5.0)
	add_child(sign)
	sign.add_to_group("interactable")
	sign.set_meta("kind", "shipyard")
	sign.set_meta("yard", name)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.6, 1.0, 0.1)
	post.mesh = pm
	post.material_override = mat
	post.position = Vector3(0, 1.6, 0)
	sign.add_child(post)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0006
	_label.font_size = 30
	_label.position = Vector3(0, 3.0, 0)
	_label.visibility_range_end = 60.0
	sign.add_child(_label)


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or not gen.has_method("yard"):
		return
	var y: Dictionary = gen.yard(name, island)
	var p := clampf((float(get_node("/root/World").clock.minutes) - float(y.start)) / maxf(float(y.days) * 1440.0, 1.0), 0.0, 1.0)
	_label.text = "%s\n%s: %d%%" % [tr("Shipyard"), tr(String(y.label)), int(p * 100.0)]
	if absf(p - _shown) < 0.02 and y.ship == _shown_class:
		return
	_shown = p
	_shown_class = y.ship
	_build_hull(float(y.length), p)


## The ship on the slipway at share p of the work: keel (0+), ribs (up to 50%), planks (50-90%), mast (90%+).
func _build_hull(ship_length: float, p: float) -> void:
	for c in _hull.get_children():
		c.queue_free()
	var l := minf(ship_length, length - 2.0)
	var beam := clampf(l * 0.28, 1.8, 7.0)
	var wood := _mat("#6b4a2a")
	var plank := _mat("#9a7048")
	_part(Vector3(0.4, 0.5, l), Vector3(0, 0.45, 0), wood)  # keel
	var ribs := int(round(clampf(p / 0.5, 0.0, 1.0) * RIBS))
	for k in ribs:
		var z := -l / 2.0 + l * (k + 0.5) / RIBS
		var w := beam * (1.0 - pow(absf(z) / (l / 2.0), 2.0) * 0.7)
		for side in [-1, 1]:
			_part(Vector3(0.25, beam * 0.55, 0.25), Vector3(side * w / 2.0, 0.6 + beam * 0.27, z), wood)
		_part(Vector3(w, 0.2, 0.25), Vector3(0, 0.7, z), wood)
	var planks := clampf((p - 0.5) / 0.4, 0.0, 1.0)
	if planks > 0.0:
		for side in [-1, 1]:
			for row in int(ceil(planks * 4.0)):
				_part(Vector3(0.12, beam * 0.13, l * 0.86), Vector3(side * beam * 0.47, 0.75 + row * beam * 0.14, 0), plank)
	if p >= 0.9:
		_part(Vector3(0.3, l * 0.7, 0.3), Vector3(0, 0.7 + l * 0.35, -l * 0.05), wood)


func _part(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hull.add_child(mi)


static func _mat(color: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m
