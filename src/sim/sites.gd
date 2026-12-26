extends RefCounted
## Marine bases, fortresses, the Marine HQ and shipyards (ADR-005), from the seed. Pure: given the islands, which of
## them hold a base / a fortress / the HQ (the order decides: captains' and vice-admirals' islands, the government's
## island) and the bare terrain, it finds each a spot on the coast away from the towns, flattens it (`island.pads`,
## read by terrain.gd) and returns the props that build it (island_builder.gd). Base kinds: 8, fortress kinds: 3,
## the HQ always the same. Every island also gets `sites` = [{kind, type, pos, dir, y, radius, pier}] so ships know
## where to moor. No random draws: kinds and spots come from hashes, so the world stays the same.

const WorldGen := preload("res://src/sim/worldgen.gd")
const WHITE := "#e6e1d6"
const STONE := "#9a958a"
const BLUE := "#2f5fa8"
const WOOD := "#7a5230"


## Adds `sites` + `pads` to the islands; returns the props. order_sites = {bases: [i], fortresses: [i], hq: i}.
static func make(seed: int, islands: Array, order_sites: Dictionary, cfg: Dictionary, ground: RefCounted) -> Array:
	var props: Array = []
	var radius: Dictionary = cfg.sites.radius
	for i in islands.size():
		var isl: Dictionary = islands[i]
		isl.sites = []
		isl.pads = []
		var want: Array = []
		if i == int(order_sites.get("hq", -1)):
			want.append(["hq", cfg.sites.hq])
		if i in order_sites.get("fortresses", []):
			var kinds: Array = cfg.sites.fortresses
			want.append(["fortress", kinds[posmod(hash([seed, i, "fort"]), kinds.size())]])
		if i in order_sites.get("bases", []):
			var kinds: Array = cfg.sites.bases
			var small := float(isl.radius) < 700.0  # an islet keeps a watch post or a battery: no room for a star fort
			var pick: String = ["watch_post", "battery", "harbour_post"][posmod(hash([seed, i, "base"]), 3)] if small else kinds[posmod(hash([seed, i, "base"]), kinds.size())]
			want.append(["base", pick])
		var town: Dictionary = isl.towns[0] if isl.has("towns") and not isl.towns.is_empty() else {}
		if not town.is_empty() and int(town.get("houses", 0)) >= int(cfg.shipyard.min_houses) and isl.has("dock"):
			want.append(["shipyard", "shipyard"])
		for w: Array in want:
			var site := _spot(seed, isl, i, w[0], w[1], float(radius.get(w[1], 24)), ground)
			if site.is_empty():
				continue
			isl.sites.append(site)
			isl.pads.append({"pos": site.pos, "radius": site.radius, "height": site.y})
			props.append_array(build(site, "%s_%d_%d" % [w[1], i, isl.sites.size()]))
	return props


## A spot on the coast for a site of radius r: away from every settlement and every other site, on land that isn't a
## peak. Shipyards sit right on the shore beside the town's dock (their slipway runs into the sea).
static func _spot(seed: int, isl: Dictionary, i: int, kind: String, type: String, r: float, ground: RefCounted) -> Dictionary:
	var c := Vector2(isl.pos[0], isl.pos[1])
	var town := Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1]) if not isl.get("towns", []).is_empty() else c + Vector2(1, 0)
	var town_dir := (town - c).normalized() if town != c else Vector2(1, 0)
	var tries: Array = [0.35, -0.35, 0.5, -0.5, 0.7, -0.7, 0.25, -0.25, 0.9, -0.9] if kind == "shipyard" else [1.6, -1.6, 2.4, -2.4, PI, 1.1, -1.1, 2.0, -2.0, 0.8, -0.8]
	var turn := 1.0 if posmod(hash([seed, i, kind]), 2) == 0 else -1.0
	for a: float in tries:
		var dir := town_dir.rotated(a * turn)
		var coast: Vector2 = WorldGen._coast(ground, c, dir, float(isl.radius))
		var at: Vector2 = coast - dir * (r * (0.35 if kind == "shipyard" else 1.0) + (2.0 if kind == "shipyard" else 8.0))
		if not _free(isl, at, r, kind) or (kind != "shipyard" and _wet(ground, at, r)):
			continue
		var h: float = ground.height(at.x, at.y)
		if kind != "shipyard" and (h < 0.5 or h > 45.0):
			continue
		var y := maxf(h, 2.0) if kind != "shipyard" else 1.2
		return {"kind": kind, "type": type, "pos": [at.x, at.y], "dir": [dir.x, dir.y], "y": y, "radius": r, "island": i,
			"pier": [at.x + dir.x * (r + 30.0), at.y + dir.y * (r + 30.0)]}
	return {}


