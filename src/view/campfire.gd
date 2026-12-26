extends RefCounted
## An open fire that burns: flames, smoke by day and night (ambience_view.gd "chimney"), light after dark (sky.gd "lamp"), its crackle
## (soundscape.gd "fire"). Put out like any lamp (tricks.gd).

static var _sheet: QuadMesh
static var _mat: ShaderMaterial


static func light(parent: Node3D, at: Vector3, size := 1.0) -> Node3D:
	if _sheet == null:
		_sheet = QuadMesh.new()
		_sheet.size = Vector2(0.62, 0.85)
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/flame.gdshader")
	var fire := Node3D.new()
	fire.name = "Flames"
	fire.position = at
	fire.scale = Vector3.ONE * size
	fire.add_to_group("lamp")
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.name = "Tongue%d" % k
		mi.mesh = _sheet
		mi.material_override = _mat
		mi.position.y = 0.40
		mi.rotation.y = k * PI / 3.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 160.0
		mi.set_instance_shader_parameter("seed", 3.7 * k + float(posmod(hash(at), 100)))
		fire.add_child(mi)
	var smoke := Marker3D.new()
	smoke.name = "Smoke"
	smoke.position.y = 0.9
	smoke.add_to_group("chimney")
	fire.add_child(smoke)
	parent.add_child(fire)
	return fire
