extends RefCounted
## Trees, bushes and grass clumps made in code (art pass, 2026-12-14; developer: "trees so much better, leaves that move
## with the wind"). A plant = bark tubes (trunk, branches; real bark, bark.gdshader) + leaf cards (photo cut-outs baked
## by tools/props/branches.py from scanned trees, and tools/art_bake.gd; leaves.gdshader). Shapes by kind: broad (oaks, beeches: a trunk, a forked crown of leafy
## twigs), conifer (whorls of needle sprigs), palm (a curved ringed trunk, drooping fronds), umbrella (acacia: a flat
## crown), bush, clump (grass, reeds), cactus. VARIANTS shapes per kind, each always the same (seeded by kind + number).
## Vertex colour for the wind (wind.gdshaderinc): R = how far out on the branches, G = phase, B = 1 on leaves.

const VARIANTS := 3
const NEEDLE_ROWS := [Rect2(0.0, 0.0, 1.0, 0.333), Rect2(0.0, 0.333, 1.0, 0.333), Rect2(0.0, 0.666, 1.0, 0.333)]  ## tools/props/branches.py

## kind -> how it is built. h = height (m), r = trunk radius, bark = surface layer (tools/art_bake.gd SURFACE),
## leaves = picture, tint = leaf colour, dry = how far toward dry_tint, card = leaf card size (m).
## (2026-12-16 gallery pass, tests/probe_gallery.gd: more fronds, wider acacia crowns, fuller grass clumps.)
const SPECS := {
	"round": {"shape": "broad", "h": 11.0, "r": 0.32, "branches": 8, "card": 2.5, "bark": 9, "leaves": "leaves_broad", "tint": Color(1.25, 1.3, 1.1), "dry": 0.0, "dry_tint": Color(0.8, 0.6, 0.25)},
	"autumn": {"shape": "broad", "h": 11.0, "r": 0.32, "branches": 8, "card": 2.3, "bark": 9, "leaves": "leaves_broad", "tint": Color(1.2, 1.2, 1.1), "dry": 0.72, "dry_tint": Color(1.08, 0.66, 0.36)},
	"blossom": {"shape": "broad", "h": 7.0, "r": 0.24, "branches": 7, "card": 1.9, "bark": 10, "leaves": "leaves_small", "tint": Color(1, 1, 1), "dry": 0.85, "dry_tint": Color(1.7, 1.25, 1.3)},
	"jungle": {"shape": "broad", "h": 21.0, "r": 0.55, "branches": 10, "card": 3.4, "bark": 10, "leaves": "leaves_broad", "tint": Color(0.92, 1.1, 0.85), "dry": 0.0, "dry_tint": Color(0.8, 0.6, 0.25)},
	"dead": {"shape": "broad", "h": 8.0, "r": 0.26, "branches": 7, "card": 0.0, "bark": 10, "leaves": "", "tint": Color(1, 1, 1), "dry": 0.0, "dry_tint": Color(1, 1, 1)},
	"acacia": {"shape": "umbrella", "h": 8.0, "r": 0.24, "branches": 8, "card": 2.0, "bark": 10, "leaves": "leaves_small", "tint": Color(0.95, 0.95, 0.8), "dry": 0.25, "dry_tint": Color(0.8, 0.7, 0.3)},
	"pine": {"shape": "conifer", "h": 16.0, "r": 0.28, "branches": 11, "card": 1.6, "bark": 9, "leaves": "leaves_needle", "tint": Color(0.82, 0.9, 0.84), "dry": 0.0, "dry_tint": Color(1, 1, 1)},
	"snowpine": {"shape": "conifer", "h": 14.0, "r": 0.26, "branches": 10, "card": 1.5, "bark": 9, "leaves": "leaves_needle", "tint": Color(0.74, 0.84, 0.82), "dry": 0.0, "dry_tint": Color(1, 1, 1)},
	"palm": {"shape": "palm", "h": 10.0, "r": 0.22, "branches": 18, "card": 1.9, "bark": 10, "leaves": "frond", "tint": Color(1.05, 1.0, 0.85), "dry": 0.12, "dry_tint": Color(0.9, 0.78, 0.45)},
	"cactus": {"shape": "cactus", "h": 4.2, "r": 0.23, "branches": 3, "card": 0.0, "bark": 0, "leaves": "", "tint": Color(0.38, 0.47, 0.27), "dry": 0.0, "dry_tint": Color(1, 1, 1)},
	"bush": {"shape": "bush", "h": 1.5, "r": 0.0, "branches": 22, "card": 1.25, "bark": 9, "leaves": "leaves_small", "tint": Color(0.92, 1.0, 0.85), "dry": 0.0, "dry_tint": Color(0.8, 0.6, 0.25)},
	"drybush": {"shape": "bush", "h": 1.0, "r": 0.0, "branches": 16, "card": 0.95, "bark": 9, "leaves": "leaves_small", "tint": Color(1, 1, 1), "dry": 0.75, "dry_tint": Color(0.75, 0.62, 0.3)},
	"grass": {"shape": "clump", "h": 0.75, "r": 0.0, "branches": 4, "card": 1.0, "bark": 9, "leaves": "tufts", "cells": [2, 3, 5, 7], "tint": Color(0.8, 0.92, 0.7), "dry": 0.0, "dry_tint": Color(0.85, 0.75, 0.4)},
	"flowers": {"shape": "clump", "h": 0.55, "r": 0.0, "branches": 4, "card": 0.55, "bark": 9, "leaves": "wildflowers", "cells": [0, 1, 2, 3, 4, 5], "tint": Color(1.1, 1.1, 1.05), "dry": 0.0, "dry_tint": Color(0.85, 0.75, 0.4)},
	"reeds": {"shape": "clump", "h": 1.8, "r": 0.0, "branches": 8, "card": 0.8, "bark": 9, "leaves": "blades", "tint": Color(0.9, 0.95, 0.6), "dry": 0.35, "dry_tint": Color(0.85, 0.75, 0.4)},
}

