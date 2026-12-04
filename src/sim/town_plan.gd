extends RefCounted
## Town layouts (2026-12-04, developer: "the towns are all the same, a ring of houses round a square").
## A settlement gets a street PLAN, named streets, districts and houses of different sizes and storeys.
## Plans: radial (spokes + rings round a square), grid (blocks round a central square), lane (one main
## street with side lanes), cluster (winding lanes). Picked by size (number of houses) and the island's
## culture; house types by size too (big towns build townhouses and halls, hamlets huts and cottages).
## Pure + deterministic: the same rng state gives the same town. Config: data/worldgen.json "towns".


## center/radius/y: the settlement's flat ground. n: houses wanted. square: a town (market square in the
## middle) or a hamlet (none). look: the island's culture (data/worldgen.json "cultures").
## Returns {plan, houses, streets (path props), signs (sign props), districts, street_names, spots}.
static func make(rng: RandomNumberGenerator, cfg: Dictionary, look: Dictionary, center: Vector2, radius: float, y: float, n: int, square: bool, tag: String) -> Dictionary:
	var plan := _pick_plan(rng, cfg, look, n, square)
	var sq: float = float(cfg.square_radius) if square else 0.0
	var names := {"used": {}}
	var segs: Array = []  # {street, a, b, w}
	match plan:
		"radial":
			_radial(rng, cfg, names, segs, center, radius, sq)
		"grid":
			_grid(rng, cfg, names, segs, center, radius, sq)
		"lane":
			_lane(rng, cfg, names, segs, center, radius, sq)
		_:
			_cluster(rng, cfg, names, segs, center, radius, sq, n)
	var houses := _place(rng, cfg, look, plan, segs, center, radius, y, sq, n, tag)
	# Streets past the last house are left out (the town's flat ground is bigger than the town).
	var reach := 0.0
	for h: Dictionary in houses:
		reach = maxf(reach, center.distance_to(Vector2(h.pos[0], h.pos[1])))
	reach += 14.0
	var lived := {}  # streets nobody lives on are left out (the square's edge stays)
	for h: Dictionary in houses:
		lived[h.street] = true
	segs = segs.filter(func(s: Dictionary) -> bool: return (lived.has(s.street) or s.get("square", false)) and center.distance_to(Geometry2D.get_closest_point_to_segment(center, s.a, s.b)) < reach)
	for s: Dictionary in segs:  # and end a little past the last house (roads out of town fade into the grass)
		if s.a.distance_to(center) > reach:
			s.a = s.a + (s.b - s.a) * maxf(Geometry2D.segment_intersects_circle(s.a, s.b, center, reach), 0.0)
		if s.b.distance_to(center) > reach:
			s.b = s.b + (s.a - s.b) * maxf(Geometry2D.segment_intersects_circle(s.b, s.a, center, reach), 0.0)
	segs = segs.filter(func(s: Dictionary) -> bool: return s.a.distance_to(s.b) > 2.0)
	var districts := _districts(rng, cfg, center, n, square)
	for h: Dictionary in houses:
		h.district = district_at(districts, center, Vector2(h.pos[0], h.pos[1]))
	var color: String = look.get("street", cfg.street_color)
	var streets: Array = []
	var signs: Array = []
	var spots: Array = []
	var signed := {}
	for i in segs.size():
		var s: Dictionary = segs[i]
		streets.append({"type": "path", "name": "Street%s_%d" % [tag, i], "street": s.street, "from": [s.a.x, s.a.y], "to": [s.b.x, s.b.y], "width": s.w, "y": y, "color": color, "town": tag})
		var d: Vector2 = (s.b - s.a).normalized()
		var length: float = s.a.distance_to(s.b)
		for k in range(4, int(length) - 3, 12):  # where people stand about (work spots): along the street, off its middle
			var p: Vector2 = s.a + d * k + d.orthogonal() * (s.w * 0.3 if k % 24 == 4 else -s.w * 0.3)
			spots.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		if not signed.has(s.street):  # one name sign per street, at its start, on the street's edge
			signed[s.street] = true
			var at: Vector2 = s.a + d * minf(4.0, length * 0.5) + d.orthogonal() * (s.w / 2.0 + 0.5)
			signs.append({"type": "sign", "name": "Sign%s_%d" % [tag, signs.size()], "pos": [at.x, at.y], "y": y, "rot": rad_to_deg(atan2(-d.orthogonal().x, -d.orthogonal().y)), "text": s.street})  # faces the street
	return {"plan": plan, "houses": houses, "streets": streets, "signs": signs, "districts": districts,
		"street_names": signed.keys(), "spots": spots}