## A river or a lake anywhere on the spot (its buildings would stand in the water).
static func _wet(ground: RefCounted, at: Vector2, r: float) -> bool:
	for k in 17:
		var p := at if k == 16 else at + Vector2.from_angle(TAU * k / 16.0) * r * (1.0 if k % 2 == 0 else 0.55)
		if ground.water_at(p.x, p.y) > -0.39:
			return true
	return false


static func _free(isl: Dictionary, at: Vector2, r: float, kind: String) -> bool:
	for t: Dictionary in isl.get("towns", []):
		var gap := float(t.radius) * (1.05 if kind == "shipyard" else 1.6) + r + 6.0
		if at.distance_to(Vector2(t.pos[0], t.pos[1])) < gap:
			return false
	for s: Dictionary in isl.get("sites", []):
		if at.distance_to(Vector2(s.pos[0], s.pos[1])) < float(s.radius) + r + 15.0:
			return false
	if isl.has("dock") and kind == "shipyard" and at.distance_to(Vector2(isl.dock[0], isl.dock[1])) < r + 12.0:
		return false
	for w: Array in isl.get("wharves", []):
		if at.distance_to(Vector2(w[0], w[1])) < r + 14.0:
			return false
	return true


# ---------------------------------------------------------------- the buildings

## The props of one site, laid out in its own frame: +z toward the sea, x across.
static func build(site: Dictionary, tag: String) -> Array:
	var f := _Frame.new(Vector2(site.pos[0], site.pos[1]), Vector2(site.dir[0], site.dir[1]), float(site.y), tag)
	var r := float(site.radius)
	match String(site.type):
		"watch_post":
			f.tower(0, 0, 2.6, 10.0)
			f.house(-7, -4, 8, 4.2, 6, 1, "Guardhouse")
			f.wall(-12, 6, 12, 6, 2.2)
			f.flag(4, 4, 12.0)
		"harbour_post":
			f.house(0, -6, 14, 5.5, 8, 1, "Barracks")
			f.tower(-11, 8, 3.0, 9.0)
			f.tower(11, 8, 3.0, 9.0)
			f.wall(-8, 10, 8, 10, 2.0)
			f.pier(0, r, 34.0)
			f.flag(0, 4, 13.0)
		"barracks":
			f.house(-7, -2, 8, 5.0, 20, 1, "BarracksA", 90)
			f.house(7, -2, 8, 5.0, 20, 1, "BarracksB", -90)
			f.square(0, 0, 22, 3.2, 8.0)
			f.flag(0, 6, 13.0)
		"battery":
			f.wall(-14, 10, -5, 14, 1.6)
			f.wall(-5, 14, 5, 14, 1.6)
			f.wall(5, 14, 14, 10, 1.6)
			for k in 4:
				f.cannon(-9 + k * 6, 11)
			f.house(0, -8, 7, 3.5, 5, 1, "Magazine")
			f.flag(-12, -6, 11.0)
		"redoubt":
			f.square(0, 0, 21, 4.0, 9.0)
			for corner: Vector2 in [Vector2(-21, -21), Vector2(21, -21), Vector2(-21, 21), Vector2(21, 21)]:
				f.tower(corner.x, corner.y, 3.2, 9.0)
			f.house(0, -8, 16, 5.5, 8, 1, "Barracks")
			f.flag(0, 4, 13.0)
		"star_fort":
			var pts: Array = []
			for k in 10:
				var rr := 29.0 if k % 2 == 0 else 17.0
				pts.append(Vector2.from_angle(k * TAU / 10.0 + PI / 2.0) * rr)
			for k in 10:
				if k == 0:
					continue  # the gate faces the sea
				f.wall(pts[k].x, pts[k].y, pts[(k + 1) % 10].x, pts[(k + 1) % 10].y, 3.5)
			for k in range(0, 10, 2):
				f.tower(pts[k].x, pts[k].y, 3.0, 8.0)
			f.house(0, -4, 12, 7.0, 12, 2, "Keep")
			f.flag(0, 8, 15.0)
		"depot":
			for k in 3:
				f.house(-14 + k * 14, -6, 12, 6.0, 10, 1, "Store%d" % k)
			f.tower(14, 10, 1.0, 12.0)
			f.pier(-6, r, 30.0)
			f.flag(-14, 8, 11.0)
		"prison":
			f.square(0, 0, 22, 9.0, 10.0)
			f.house(0, -3, 18, 8.0, 12, 2, "CellBlock")
			f.tower(-22, 22, 3.4, 13.0)
			f.tower(22, 22, 3.4, 13.0)
			f.flag(0, 10, 16.0)
		"bastion":
			f.square(0, 0, 34, 6.0, 12.0)
			for corner: Vector2 in [Vector2(-34, -34), Vector2(34, -34), Vector2(-34, 34), Vector2(34, 34)]:
				f.tower(corner.x, corner.y, 6.0, 14.0)
			f.house(0, -10, 22, 11.0, 20, 3, "Keep")
			f.house(-20, 10, 8, 5.0, 18, 1, "BarracksA", 90)
			f.house(20, 10, 8, 5.0, 18, 1, "BarracksB", -90)
			for k in 5:
				f.cannon(-24 + k * 12, 31)
			f.pier(0, r, 40.0)
			f.flag(0, 14, 20.0)
		"sea_citadel":
			var ring: Array = []
			for k in 12:
				ring.append(Vector2.from_angle(k * TAU / 12.0 + PI / 2.0) * 34.0)
			for k in 12:
				if k == 0:
					continue
				f.wall(ring[k].x, ring[k].y, ring[(k + 1) % 12].x, ring[(k + 1) % 12].y, 6.0)
			for k in range(1, 12, 2):
				f.tower(ring[k].x, ring[k].y, 4.0, 12.0)
			f.tower(0, -6, 8.0, 22.0)
			f.house(-14, 8, 8, 5.0, 14, 1, "BarracksA", 90)
			f.house(14, 8, 8, 5.0, 14, 1, "BarracksB", -90)
			f.pier(0, r, 46.0)
			f.flag(0, -6, 30.0)
		"stronghold":
			f.square(0, 0, 38, 5.0, 12.0)
			f.square(0, -6, 20, 9.0, 8.0)
			for corner: Vector2 in [Vector2(-38, -38), Vector2(38, -38), Vector2(-38, 38), Vector2(38, 38)]:
				f.tower(corner.x, corner.y, 5.0, 12.0)
			f.house(0, -10, 18, 14.0, 16, 4, "Keep")
			f.house(-26, 14, 8, 5.0, 16, 1, "BarracksA", 90)
			f.house(26, 14, 8, 5.0, 16, 1, "BarracksB", -90)
			f.pier(0, r, 40.0)
			f.flag(0, -10, 24.0)
		"marine_hq":
			var ring2: Array = []
			for k in 16:
				ring2.append(Vector2.from_angle(k * TAU / 16.0 + PI / 2.0) * 68.0)
			for k in 16:
				if k == 0:
					continue
				f.wall(ring2[k].x, ring2[k].y, ring2[(k + 1) % 16].x, ring2[(k + 1) % 16].y, 7.0)
			for k in range(1, 16, 2):
				f.tower(ring2[k].x, ring2[k].y, 5.0, 14.0)
			f.tower(0, -20, 10.0, 40.0)
			f.house(0, 6, 40, 14.0, 22, 3, "GreatHall")
			for k in 4:
				f.house(-42 + k * 28, -44, 18, 6.0, 10, 2, "Barracks%d" % k)
			for k in 8:
				f.cannon(-35 + k * 10, 62)
			f.pier(-25, r, 70.0)
			f.pier(25, r, 70.0)
			f.flag(0, -20, 52.0)
			f.flag(-30, 40, 14.0)
			f.flag(30, 40, 14.0)
		"shipyard":
			f.out.append({"type": "shipyard", "name": "Shipyard_%s" % tag, "pos": [f.c.x, f.c.y], "y": f.y,
				"rot": rad_to_deg(atan2(f.fwd.x, f.fwd.y)), "length": 26.0, "island": site.island})
			f.house(-14, -6, 8, 6.0, 10, 1, "Shed", 90)
			f.out[-1].merge({"kind": "", "color": "#8a6b4a", "roof": "#6b4a34", "roof_style": "gable"}, true)  # (the shipwrights' own house: timber, not a barracks)
	for p: Dictionary in f.out:
		p.marine = site.kind != "shipyard"
		p.site = tag
	return f.out