static var _meshes := {}
static var _bark_mats := {}
static var _leaf_mats := {}


static func has(kind: String) -> bool:
	return SPECS.has(kind)


## Every plant there is, grown behind the loading screen (a third of a second in all; one by one they were hiccups at sea).
static func warm() -> void:
	for kind: String in SPECS:
		for v in VARIANTS:
			for lod in 2:
				mesh(kind, v, lod)


## Variant `v` of `kind`: surface 0 bark (if any), then leaves (if any), materials set.
## lod 1 = the far copy (art pass speed-up, 2026-12-14): the same tree (same random draws) with every other leaf card
## (1.35x bigger, so the crown keeps its size), trunks with fewer sides, no thin twigs, shorter fronds.
static func mesh(kind: String, v: int, lod := 0) -> ArrayMesh:
	var key := kind + str(v) + ("" if lod == 0 else "_lod%d" % lod)
	if _meshes.has(key):
		return _meshes[key]
	var spec: Dictionary = SPECS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, v, "tree"])
	var b := Builder.new()
	b.lite = lod > 0
	match String(spec.shape):
		"broad":
			_broad(b, spec, rng)
		"umbrella":
			_umbrella(b, spec, rng)
		"conifer":
			_conifer(b, spec, rng)
		"palm":
			_palm(b, spec, rng)
		"cactus":
			_cactus(b, spec, rng)
		"bush":
			_bush(b, spec, rng)
		"clump":
			_clump(b, spec, rng)
	b.finish_normals()
	var m := ArrayMesh.new()
	if b.bark_count > 0:
		b.bark.generate_normals()
		b.bark.generate_tangents()
		b.bark.commit(m)
		m.surface_set_material(m.get_surface_count() - 1, _bark_mat(kind))
	if b.leaf_count > 0:
		b.leaf.commit(m)
		m.surface_set_material(m.get_surface_count() - 1, _leaf_mat(kind))
	_meshes[key] = m
	return m