## The district a point lies in ("" outside any): towns are cut into angle sectors round their middle.
static func district_at(districts: Array, center: Vector2, p: Vector2) -> String:
	if districts.is_empty():
		return ""
	var a := fposmod((p - center).angle() - float(districts[0].from), TAU)
	return String(districts[mini(int(a / (TAU / districts.size())), districts.size() - 1)].name)


## Small places get a lane or a cluster; towns pick from their culture's plans (weights), size permitting.
static func _pick_plan(rng: RandomNumberGenerator, cfg: Dictionary, look: Dictionary, n: int, square: bool) -> String:
	var weights: Dictionary = look.get("plans", cfg.plans)
	var table := {}
	for plan: String in weights:
		var rule: Dictionary = cfg.plan_rules.get(plan, {})
		if n >= int(rule.get("min_houses", 0)) and n <= int(rule.get("max_houses", 9999)) and (square or not rule.get("towns_only", false)):
			table[plan] = float(weights[plan])
	if table.is_empty():
		table = {"cluster": 1.0, "lane": 1.0}
	return _weighted(rng, table)


static func _name(rng: RandomNumberGenerator, cfg: Dictionary, names: Dictionary, kinds_key: String) -> String:
	var words: Array = cfg.street_words
	var kinds: Array = cfg.street_kinds[kinds_key]
	for attempt in 30:
		var s := "%s %s" % [words[rng.randi() % words.size()], kinds[rng.randi() % kinds.size()]]
		if not names.used.has(s):
			names.used[s] = true
			return s
	return "%s %d" % [kinds[0], names.used.size()]  # shortcut: numbered after 30 clashes, never seen with 60+ words


## Spokes out of the square and rings round it (radio-concentric), plus the square's own edge street.
static func _radial(rng: RandomNumberGenerator, cfg: Dictionary, names: Dictionary, segs: Array, c: Vector2, r: float, sq: float) -> void:
	var a0 := rng.randf() * TAU
	var spokes := rng.randi_range(4, 6)
	var main_w: float = cfg.street_width.main
	var lane_w: float = cfg.street_width.lane
	if sq > 0.0:
		_ring(segs, c, sq + main_w / 2.0, a0, _name(rng, cfg, names, "square"), main_w, true)
	for i in spokes:
		var d := Vector2.from_angle(a0 + TAU * i / spokes + rng.randf_range(-0.12, 0.12))
		segs.append({"street": _name(rng, cfg, names, "main"), "a": c + d * maxf(sq, 4.0), "b": c + d * (r - 2.0), "w": main_w})
	var ring := sq + float(cfg.ring_gap) * 0.7 + 8.0
	while ring < r - 8.0:
		_ring(segs, c, ring, a0 + 0.3, _name(rng, cfg, names, "lane"), lane_w)
		ring += float(cfg.ring_gap)


static func _ring(segs: Array, c: Vector2, radius: float, a0: float, street: String, w: float, square := false) -> void:
	var parts := maxi(8, int(TAU * radius / 14.0))
	for k in parts:
		segs.append({"street": street, "a": c + Vector2.from_angle(a0 + TAU * k / parts) * radius,
			"b": c + Vector2.from_angle(a0 + TAU * (k + 1) / parts) * radius, "w": w, "square": square})


## Straight streets both ways, one block apart; the middle block is the square (orthogonal plan).
static func _grid(rng: RandomNumberGenerator, cfg: Dictionary, names: Dictionary, segs: Array, c: Vector2, r: float, _sq: float) -> void:
	var block: float = float(cfg.block) * rng.randf_range(0.9, 1.15)
	var u := Vector2.from_angle(rng.randf() * PI)
	var m := int(ceil(r / block))
	for dir: Vector2 in [u, u.orthogonal()]:
		var along := dir.orthogonal()
		for k in range(-m, m):
			var o := (k + 0.5) * block
			if absf(o) > r - 6.0:
				continue
			var half := sqrt(r * r - o * o) - 2.0
			var main := absf(o) < block  # the two streets either side of the square are wide
			segs.append({"street": _name(rng, cfg, names, "main" if main else "lane"), "a": c + dir * o - along * half, "b": c + dir * o + along * half,
				"w": float(cfg.street_width.main if main else cfg.street_width.lane)})


