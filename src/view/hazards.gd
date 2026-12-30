extends Node3D
## Draws the sea's dangers near the player (src/sim/navigation.gd) and tells boat.gd about squalls.
## Node "Hazards" under "Generated" (world_gen.gd). Rebuilds when you move far or your skill changes.
## Reefs = solid rocks (world layer 1: the boat's crash damage does the rest). Squalls = dark cloud columns.

const Navigation := preload("res://src/sim/navigation.gd")
const SHOW_RADIUS := 500.0
const REBUILD_AFTER := 100.0  ## metres moved before the set of dangers is looked at again

var islands: Array = []  ## set by world_gen.gd
var cheat_skill := -1.0  ## >= 0: the cheat console forces this skill
var _built_at := Vector2(INF, INF)
var _built_skill := -1.0
var _nodes := {}  ## Vector2i cell -> Node3D
var _data := {}  ## Vector2i cell -> hazard dict
var _check_left := 0.0


func _ready() -> void:
	add_to_group("hazards")


func current_skill() -> float:
	if cheat_skill >= 0.0:
		return cheat_skill
	var player := get_tree().get_first_node_in_group("player")
	return minf(Navigation.skill(player.sailed, player.navigator_skill) + (0.1 if get_node("/root/Errands").mates.posted("lookout") > 0 else 0.0), 1.0) if player else 0.0  # (a lookout sees the reef sooner)


func _process(delta: float) -> void:
	_check_left -= delta / maxf(Engine.time_scale, 1.0)
	if _check_left > 0.0:
		return
	_check_left = 0.5 if Engine.time_scale <= 25.0 else 0.15
	var focus := _focus()
	var skill := current_skill()
	if focus.distance_to(_built_at) > REBUILD_AFTER or not is_equal_approx(skill, _built_skill):
		rebuild(focus)
	var minutes: float = World.clock.minutes
	for cell: Vector2i in _nodes:  # squalls show only while they're up
		var h: Dictionary = _data[cell]
		if h.kind == "squall":
			_nodes[cell].visible = Navigation.active(h, minutes)


## The point we look around: your boat while you sail, otherwise you.
func _focus() -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return Vector2.ZERO
	return Vector2(player.global_position.x, player.global_position.z)


func rebuild(focus: Vector2) -> void:
	_built_at = focus
	_built_skill = current_skill()
	var wanted := {}
	for h: Dictionary in Navigation.near(World.world_seed, focus, SHOW_RADIUS * clampf(Engine.time_scale / 25.0, 1.0, 2.0), _built_skill, islands):
		wanted[h.cell] = h
	for cell: Vector2i in _nodes.keys():
		if not wanted.has(cell):
			_nodes[cell].queue_free()
			_nodes.erase(cell)
			_data.erase(cell)
	for cell: Vector2i in wanted:
		if not _nodes.has(cell):
			_data[cell] = wanted[cell]
			_nodes[cell] = _make(wanted[cell])
			add_child(_nodes[cell])


func hazard_count() -> int:
	return _nodes.size()


func _make(h: Dictionary) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = h.seed
	if h.kind == "reef":
		var body := StaticBody3D.new()
		body.name = "Reef_%d_%d" % [h.cell.x, h.cell.y]
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(h.pos.x, -0.4, h.pos.y)
		var mat := StandardMaterial3D.new()
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		mat.albedo_color = Color("#5d5a55")
		for i in rng.randi_range(3, 5):
			var rock := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			var r: float = rng.randf_range(0.35, 0.6) * h.radius
			sphere.radius = r
			sphere.height = r * 1.6
			rock.mesh = sphere
			rock.material_override = mat
			var at := Vector3(rng.randf_range(-0.5, 0.5) * h.radius, 0.0, rng.randf_range(-0.5, 0.5) * h.radius)
			rock.position = at
			body.add_child(rock)
			var col := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius = r * 0.9
			shape.height = 4.0
			col.shape = shape
			col.position = at
			body.add_child(col)
		return body
	var cloud := MeshInstance3D.new()
	cloud.name = "Squall_%d_%d" % [h.cell.x, h.cell.y]
	var cyl := CylinderMesh.new()
	cyl.top_radius = h.radius * 0.8
	cyl.bottom_radius = h.radius
	cyl.height = 70.0
	cyl.radial_segments = 40
	cyl.cap_top = false
	cyl.cap_bottom = false
	cloud.mesh = cyl
	var m := ShaderMaterial.new()  # rain falling out of a dark cloud: thick in the middle, no edge to it
	m.shader = preload("res://src/view/squall.gdshader")
	cloud.material_override = m
	var top := MeshInstance3D.new()
	var room := BoxMesh.new()  # (the cloud is marched through inside this box)
	var half := Vector3(h.radius * 2.3, 50.0, h.radius * 2.3)
	room.size = half * 2.0
	top.mesh = room
	var tm := m.duplicate() as ShaderMaterial
	tm.set_shader_parameter("cloud", 1.0)
	tm.set_shader_parameter("half_", half)
	tm.set_shader_parameter("seed", float(absi(hash(h.cell)) % 97) * 0.137)
	top.material_override = tm
	top.position.y = 78.0
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.add_child(top)
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.position = Vector3(h.pos.x, 30.0, h.pos.y)
	return cloud


## What the squalls at a point do to a boat (summed). Empty = calm.
func squall_at(point: Vector2) -> Dictionary:
	var push := Vector2.ZERO
	var damage := 0.0
	var slow := 0.0
	var minutes: float = World.clock.minutes
	for cell: Vector2i in _data:
		var e := Navigation.squall_effect(_data[cell], point, minutes)
		if not e.is_empty():
			push += e.push
			damage += e.damage
			slow = maxf(slow, e.slow)
	return {} if damage == 0.0 and slow == 0.0 else {"push": push, "damage": damage, "slow": slow}
