extends RefCounted
## House walls built piece by piece in code (developer, 2026-12-14: "procedurally generated architecture... brick
## building code, stored in RAM and on disk when saved"). Each wall face is laid out around its openings (the door and
## every window house_style.gd places): the wall surface is cut into panels round the holes, each hole gets its four
## deep sides (reveals) through the wall's thickness, the inside face too; stone sills under the windows, a stone band
## at every floor, a stepped cornice under the roof (the stone foot is house_style.gd's). One mesh per house, two surfaces (wall,
## stone), kept in memory and written to disk with the save (building_cache.gd) so a town is never worked out twice.
## Looks only: the walls you bump into are still the plain boxes (island_builder._house).

const Cache := preload("res://src/view/building_cache.gd")
const WIN := Vector2(0.92, 1.04)  ## a window's hole (house_style's glass)
const SILL := 0.07

var wall := SurfaceTool.new()
var stone := SurfaceTool.new()
var _n_wall := 0
var _n_stone := 0


## The mesh arrays for house p (dictionary as in world.props): {"wall": arrays, "stone": arrays}. From the cache when
## this house was worked out before.
static func arrays(p: Dictionary, wall_t: float, floor_h: float, door: Vector2, floor: int) -> Dictionary:
	var key := "%s|%s|%s|%d|%d" % [p.get("name", ""), str(p.size), p.get("roof_style", ""), int(p.get("floors", 1)), floor]
	var kept: Variant = Cache.fetch(key)
	if kept is Dictionary:
		return kept
	var f := new()
	f._build(p, wall_t, floor_h, door, floor)
	var out := {"wall": f._commit(f.wall, f._n_wall), "stone": f._commit(f.stone, f._n_stone)}
	Cache.keep(key, out)
	return out


func _init() -> void:
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)


func _commit(st: SurfaceTool, n: int) -> Array:
	if n == 0:
		return []
	st.generate_normals()
	return st.commit_to_arrays()


func _build(p: Dictionary, t: float, floor_h: float, door: Vector2, only: int) -> void:
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var half := size / 2.0
	var floors := maxi(int(p.get("floors", 1)), 1)
	for f in floors:
		if f != only:
			continue  # (one floor per mesh: player.gd hides the floors above you indoors)
		var base := floor_h * f
		var high := (size.y if floors <= 1 else floor_h) if f == 0 else (floor_h if f < floors - 1 else size.y - base)
		var y := base + minf(1.6, high - 0.9)  # window middles, as house_style.gd
		var front_x: float = (door.x / 2.0 + half.x) / 2.0
		var front: Array = [Rect2(-front_x - WIN.x / 2.0, y - WIN.y / 2.0, WIN.x, WIN.y), Rect2(front_x - WIN.x / 2.0, y - WIN.y / 2.0, WIN.x, WIN.y)]
		if f == 0:
			front.append(Rect2(-door.x / 2.0, 0.0, door.x, door.y))
		var back: Array = [Rect2(-size.x * 0.25 - WIN.x / 2.0, y - WIN.y / 2.0, WIN.x, WIN.y), Rect2(size.x * 0.25 - WIN.x / 2.0, y - WIN.y / 2.0, WIN.x, WIN.y)]
		var side: Array = [Rect2(-WIN.x / 2.0, y - WIN.y / 2.0, WIN.x, WIN.y)] if size.z >= 5.0 else []
		# each face: (centre of the face, outward normal, across direction, width)
		_face(Vector3(0, 0, half.z), Vector3(0, 0, 1), Vector3(1, 0, 0), size.x, base, high, front, t)
		_face(Vector3(0, 0, -half.z), Vector3(0, 0, -1), Vector3(-1, 0, 0), size.x, base, high, _mirror(back), t)
		_face(Vector3(half.x, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), size.z, base, high, side, t)
		_face(Vector3(-half.x, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), size.z, base, high, side, t)
		for r: Rect2 in front:
			if r.size.x < 1.2:
				_sill(Vector3(0, 0, half.z), Vector3(0, 0, 1), Vector3(1, 0, 0), r)
		for r: Rect2 in _mirror(back):
			_sill(Vector3(0, 0, -half.z), Vector3(0, 0, -1), Vector3(-1, 0, 0), r)
		for r: Rect2 in side:
			_sill(Vector3(half.x, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), r)
			_sill(Vector3(-half.x, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), r)
		if f > 0:  # a stone band marks every floor
			_band(half, base - 0.1, 0.2, 0.07)
	if only == floors - 1:
		_band(half, size.y - 0.35, 0.18, 0.1)  # cornice: two steps under the eaves
		_band(half, size.y - 0.17, 0.17, 0.2)