## One main street through the middle, side lanes off it (a street village).
static func _lane(rng: RandomNumberGenerator, cfg: Dictionary, names: Dictionary, segs: Array, c: Vector2, r: float, sq: float) -> void:
	var d := Vector2.from_angle(rng.randf() * TAU)
	var main_w: float = cfg.street_width.main
	segs.append({"street": _name(rng, cfg, names, "main"), "a": c - d * (r - 2.0), "b": c + d * (r - 2.0), "w": main_w})
	var sides := int(r / 30.0)
	for k in sides:
		var t := rng.randf_range(sq + 10.0, r - 14.0) * (1.0 if k % 2 == 0 else -1.0)
		var side := d.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
		var from: Vector2 = c + d * t + side * main_w / 2.0
		var length := minf(rng.randf_range(0.4, 0.8) * r, sqrt(maxf(r * r - t * t, 0.0)) - 3.0)
		if length > 12.0:
			segs.append({"street": _name(rng, cfg, names, "lane"), "a": from, "b": from + side * length, "w": float(cfg.street_width.lane)})


## Winding lanes out of the middle (organic: old villages, no plan at all).
static func _cluster(rng: RandomNumberGenerator, cfg: Dictionary, names: Dictionary, segs: Array, c: Vector2, r: float, sq: float, n: int) -> void:
	var lanes := clampi(rng.randi_range(1, 3) + n / 4, 2, 5)  # a few houses: a couple of lanes
	var a0 := rng.randf() * TAU
	for i in lanes:
		var heading := a0 + TAU * i / lanes + rng.randf_range(-0.3, 0.3)
		var p: Vector2 = c + Vector2.from_angle(heading) * maxf(sq, 3.0)
		var street := _name(rng, cfg, names, "lane")
		for k in 12:
			heading += rng.randf_range(-0.45, 0.45)
			var q: Vector2 = p + Vector2.from_angle(heading) * 12.0
			if c.distance_to(q) > r - 4.0:
				break
			segs.append({"street": street, "a": p, "b": q, "w": float(cfg.street_width.lane)})
			p = q


## Houses along both sides of every street, nearest the middle first, none overlapping each other, a street
## or the square. Each faces its street (door = local +Z).
static func _place(rng: RandomNumberGenerator, cfg: Dictionary, look: Dictionary, plan: String, segs: Array, c: Vector2, r: float, y: float, sq: float, n: int, tag: String) -> Array:
	var rule: Dictionary = cfg.plan_rules.get(plan, {})
	var gap: Array = rule.get("gap", [1.0, 2.5])
	var setback: Array = rule.get("setback", [0.8, 1.6])
	var types := _types(cfg, look, n)
	var walls: Array = look.get("walls", cfg.walls)
	var roofs: Array = look.get("roofs", cfg.roofs)
	var lots: Array = []
	for s: Dictionary in segs:
		var d: Vector2 = (s.b - s.a).normalized()
		var length: float = s.a.distance_to(s.b)
		for side in [-1.0, 1.0]:
			var nrm: Vector2 = d.orthogonal() * side
			var at := rng.randf_range(1.0, 3.0)
			while at < length - 2.0:
				var kind := _weighted(rng, types)
				var t: Dictionary = cfg.house_types[kind]
				var w := snappedf(rng.randf_range(t.width[0], t.width[1]), 0.1)
				var depth := snappedf(rng.randf_range(t.depth[0], t.depth[1]), 0.1)
				var p: Vector2 = s.a + d * (at + w / 2.0) + nrm * (s.w / 2.0 + rng.randf_range(setback[0], setback[1]) + depth / 2.0)
				var face: Vector2 = -nrm  # the door looks at the street
				var turn := rng.randf_range(-8.0, 8.0) if plan == "cluster" else 0.0
				lots.append({"p": p, "w": w, "d": depth, "rot": rad_to_deg(atan2(face.x, face.y)) + turn, "type": t, "street": s.street,
					"floors": rng.randi_range(t.floors[0], t.floors[1]), "kind": kind, "i": lots.size()})
				at += w + rng.randf_range(gap[0], gap[1])
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := c.distance_to(a.p)
		var db := c.distance_to(b.p)
		return da < db if absf(da - db) > 0.001 else a.i < b.i)
	var out: Array = []
	var taken: Array = []
	var floor_h: float = cfg.floor_height
	for lot: Dictionary in lots:
		if out.size() >= n:
			break
		var half := maxf(lot.w, lot.d) / 2.0
		var dist: float = c.distance_to(lot.p)
		if dist + half > r or (sq > 0.0 and dist - half < sq + 1.0):
			continue
		var box := _corners(lot.p, lot.w, lot.d, lot.rot)
		if _on_street(box, lot.p, segs) or taken.any(func(o: PackedVector2Array) -> bool: return _overlap(o, box)):
			continue
		taken.append(box)
		var height: float = floor_h * lot.floors + (0.4 if lot.floors > 1 else 0.6)
		out.append({"type": "house", "name": "GenHouse%s_%d" % [tag, out.size()], "pos": [lot.p.x, lot.p.y], "y": y,
			"size": [lot.w, snappedf(height, 0.1), lot.d], "rot": lot.rot, "floors": lot.floors, "kind": lot.kind, "street": lot.street,
			"color": walls[rng.randi() % walls.size()], "roof": roofs[rng.randi() % roofs.size()], "roof_style": look.get("roof_style", "pitched"),
			"clutter": float(gap[0]) >= 1.6})  # row houses: no barrels between them
	return out


