extends Node3D
## A merchant ship you can see (ADR-001): the view of a shipment at sea (world_gen.gd `shipments`). It isn't driven
## by physics: it sits where its voyage is at this game minute (shore to shore, nudged off any land on the way).
## Board it from your boat (E) to rob it: src/view/errands.gd board_ship().

const WATER_Y := -0.3
var ship: Dictionary = {}  ## the shipment: {id, from, to, good, amount, depart, arrive, fx, fz, tx, tz, robbed}
var _label: Label3D


func _ready() -> void:
	for part: Array in [[Vector3(2.6, 1.2, 7.5), Vector3(0, 0.3, 0), "#7a5230"], [Vector3(0.2, 6.5, 0.2), Vector3(0, 3.8, 0), "#5c3a1e"],
			[Vector3(0.1, 4.0, 3.6), Vector3(0, 4.2, 0.3), "#e8dcc0"], [Vector3(1.8, 0.8, 2.2), Vector3(0, 1.2, -1.8), "#a0703c"]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mi.material_override = mat
		mi.visibility_range_end = 1500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.fixed_size = true
	_label.pixel_size = 0.0006
	_label.font_size = 32
	_label.position = Vector3(0, 8, 0)
	_label.visibility_range_end = 120.0
	add_child(_label)
	_place()


func _physics_process(_delta: float) -> void:
	_place()


## Where the voyage is now. Over land (a straight route can cross an island)? Pushed out to that island's shore.
func _place() -> void:
	var t := clampf((World.clock.minutes - float(ship.depart)) / maxf(float(ship.arrive) - float(ship.depart), 1.0), 0.0, 1.0)
	var a := Vector2(ship.fx, ship.fz)
	var b := Vector2(ship.tx, ship.tz)
	var p: Vector2 = a.lerp(b, t)
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen and gen.terrain and gen.terrain.terrain.height(p.x, p.y) > -1.0:
		for isl: Dictionary in gen.world.islands:
			var c := Vector2(isl.pos[0], isl.pos[1])
			if p.distance_to(c) < float(isl.radius) + 60.0:
				p = c + (p - c).normalized() * (float(isl.radius) + 60.0)
	global_position = Vector3(p.x, WATER_Y, p.y)
	var dir := Vector3(b.x - a.x, 0, b.y - a.y)
	if dir.length() > 0.1:
		look_at(global_position + dir, Vector3.UP)
	_label.text = "%d %s" % [int(ship.amount), ship.good]
