extends Node
## Impostors (developer, 2026-12-14: "do the impostors for far trees"): each tree kind + shape variant
## (tree_maker.gd) is photographed once, side on, in flat white light (its own colours only), and far away it is drawn
## as two crossed cards with that picture (impostor.gdshader), lit by the real sun. Forests on the distance rings
## (terrain_view ring tiles, 200 m .. 1.5 km) are made of these: a few triangles a tree instead of thousands.
## Node "Impostors" under Generated (world_gen). The pictures are taken over the first frames; until a picture is
## ready its cards are simply empty (the materials hold a texture that is filled in place).

const TreeMaker := preload("res://src/view/tree_maker.gd")
const PIXELS := 256  ## picture width (height follows the tree's shape)

static var _tex := {}  ## key -> ImageTexture (filled once baked)
static var _mat := {}  ## key -> ShaderMaterial
static var _mesh := {}  ## key -> crossed cards fitted to the tree
static var _queue: Array = []


static func key(kind: String, v: int) -> String:
	return kind + str(v)


## The crossed cards for this tree (fitted to its bounds; the picture's empty edges are cut out by alpha).
static func mesh(kind: String, v: int) -> ArrayMesh:
	var k := key(kind, v)
	if not _mesh.has(k):
		var box: AABB = TreeMaker.mesh(kind, v, 1).get_aabb()
		var w := maxf(box.size.x, box.size.z)
		var h := box.end.y
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: Vector3 in [Vector3(w * 0.5, 0, 0), Vector3(0, 0, w * 0.5)]:
			var up := Vector3(0, h, 0)
			var low := Vector3(0, -1.2, 0)  # (a little into the ground: the distance rings sit lower than the real ground)
			var quad := [[-side + low, Vector2(0, 1)], [side + low, Vector2(1, 1)], [side + up, Vector2(1, 0)], [-side + up, Vector2(0, 0)]]
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[i][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[i][0])
		_mesh[k] = st.commit()
	return _mesh[k]


static func material(kind: String, v: int) -> ShaderMaterial:
	var k := key(kind, v)
	if not _mat.has(k):
		var tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))  # (empty until baked)
		_tex[k] = tex
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/impostor.gdshader")
		m.set_shader_parameter("picture", tex)
		_mat[k] = m
		_queue.append([kind, v])
	return _mat[k]


func _ready() -> void:
	set_process(DisplayServer.get_name() != "headless")


var _busy := false


## One picture at a time, a couple of frames each, while the game runs.
func _process(_delta: float) -> void:
	if _busy or _queue.is_empty():
		return
	_busy = true
	var job: Array = _queue.pop_front()
	await _bake(job[0], job[1])
	_busy = false


func _bake(kind: String, v: int) -> void:
	var tree := TreeMaker.mesh(kind, v, 1)
	var box: AABB = tree.get_aabb()
	var w := maxf(box.size.x, box.size.z)
	var h := box.end.y + 1.2
	var vp := SubViewport.new()
	vp.size = Vector2i(PIXELS, clampi(int(PIXELS * h / maxf(w, 0.5)), 64, PIXELS * 4))
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var high := DirectionalLight3D.new()  # light from above, whatever the hour: the lobes of a crown and its dark underside stay in the picture
	high.rotation = Vector3(deg_to_rad(-62.0), deg_to_rad(28.0), 0)
	high.light_energy = 1.15
	high.light_specular = 0.0
	vp.add_child(high)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = h
	cam.position = Vector3(0, h / 2.0 - 1.2, 50.0)
	cam.far = 120.0
	vp.add_child(cam)
	var mm := MultiMesh.new()  # (as the real ones are drawn: the leaves ask their plant how autumnal it is)
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = tree
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D())
	mm.set_instance_custom_data(0, Color(0.5, TreeMaker.dryness(kind), 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	vp.add_child(mi)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img:
		var done := [null]
		var task := WorkerThreadPool.add_task(func() -> void: done[0] = _filled(img), false, "impostor")
		while not WorkerThreadPool.is_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
		(_tex[key(kind, v)] as ImageTexture).set_image(done[0])


## The empty part of the picture gets the tree's own mean colour: black there crept into the small pictures and drew a
## dark line round every far tree.
static func _filled(img: Image) -> Image:
	img.convert(Image.FORMAT_RGBA8)
	var d := img.get_data()
	var sum := Vector3.ZERO
	var n := 0
	for i in range(0, d.size(), 4):
		if d[i + 3] > 200:
			sum += Vector3(d[i], d[i + 1], d[i + 2])
			n += 1
	if n > 0:
		sum /= float(n)
		for i in range(0, d.size(), 4):
			if d[i + 3] < 128:
				d[i] = int(sum.x)
				d[i + 1] = int(sum.y)
				d[i + 2] = int(sum.z)
	var out := Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, d)
	out.generate_mipmaps()
	return out