static func _bark_mat(kind: String) -> ShaderMaterial:
	if not _bark_mats.has(kind):
		var spec: Dictionary = SPECS[kind]
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/bark.gdshader")
		m.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/surface_albedo.webp"))
		m.set_shader_parameter("nrao_tex", load("res://assets/textures/baked/surface_nrao.webp"))
		m.set_shader_parameter("layer", float(spec.bark))
		m.set_shader_parameter("height_scale", float(spec.h))
		m.set_shader_parameter("span", 1.0 if spec.shape != "cactus" else 2.0)
		m.set_shader_parameter("tint", spec.tint if spec.shape == "cactus" else (Color(0.8, 0.78, 0.74) if kind == "dead" else Color(1, 1, 1)))
		m.set_shader_parameter("moss", 0.0 if spec.shape in ["cactus", "palm"] or kind == "dead" else 0.45)
		_bark_mats[kind] = m
	return _bark_mats[kind]


static func _leaf_mat(kind: String) -> ShaderMaterial:
	if not _leaf_mats.has(kind):
		var spec: Dictionary = SPECS[kind]
		var m := ShaderMaterial.new()
		m.shader = preload("res://src/view/leaves.gdshader")
		m.set_shader_parameter("leaf_tex", load("res://assets/textures/baked/" + String(spec.leaves) + ".png"))
		m.set_shader_parameter("tint", spec.tint)
		m.set_shader_parameter("dry_tint", spec.dry_tint)
		m.set_shader_parameter("height_scale", float(spec.h))
		m.set_shader_parameter("translucency", 0.25 if spec.shape == "conifer" else 0.38)  # (2026-12-16: 0.65 lit the shade side like the sun side)
		_leaf_mats[kind] = m
	return _leaf_mats[kind]


## How dry/autumnal each kind always is (instance data g; the flora view adds a little per plant).
static func dryness(kind: String) -> float:
	return float(SPECS[kind].dry) if SPECS.has(kind) else 0.0


# ---------------------------------------------------------------------------------------------- shapes


static func _broad(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.9, 1.1)
	var r: float = spec.r
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * h * 0.04
	var trunk: Array[Vector3] = []
	for k in 7:
		var t := float(k) / 6.0
		trunk.append(Vector3(0, t * h * 0.82, 0) + lean * t * t + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.08 * t * h * 0.1)
	b.tube(trunk, r * 1.25, r * 0.3, 10, 0.0, 0.05, rng.randf())  # (2026-12-16: 8 sides read as a post up close)
	var leaves: bool = float(spec.card) > 0.0
	var n: int = spec.branches
	for i in n:
		var t := lerpf(0.38, 0.92, float(i) / float(n - 1)) + rng.randf_range(-0.04, 0.04)
		var start := _along(trunk, t * 0.98)
		var yaw := float(i) * 2.399 + rng.randf_range(-0.4, 0.4)
		var up := lerpf(0.25, 0.85, t) + rng.randf_range(-0.1, 0.1)
		var dir := Vector3(cos(yaw), up, sin(yaw)).normalized()
		var length := h * lerpf(0.42, 0.22, t) * rng.randf_range(0.85, 1.15)
		var pts := _bough(start, dir, length, rng, -0.12)
		b.tube(pts, r * lerpf(0.55, 0.3, t), 0.03, 6, 0.15, 0.7, rng.randf())
		for s in 4:  # twigs off the bough (2026-12-16: 3, with 3+4 cards, left the crowns see-through)
			var st := rng.randf_range(0.35, 0.85)
			var p0 := _along(pts, st)
			var d2 := (dir + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.1, 0.6), rng.randf_range(-0.8, 0.8))).normalized()
			var tw := _bough(p0, d2, length * 0.45, rng, -0.05)
			b.tube(tw, r * 0.12, 0.015, 4, 0.5, 0.95, rng.randf())
			if leaves:
				_leafy(b, tw, spec, rng, 4)
		if leaves:
			_leafy(b, pts, spec, rng, 6)
	if leaves:  # the top
		var top := trunk[trunk.size() - 1]
		for k in 5:
			var d := Vector3(rng.randf_range(-0.6, 0.6), 1.0, rng.randf_range(-0.6, 0.6)).normalized()
			b.card(top + d * 0.4, d, float(spec.card) * rng.randf_range(0.9, 1.2), rng, 0.85, Rect2(0, 0, 1, 1))
	b.crown_from_cards()


