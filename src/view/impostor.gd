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
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = h
	cam.position = Vector3(0, h / 2.0 - 1.2, 50.0)
	cam.far = 120.0
	vp.add_child(cam)
	var mi := MeshInstance3D.new()
	mi.mesh = tree
	vp.add_child(mi)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img:
		img.generate_mipmaps()
		(_tex[key(kind, v)] as ImageTexture).set_image(img)
