extends "res://tests/test_base.gd"
## 2026-12-06 (developer: "the islands' terrain is very low resolution"): fine bumps on the ground, more ridge octaves on
## big islands, and two rings of finer-than-far, walkless ground tiles (Mid 8 m / 1.5 km, Fine 16 m / 5 km).

const Terrain := preload("res://src/sim/terrain.gd")


## Mean second difference of the ground along a line, at `step` metres: how bumpy it is at that scale.
func _bumpy(t: RefCounted, from: Vector2, dir: Vector2, step: float, count: int) -> float:
	var total := 0.0
	var n := 0
	for k in count:
		var p := from + dir * step * k
		var h0: float = t.height(p.x - dir.x * step, p.y - dir.y * step)
		var h1: float = t.height(p.x, p.y)
		var h2: float = t.height(p.x + dir.x * step, p.y + dir.y * step)
		if h0 > 3.0 and h1 > 3.0 and h2 > 3.0 and absf(h0 - h1) < 4.0 and absf(h2 - h1) < 4.0:  # (inland, and not a cliff: those are not "fine bumps")
			total += absf(h0 - 2.0 * h1 + h2)
			n += 1
	return total / maxf(float(n), 1.0)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var big := {}
	for isl: Dictionary in gen.world.islands:
		if float(isl.radius) > float(big.get("radius", 0.0)):
			big = isl
	var t := Terrain.new(gen.world.islands)
	var i: int = gen.world.islands.find(big)
	check(t._ridge[i].fractal_octaves >= 5, "a big island's ridges get more octaves so the finest crests stay ~45 m (%d, radius %.0f)" % [t._ridge[i].fractal_octaves, big.radius])
	var c := Vector2(big.pos[0], big.pos[1])
	var with := 0.0
	var without := 0.0
	var flat := Terrain.new(gen.world.islands)
	for k in gen.world.islands.size():
		flat._detail[k].frequency = 1.0e-9  # (no fine bumps: a nearly constant value)
	for a in 12:
		var dir := Vector2.from_angle(a * TAU / 12.0)
		with += _bumpy(t, c, dir, 7.0, 40)
		without += _bumpy(flat, c, dir, 7.0, 40)
	check(with > without * 1.15 and with > 0.05, "the ground has fine bumps: roughness at 7 m is %.3f (%.3f without them)" % [with / 12.0, without / 12.0])
	# the rings
	var tv: Node = gen.terrain
	var at := Vector2(big.pos[0], big.pos[1]) + Vector2(float(big.radius) * 0.3, 0)
	player.global_position = Vector3(at.x, 30.0, at.y)
	tv.stream_around(at, 999)
	var built := 0
	for k in 400:
		if tv.stream_rings(at):
			built += 1
	check(tv.ring_tile_count(0) >= 20 and tv.ring_tile_count(1) >= 40, "Mid (%d) and Fine (%d) tiles build round you" % [tv.ring_tile_count(0), tv.ring_tile_count(1)])
	var mid: MeshInstance3D = null
	for ch in tv.get_children():
		if String(ch.name).begins_with("Mid_"):
			mid = ch
			break
	check(mid != null and mid.get_child_count() == 0, "ring tiles are only looks: no collision to slow the physics")
	# a Mid tile follows the real ground (to within what 8 m vertices can show)
	var worst := 0.0
	var key: Vector2i = tv._tiles[0].keys()[0]
	var tile: MeshInstance3D = tv._tiles[0][key]
	var verts: PackedVector3Array = tile.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts:
		var real: float = tv.terrain.height(tile.position.x + v.x, tile.position.z + v.z)
		worst = maxf(worst, absf(v.y + 1.0 - real))  # (sunk 1 m)
	check(worst < 0.01, "a Mid tile's vertices sit on the real ground, 1 m under (worst error %.4f m)" % worst)
	# going away frees them
	player.global_position = Vector3(at.x + 40000.0, 30.0, at.y)
	for k in 3:
		tv.stream_rings(at + Vector2(40000.0, 0))
	check(tv.ring_tile_count(0) == 0 and tv.ring_tile_count(1) == 0, "far from there the tiles are freed")
	# ground worked out once is kept: in memory, and on disk once saved
	var cache = load("res://src/view/terrain_cache.gd")
	player.global_position = Vector3(at.x, 30.0, at.y)
	tv.stream_around(at, 999)
	var key_here := Vector2i(floori(at.x / 64.0), floori(at.y / 64.0))
	var kept: Variant = cache.fetch(cache.Kind.CHUNK, key_here.x, key_here.y)
	check(kept != null and kept.size() > 0 and is_equal_approx(kept[0], tv.terrain.height(key_here.x * 64.0, key_here.y * 64.0)), "the ground under you is kept in memory (%d pieces)" % cache.size())
	var count: int = cache.size()
	root.get_node("SaveGame").save_game()
	cache.close()
	cache.open(gen.built_seed, load("res://src/sim/worldgen.gd").BUILDER, gen.world.islands)
	check(cache.size() == count and cache.fetch(cache.Kind.CHUNK, key_here.x, key_here.y) == kept, "saving writes it to disk and it reads back the same (%d of %d pieces)" % [cache.size(), count])