## Leaf clusters along `pts` (from 30% of the way out), `count` of them, pointing outward.
static func _leafy(b: Builder, pts: Array[Vector3], spec: Dictionary, rng: RandomNumberGenerator, count: int) -> void:
	for k in count:
		var t := lerpf(0.3, 1.0, float(k) / float(maxi(count - 1, 1)))
		var p := _along(pts, t)
		var d := (_dir_at(pts, t) + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 0.7), rng.randf_range(-0.7, 0.7))).normalized()
		b.card(p, d, float(spec.card) * rng.randf_range(0.75, 1.15), rng, lerpf(0.6, 1.0, t), Rect2(0, 0, 1, 1))


static func _umbrella(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.9, 1.1)
	var r: float = spec.r
	var trunk: Array[Vector3] = [Vector3.ZERO, Vector3(0.1, h * 0.25, 0), Vector3(0.25, h * 0.45, 0.1)]
	b.tube(trunk, r * 1.2, r * 0.7, 7, 0.0, 0.05, rng.randf())
	var top := trunk[2]
	for i in int(spec.branches):
		var yaw := float(i) * TAU / float(spec.branches) + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(yaw), 0.9, sin(yaw)).normalized()
		var pts := _bough(top, dir, h * 0.55, rng, -0.35)
		b.tube(pts, r * 0.55, 0.04, 5, 0.2, 0.7, rng.randf())
		var tip := pts[pts.size() - 1]
		for k in 14:  # a flat layer of leaves on top (2026-12-16: 7 made a shrub, not the wide flat crown of an acacia)
			var p := tip + Vector3(rng.randf_range(-2.1, 2.1), rng.randf_range(-0.2, 0.3), rng.randf_range(-2.1, 2.1))
			var d := Vector3(rng.randf_range(-1, 1), 0.25, rng.randf_range(-1, 1)).normalized()
			b.card(p - d * 0.6, d, float(spec.card) * rng.randf_range(0.8, 1.2), rng, 0.9, Rect2(0, 0, 1, 1), true)
	b.crown_from_cards()


static func _conifer(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.88, 1.12)
	var r: float = spec.r
	var trunk: Array[Vector3] = [Vector3.ZERO, Vector3(0, h * 0.5, 0), Vector3(0, h, 0)]
	b.tube(trunk, r * 1.2, 0.03, 7, 0.0, 0.1, rng.randf())
	var whorls: int = spec.branches
	for w in whorls:
		var t := lerpf(0.14, 0.96, float(w) / float(whorls - 1))
		var reach := pow(1.0 - t, 0.85) * h * 0.3 + 0.35
		var count := 6 if t < 0.8 else 4
		for i in count:
			var yaw := float(i) * TAU / float(count) + float(w) * 0.9 + rng.randf_range(-0.25, 0.25)
			var droop := lerpf(-0.35, 0.15, t)
			var dir := Vector3(cos(yaw), droop, sin(yaw)).normalized()
			var start := Vector3(0, t * h, 0)
			var pts := _bough(start, dir, reach, rng, -0.1)
			if t < 0.75:
				b.tube(pts, r * 0.22 * (1.0 - t), 0.012, 4, 0.3, 0.9, rng.randf())
			var sprigs := maxi(2, ceili(reach / 0.8))  # short sprigs in the photo's own shape (about 2:1), every ~0.8 m out
			for k in sprigs:
				var at := float(k) / float(sprigs)
				var p := _along(pts, at)
				var len := clampf(reach * 0.62, 1.0, 2.0) * rng.randf_range(0.85, 1.15)
				var row: Rect2 = NEEDLE_ROWS[rng.randi() % 3]
				var wid := len * 0.62
				var d2 := (dir + Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.15, 0.1), rng.randf_range(-0.25, 0.25))).normalized()
				b.sprig(p, d2, len, wid, rng, lerpf(0.5, 1.0, at), row, 0.0)
				b.sprig(p, d2, len, wid, rng, lerpf(0.5, 1.0, at), row, PI * 0.34)
				b.sprig(p, d2, len, wid, rng, lerpf(0.5, 1.0, at), row, PI * 0.67)  # three crossed planes: full from any side
	for k in 3:  # the leader
		b.sprig(Vector3(0, h * 0.94, 0), Vector3(rng.randf_range(-0.1, 0.1), 1, rng.randf_range(-0.1, 0.1)).normalized(), 1.4, 0.5, rng, 1.0, NEEDLE_ROWS[0], float(k) * 1.05)
	b.crown_axis(h)