## House types a place this size builds: a type's min_houses keeps townhouses and halls in real towns.
static func _types(cfg: Dictionary, look: Dictionary, n: int) -> Dictionary:
	var mix: Dictionary = look.get("houses", cfg.house_mix)
	var out := {}
	for kind: String in mix:
		if cfg.house_types.has(kind) and n >= int(cfg.house_types[kind].get("min_houses", 0)):
			out[kind] = float(mix[kind])
	return out if not out.is_empty() else {"cottage": 1.0}


static func _districts(rng: RandomNumberGenerator, cfg: Dictionary, c: Vector2, n: int, square: bool) -> Array:
	if not square or n < int(cfg.district_min_houses):
		return []
	var count := clampi(n / int(cfg.houses_per_district), 2, 4)
	var a0 := rng.randf() * TAU
	var pool: Array = cfg.district_names.duplicate()
	var out: Array = []
	for k in count:
		var pick: int = rng.randi() % pool.size()
		out.append({"name": pool[pick], "from": fposmod(a0 + TAU * k / count, TAU)})
		pool.remove_at(pick)
	return out


static func _corners(p: Vector2, w: float, d: float, rot_deg: float) -> PackedVector2Array:
	var fwd := Vector2(sin(deg_to_rad(rot_deg)), cos(deg_to_rad(rot_deg)))  # local +Z on the map (x, z)
	var right := Vector2(fwd.y, -fwd.x)
	return PackedVector2Array([p + right * w / 2 + fwd * d / 2, p - right * w / 2 + fwd * d / 2, p - right * w / 2 - fwd * d / 2, p + right * w / 2 - fwd * d / 2])


## Two rectangles overlap unless one of their edge directions separates them (separating axis test).
static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly: PackedVector2Array in [a, b]:
		for k in 2:
			var axis := (poly[k + 1] - poly[k]).normalized()
			var amin := INF
			var amax := -INF
			var bmin := INF
			var bmax := -INF
			for v in a:
				amin = minf(amin, v.dot(axis))
				amax = maxf(amax, v.dot(axis))
			for v in b:
				bmin = minf(bmin, v.dot(axis))
				bmax = maxf(bmax, v.dot(axis))
			if amax <= bmin + 0.3 or bmax <= amin + 0.3:  # 0.3 m: walls may touch (row houses), never cross
				return false
	return true


## A house is on a street if its corners, edge middles or centre fall on one (shortcut: 9 sample points, fine
## for streets narrower than the smallest house; check the polygon edges if narrower houses ever come).
static func _on_street(box: PackedVector2Array, p: Vector2, segs: Array) -> bool:
	var points: Array = [p]
	for k in 4:
		points.append(box[k])
		points.append((box[k] + box[(k + 1) % 4]) / 2.0)
	for s: Dictionary in segs:
		for q: Vector2 in points:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, s.a, s.b)) < s.w / 2.0 + 0.3:
				return true
	return false


static func _weighted(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var keys: Array = table.keys()
	keys.sort()  # dictionary order must not change the result
	var total := 0.0
	for k: String in keys:
		total += float(table[k])
	var roll := rng.randf() * total
	for k: String in keys:
		roll -= float(table[k])
		if roll <= 0.0:
			return k
	return keys[-1]