## Lays props out in a site's own frame (+z = toward the sea).
class _Frame:
	var c: Vector2
	var fwd: Vector2
	var right: Vector2
	var y: float
	var tag: String
	var out: Array = []
	var n := 0

	func _init(center: Vector2, dir: Vector2, ground_y: float, t: String) -> void:
		c = center
		fwd = dir.normalized()
		right = Vector2(fwd.y, -fwd.x)
		y = ground_y
		tag = t

	func at(x: float, z: float) -> Vector2:
		return c + right * x + fwd * z

	func _name(what: String) -> String:
		n += 1
		return "Marine%s_%s_%d" % [what, tag, n]

	## A hollow building whose door faces `face` degrees from the sea side (0 = toward the sea).
	func house(x: float, z: float, w: float, h: float, d: float, floors: int, what: String, face: float = 0.0) -> void:
		var p := at(x, z)
		var dir := fwd.rotated(deg_to_rad(face))
		out.append({"type": "house", "name": _name(what), "pos": [p.x, p.y], "y": y, "size": [w, h, d], "rot": rad_to_deg(atan2(dir.x, dir.y)),
			"floors": floors, "kind": "marine", "color": WHITE, "roof": BLUE, "roof_style": "flat", "clutter": false})

	func tower(x: float, z: float, r: float, h: float) -> void:
		var p := at(x, z)
		out.append({"type": "tower", "name": _name("Tower"), "pos": [p.x, p.y], "y": y, "radius": r, "height": h, "color": STONE, "roof": BLUE})

	func wall(x1: float, z1: float, x2: float, z2: float, h: float) -> void:
		var a := at(x1, z1)
		var b := at(x2, z2)
		out.append({"type": "wall", "name": _name("Wall"), "from": [a.x, a.y], "to": [b.x, b.y], "y": y, "height": h, "thick": 1.2, "color": WHITE})

	## Four walls round (x, z), half-size s, a gate in the sea side `gate` metres wide.
	func square(x: float, z: float, s: float, h: float, gate: float) -> void:
		wall(x - s, z - s, x + s, z - s, h)
		wall(x - s, z - s, x - s, z + s, h)
		wall(x + s, z - s, x + s, z + s, h)
		wall(x - s, z + s, x - gate / 2.0, z + s, h)
		wall(x + gate / 2.0, z + s, x + s, z + s, h)

	func flag(x: float, z: float, h: float) -> void:
		var p := at(x, z)
		out.append({"type": "flag", "name": _name("Flag"), "pos": [p.x, p.y], "y": y, "height": h, "color": BLUE, "key": "faction:navy"})

	func cannon(x: float, z: float) -> void:
		var p := at(x, z)
		out.append({"type": "cannon", "name": _name("Cannon"), "pos": [p.x, p.y], "y": y, "rot": rad_to_deg(atan2(fwd.x, fwd.y))})

	## A pier from the site's edge straight out to sea (boats moor at it, like a town dock).
	func pier(x: float, from_z: float, length: float) -> void:
		var a := at(x, from_z - 6.0)
		var b := at(x, from_z + length)
		out.append({"type": "dock", "name": _name("Pier"), "from": [a.x, a.y], "to": [b.x, b.y], "width": 3.0})