static func _palm(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.85, 1.2)
	var r: float = spec.r
	var yaw := rng.randf() * TAU
	var lean := Vector3(cos(yaw), 0, sin(yaw)) * h * rng.randf_range(0.08, 0.22)
	var trunk: Array[Vector3] = []
	for k in 10:
		var t := float(k) / 9.0
		trunk.append(Vector3(0, t * h, 0) + lean * t * t)
	b.tube(trunk, r * 1.35, r * 0.8, 9, 0.0, 0.12, rng.randf(), 0.45)  # ringed (the old frond scars)
	var top := trunk[trunk.size() - 1]
	var n: int = spec.branches
	for i in n:
		var fy := float(i) * 2.399 + rng.randf_range(-0.2, 0.2)
		var rise := rng.randf_range(0.15, 0.9) if i < n - 3 else rng.randf_range(1.2, 1.8)  # the last ones young, still upright
		b.frond(top, fy, rise, h * rng.randf_range(0.38, 0.5), float(spec.card), rng)
	b.crown_from_cards()


static func _cactus(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.8, 1.25)
	var r: float = spec.r
	# (2026-12-16) ribbed, as a saguaro is (it was a smooth 10-sided pipe), and rounder at the top
	b.tube([Vector3.ZERO, Vector3(0, h * 0.25, 0), Vector3(0, h * 0.5, 0), Vector3(0, h * 0.75, 0), Vector3(0, h * 0.93, 0), Vector3(0, h, 0)] as Array[Vector3], r, r * 0.82, 36, 0.0, 0.03, rng.randf(), 0.0, true, 12)
	for a in rng.randi_range(1, int(spec.branches)):
		var y := h * rng.randf_range(0.3, 0.55)
		var yaw := rng.randf() * TAU
		var out := Vector3(cos(yaw), 0, sin(yaw))
		var elbow := Vector3(0, y, 0) + out * r * 2.7
		var tall := h * rng.randf_range(0.2, 0.42)
		var arm: Array[Vector3] = [Vector3(0, y - 0.06, 0), Vector3(0, y - 0.02, 0) + out * r * 1.5, elbow - out * r * 0.35 + Vector3(0, r * 0.35, 0), elbow + Vector3(0, r * 1.1, 0), elbow + Vector3(0, tall * 0.6, 0), elbow + Vector3(0, tall, 0)]
		b.tube(arm, r * 0.64, r * 0.56, 27, 0.1, 0.1, rng.randf(), 0.0, true, 9)


static func _bush(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.8, 1.2)
	for i in int(spec.branches):
		var yaw := float(i) * 2.399
		var up := rng.randf_range(0.15, 1.0)
		var d := Vector3(cos(yaw) * (1.0 - up * 0.6), up, sin(yaw) * (1.0 - up * 0.6)).normalized()
		var p := Vector3(0, h * 0.25, 0) + d * h * rng.randf_range(0.05, 0.3)
		b.card(p, d, float(spec.card) * rng.randf_range(0.8, 1.2), rng, 0.6 + up * 0.4, Rect2(0, 0, 1, 1))
	b.crown_from_cards()