func _mirror(list: Array) -> Array:
	return list.map(func(r: Rect2) -> Rect2: return Rect2(-r.end.x, r.position.y, r.size.x, r.size.y))


## One wall face: panels round the holes (outside and inside), and the reveals of each hole.
func _face(c: Vector3, n: Vector3, a: Vector3, width: float, base: float, high: float, holes: Array, t: float) -> void:
	var w := width / 2.0
	var xs := [-w, w]
	var ys := [base, base + high]
	for r: Rect2 in holes:
		xs.append_array([clampf(r.position.x, -w, w), clampf(r.end.x, -w, w)])
		ys.append_array([clampf(r.position.y, base, base + high), clampf(r.end.y, base, base + high)])
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var y0: float = ys[j]
			var y1: float = ys[j + 1]
			if x1 - x0 < 0.001 or y1 - y0 < 0.001:
				continue
			var mid := Vector2((x0 + x1) / 2.0, (y0 + y1) / 2.0)
			var open := false
			for r: Rect2 in holes:
				if r.has_point(mid):
					open = true
					break
			if open:
				continue
			# outside, then inside (t in, facing in; the side walls' inside stops short of the front and back walls)
			_quad(wall, c + a * x0 + Vector3(0, y0, 0), c + a * x1 + Vector3(0, y0, 0), c + a * x1 + Vector3(0, y1, 0), c + a * x0 + Vector3(0, y1, 0), n)
			var ci := c - n * t
			_quad(wall, ci + a * x1 + Vector3(0, y0, 0), ci + a * x0 + Vector3(0, y0, 0), ci + a * x0 + Vector3(0, y1, 0), ci + a * x1 + Vector3(0, y1, 0), -n)
	for r: Rect2 in holes:  # the deep sides of each hole
		var p0 := c + a * r.position.x + Vector3(0, r.position.y, 0)
		var p1 := c + a * r.end.x + Vector3(0, r.position.y, 0)
		var p2 := c + a * r.end.x + Vector3(0, r.end.y, 0)
		var p3 := c + a * r.position.x + Vector3(0, r.end.y, 0)
		var d := -n * t
		_quad(wall, p0, p0 + d, p1 + d, p1, Vector3.UP)          # bottom
		_quad(wall, p2, p2 + d, p3 + d, p3, Vector3.DOWN)        # top
		_quad(wall, p3, p3 + d, p0 + d, p0, a)                   # left side (faces across)
		_quad(wall, p1, p1 + d, p2 + d, p2, -a)                  # right side


## A stone sill under a window: a slab sticking out of the wall.
func _sill(c: Vector3, n: Vector3, a: Vector3, r: Rect2) -> void:
	var lo := c + a * (r.position.x - 0.1) + Vector3(0, r.position.y - SILL, 0)
	_slab(stone, lo, a * (r.size.x + 0.2), Vector3(0, SILL, 0), n * 0.14)


## A band right round the house at height y: `tall`, sticking out `out`.
func _band(half: Vector3, y: float, tall: float, out: float) -> void:
	var o := Vector3(half.x + out, 0, half.z + out)
	_slab(stone, Vector3(-o.x, y, -o.z), Vector3(o.x * 2.0, 0, 0), Vector3(0, tall, 0), Vector3(0, 0, o.z * 2.0), true)


## A box from corner `o` along three edges (only its outer sides; `ring` = a band round a house: no top/bottom drawn
## inside the walls, just the sides and the ledge on top).
func _slab(st: SurfaceTool, o: Vector3, ex: Vector3, ey: Vector3, ez: Vector3, ring := false) -> void:
	var c := [o, o + ex, o + ex + ez, o + ez]
	for k in 4:
		var p0: Vector3 = c[k]
		var p1: Vector3 = c[(k + 1) % 4]
		var nrm := (p1 - p0).cross(Vector3.UP).normalized()
		if nrm.dot((p0 + p1) / 2.0 - (o + (ex + ez) / 2.0)) < 0.0:
			nrm = -nrm
		_quad(st, p0, p1, p1 + ey, p0 + ey, nrm)
	_quad(st, c[0] + ey, c[1] + ey, c[2] + ey, c[3] + ey, Vector3.UP)
	if not ring:
		_quad(st, c[3], c[2], c[1], c[0], Vector3.DOWN)


## A four-cornered face, turned so its front faces `facing` (Godot: clockwise from the front).
func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, facing: Vector3) -> void:
	var flip := (p1 - p0).cross(p2 - p0).dot(facing) > 0.0  # counter-clockwise from the front: swap to clockwise
	var tri := [p0, p2, p1, p0, p3, p2] if flip else [p0, p1, p2, p0, p2, p3]
	for v: Vector3 in tri:
		st.add_vertex(v)
	if st == wall:
		_n_wall += 6
	else:
		_n_stone += 6