static func _clump(b: Builder, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var h: float = float(spec.h) * rng.randf_range(0.8, 1.2)
	for i in int(spec.branches):
		var yaw := float(i) * PI / float(spec.branches) + rng.randf_range(-0.2, 0.2)
		var foot := Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
		if spec.has("cells"):  # a photograph of a whole clump (4 x 2 to a sheet: tools/props/branches.py)
			var cell: int = spec.cells[rng.randi() % spec.cells.size()]
			var side := Vector3(cos(yaw), 0, sin(yaw)) * float(spec.card) / 2.0
			var out := Vector3(sin(yaw), 0, -cos(yaw))
			var u := Vector2(0.25 * (cell % 4) + 0.002, 0.25 * (cell % 4) + 0.248)
			var v := Vector2(0.5 * (cell / 4) + 0.498, 0.5 * (cell / 4) + 0.002)
			var up := Vector3.UP * h + out * h * 0.1
			b._quad_uv(foot - side, foot + side, foot + side + up, foot - side + up, [Vector2(u.x, v.x), Vector2(u.y, v.x), Vector2(u.y, v.y), Vector2(u.x, v.y)], 0.8, fposmod(yaw * 3.7 + foot.x, 1.0), true)
		else:
			b.blade_card(foot, yaw, float(spec.card), h, rng.randf_range(-0.15, 0.15))
	b.crown_axis(h * 4.0)


# ---------------------------------------------------------------------------------------------- helpers


## A curving branch from `start` along `dir`: 4 points, bending up (light) or down (`sag` < 0) as it goes.
static func _bough(start: Vector3, dir: Vector3, length: float, rng: RandomNumberGenerator, sag: float) -> Array[Vector3]:
	var pts: Array[Vector3] = [start]
	var d := dir
	var p := start
	for k in 3:
		d = (d + Vector3(rng.randf_range(-0.2, 0.2), sag + rng.randf_range(-0.05, 0.12), rng.randf_range(-0.2, 0.2))).normalized()
		p += d * length / 3.0
		pts.append(p)
	return pts


static func _along(pts: Array[Vector3], t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * float(pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - float(i))


static func _dir_at(pts: Array[Vector3], t: float) -> Vector3:
	var f := clampf(t, 0.0, 1.0) * float(pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return (pts[i + 1] - pts[i]).normalized()


## Collects the two surfaces of a plant.
class Builder:
	var bark := SurfaceTool.new()
	var leaf := SurfaceTool.new()
	var bark_count := 0
	var lite := false  ## the far copy
	var _cards := 0
	var leaf_count := 0
	var _leaf_verts: Array[Vector3] = []
	var _leaf_cols: Array[Color] = []
	var _leaf_uvs: Array[Vector2] = []
	var _centre_mode := 0  # 0 = round crown from the cards, 1 = round the trunk's axis
	var _axis_h := 1.0

	func _init() -> void:
		bark.begin(Mesh.PRIMITIVE_TRIANGLES)
		leaf.begin(Mesh.PRIMITIVE_TRIANGLES)

	## A tapering tube through `pts` (radius r0 -> r1), `sides` round, wind weight w0 -> w1 along it.
	## ring: bulges every ~0.5 m (palms). cap: a rounded top (cacti).
	func tube(pts: Array[Vector3], r0: float, r1: float, sides: int, w0: float, w1: float, phase: float, ring := 0.0, cap := false, rib := 0) -> void:  ## rib: ridges round it (a cactus)
		if lite:
			if r0 < 0.06:
				return  # thin twigs: nobody sees them from 70 m
			sides = maxi(3, sides / 2)
		var along := 0.0
		var base := bark_count
		var side_ref := Vector3.RIGHT
		for k in pts.size():
			var d: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
			if absf(d.dot(side_ref)) > 0.9:
				side_ref = Vector3.FORWARD
			var sx := d.cross(side_ref).normalized()
			var sy := d.cross(sx).normalized()
			var t := float(k) / float(pts.size() - 1)
			if k > 0:
				along += pts[k].distance_to(pts[k - 1])
			var rad := lerpf(r0, r1, t)
			if ring > 0.0:
				rad *= 1.0 + 0.08 * sin(along / ring * TAU)
			for s in sides + 1:
				var a := float(s) / float(sides) * TAU
				var out := sx * cos(a) + sy * sin(a)
				bark.set_color(Color(lerpf(w0, w1, t), phase, 0.0))
				bark.set_uv(Vector2(float(s) / float(sides) * TAU * maxf(r0, 0.05), along))
				bark.add_vertex(pts[k] + out * rad * (1.0 + (0.2 * pow(absf(cos(a * rib * 0.5)), 3.0) - 0.1 if rib > 0 else 0.0)))
				bark_count += 1
		for k in pts.size() - 1:
			for s in sides:
				var a := base + k * (sides + 1) + s
				var c := a + sides + 1
				bark.add_index(a)  # (clockwise seen from outside: Godot's front)
				bark.add_index(c)
				bark.add_index(a + 1)
				bark.add_index(a + 1)
				bark.add_index(c)
				bark.add_index(c + 1)
		if cap and not lite:  # rounded, not cut off: three rings closing over the end
			var end: Vector3 = pts[pts.size() - 1]
			var ed: Vector3 = (end - pts[pts.size() - 2]).normalized()
			var ex := ed.cross(side_ref).normalized()
			var ey := ed.cross(ex).normalized()
			for j in 3:
				var lean := deg_to_rad(24.0 * (j + 1))
				var from := base + (pts.size() - 1 + j) * (sides + 1)
				for s in sides + 1:
					var a := float(s) / float(sides) * TAU
					bark.set_color(Color(w1, phase, 0.0))
					bark.set_uv(Vector2(float(s) / float(sides) * TAU * maxf(r0, 0.05), along + r1 * sin(lean)))
					bark.add_vertex(end + ed * r1 * 0.9 * sin(lean) + (ex * cos(a) + ey * sin(a)) * r1 * cos(lean) * (1.0 + (0.2 * pow(absf(cos(a * rib * 0.5)), 3.0) - 0.1 if rib > 0 else 0.0) * cos(lean)))
					bark_count += 1
				for s in sides:
					for q: int in [from + s, from + s + sides + 1, from + s + 1, from + s + 1, from + s + sides + 1, from + s + sides + 2]:
						bark.add_index(q)
			var top_i := bark_count
			bark.set_color(Color(w1, phase, 0.0))
			bark.set_uv(Vector2(0, along + r1))
			bark.add_vertex(end + ed * r1 * 0.92)
			bark_count += 1
			var rim := base + (pts.size() + 2) * (sides + 1)
			for s in sides:
				for q: int in [rim + s, top_i, rim + s + 1]:
					bark.add_index(q)
		elif cap:
			var tip: Vector3 = pts[pts.size() - 1] + (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized() * r1 * 0.8
			bark.set_color(Color(w1, phase, 0.0))
			bark.set_uv(Vector2(0, along + r1))
			bark.add_vertex(tip)
			var t_i := bark_count
			bark_count += 1
			var last := base + (pts.size() - 1) * (sides + 1)
			for s in sides:
				bark.add_index(last + s)
				bark.add_index(t_i)
				bark.add_index(last + s + 1)

	## A leaf card: its base at `p`, reaching along `d` (`size` m long and wide), turned at random about `d`.
	func card(p: Vector3, d: Vector3, size: float, rng: RandomNumberGenerator, w: float, uv: Rect2, flat := false) -> void:
		var roll := rng.randf() * TAU
		var ph := rng.randf()
		_cards += 1
		if lite:
			if _cards % 2 == 0:
				return
			size *= 1.35
		var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		side = side.rotated(d, roll) if not flat else Vector3(d.z, 0, -d.x).normalized()
		if uv.size.x > 0.99:  # one of the four branches in the picture (picked without a random draw: the trees keep their shapes)
			var q := (_cards * 7 + int(ph * 4.0)) % 4
			uv = Rect2(0.5 * (q % 2), 0.5 * (q / 2), 0.5, 0.5)
		_quad(p - side * size * 0.5, p + side * size * 0.5, p + side * size * 0.5 + d * size, p - side * size * 0.5 + d * size, uv, w, ph)

	## A conifer sprig (texture: base on the right, pointing left): from `p` along `d`, `length` long, `width` wide.
	func sprig(p: Vector3, d: Vector3, length: float, width: float, rng: RandomNumberGenerator, w: float, row: Rect2, roll: float) -> void:
		var ph := rng.randf()
		_cards += 1
		if lite:
			if _cards % 2 == 0:
				return
			width *= 1.35
		var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized().rotated(d, roll)
		var a := p - side * width * 0.5
		var b2 := p + side * width * 0.5
		# u runs right -> left along the sprig, so the base (right edge) sits at p. Two pieces: the outer half droops
		# (a real branch tip hangs under its own weight; a straight card read as a flat paddle).
		var um := (row.position.x + row.end.x) * 0.5
		var tip := (d + Vector3(0, -0.55, 0)).normalized()
		var ma := a + d * length * 0.5
		var mb := b2 + d * length * 0.5
		_quad_uv(a, b2, mb, ma, [Vector2(row.end.x, row.position.y), Vector2(row.end.x, row.end.y), Vector2(um, row.end.y), Vector2(um, row.position.y)], w * 0.8, ph)
		_quad_uv(ma, mb, mb + tip * length * 0.5, ma + tip * length * 0.5, [Vector2(um, row.position.y), Vector2(um, row.end.y), Vector2(row.position.x, row.end.y), Vector2(row.position.x, row.position.y)], w, ph)

	## A drooping palm frond from `top`, toward `yaw`, starting `rise` radians above level, `length` long.
	func frond(top: Vector3, yaw: float, rise: float, length: float, width: float, rng: RandomNumberGenerator) -> void:
		var out := Vector3(cos(yaw), 0, sin(yaw))
		var side := Vector3(-out.z, 0, out.x)
		var segs := 4 if lite else 7
		var p := top
		var ang := rise
		var phase := rng.randf()
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for k in segs + 1:
			var t := float(k) / float(segs)
			var wd := width * (0.35 + 0.65 * sin(PI * clampf(t * 0.95 + 0.05, 0.0, 1.0)))
			var tilt := side * wd + Vector3(0, -0.12 * wd, 0)  # the two halves fold down a little: a V
			var l := p - tilt
			var r := p + tilt
			if k > 0:
				var u0 := float(k - 1) / float(segs)
				_quad_uv(prev_l, prev_r, r, l, [Vector2(u0, 1.0), Vector2(u0, 0.0), Vector2(t, 0.0), Vector2(t, 1.0)], lerpf(0.4, 1.0, t), phase)
			prev_l = l
			prev_r = r
			p += (out * cos(ang) + Vector3(0, sin(ang), 0)) * length / float(segs)
			ang -= 0.32 * 7.0 / float(segs)  # it arcs over and hangs (the same arc in the far copy)

	## A crossed pair of grass-blade cards (the blade picture is a row of blades): `w` wide, `h` tall, leaning `bend`.
	func blade_card(p: Vector3, yaw: float, w: float, h: float, bend: float) -> void:
		var side := Vector3(cos(yaw), 0, sin(yaw)) * w * 0.5
		var lean := Vector3(-sin(yaw), 0, cos(yaw)) * bend
		_quad_uv(p - side, p + side, p + side + Vector3(0, h, 0) + lean, p - side + Vector3(0, h, 0) + lean, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], 0.8, fposmod(yaw * 3.7 + p.x, 1.0), true)

	func _quad(a: Vector3, b2: Vector3, c: Vector3, d: Vector3, uv: Rect2, w: float, phase: float) -> void:
		_quad_uv(a, b2, c, d, [Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), Vector2(uv.position.x, uv.position.y)], w, phase)

	func _quad_uv(a: Vector3, b2: Vector3, c: Vector3, d: Vector3, uvs: Array, w: float, phase: float, grass := false) -> void:
		for i in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = [a, b2, c, d][i]
			var tip := 1.0 if i in [2, 3] else 0.0
			_leaf_verts.append(v)
			_leaf_cols.append(Color(w * (tip if grass else 1.0), phase, 1.0 if not grass else tip))
			_leaf_uvs.append(uvs[i])
		leaf_count += 6

	func crown_from_cards() -> void:
		_centre_mode = 0

	func crown_axis(h: float) -> void:
		_centre_mode = 1
		_axis_h = h

	## Leaf normals point out of the whole crown (soft, tree-shaped light), then the leaf surface is written.
	func finish_normals() -> void:
		if leaf_count == 0:
			return
		var centre := Vector3.ZERO
		for v in _leaf_verts:
			centre += v
		centre /= float(_leaf_verts.size())
		var lo := INF
		for v in _leaf_verts:
			lo = minf(lo, v.y)
		for i in _leaf_verts.size():
			var v := _leaf_verts[i]
			var n: Vector3
			if _centre_mode == 1:
				n = Vector3(v.x, 0.4 + (v.y - lo) / _axis_h, v.z)
			else:
				n = v - centre + Vector3(0, 0.3 * absf(v.y - centre.y) + 0.2, 0)
			leaf.set_normal(n.normalized() if n.length() > 0.001 else Vector3.UP)
			leaf.set_color(_leaf_cols[i])
			leaf.set_uv(_leaf_uvs[i])
			leaf.add_vertex(v)
