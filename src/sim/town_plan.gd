extends RefCounted
## Town layouts (2026-12-04, developer: "the towns are all the same"; then "the town's grid should be GENERATED,
## not a predefined grid"). Every settlement GROWS its streets from the seed: roads start at the square (the first
## one toward the dock), extend a piece at a time, branch off into lanes, stop where they meet another street
## (T junctions, closed blocks) or the town's edge. A plan is only a growth STYLE (data/worldgen.json towns.plan_rules
## "grow"): radial = spokes with ring lanes curving round the middle, grid = streets that keep to the town's own two
## axes with uneven blocks, lane = one main street with side lanes, cluster = winding lanes. Picked by size and the
## island's culture. Variants: walled (a town wall with gates where roads leave, towers) and hill (the town climbs a
## hill: the square on top, the ground falls away to its edge; houses sit level on plinths with a ramp to the door).
## Houses of five types and 1-3 storeys, named streets with signs, districts.
## Pure + deterministic: the same rng state gives the same town.

## center/radius/y: the settlement's ground. n: houses wanted. square: a town (market square in the middle) or a
## hamlet (none). look: the island's culture. exits: directions roads should leave by (the dock first).
## Returns {plan, walled, hill, height, radius, houses, streets (path props), signs, walls (wall + tower props),
## districts, street_names, spots}. height = the square's ground (the top of a hill town).
static func make(rng: RandomNumberGenerator, cfg: Dictionary, look: Dictionary, center: Vector2, radius: float, y: float, n: int, square: bool, tag: String, exits: Array = []) -> Dictionary:
	var plan := _pick_plan(rng, cfg, look, n, square)
	var vr: Dictionary = cfg.variants
	var wall_roll := rng.randf()  # both rolls always drawn: the world stays the same whatever a culture says
	var hill_roll := rng.randf()
	var walled: bool = square and n >= int(vr.walled.min_houses) and wall_roll < float(look.get("walled", vr.walled.chance))
	var hilly: bool = square and n >= int(vr.hill.min_houses) and hill_roll < float(look.get("hill", vr.hill.chance))
	var sq: float = float(cfg.square_radius) if square else 0.0
	var names := {}
	var segs: Array = []  # {street, a, b, w, main, square}
	var houses: Array = []
	for attempt in 6:  # a crowded network with no room for every house: grow it again, wider and longer
		radius *= 1.0 if attempt == 0 else 1.15
		names = {"used": {}}
		segs = []
		_grow(rng, cfg, plan, names, segs, center, radius, sq, n, exits, 1.0 + 0.4 * attempt, radius + 30.0 if walled else radius - 3.0)
		houses = _place(rng, cfg, look, plan, segs, center, radius, sq, n, tag)
		if houses.size() >= n:
			break
	# Streets past the last house are left out (the town's flat ground is bigger than the town).
	var reach := 0.0
	var extent := 0.0  # the farthest any house reaches
	for h: Dictionary in houses:
		var p := Vector2(h.pos[0], h.pos[1])
		reach = maxf(reach, center.distance_to(p))
		extent = maxf(extent, center.distance_to(p) + Vector2(h.size[0], h.size[2]).length() / 2.0)
	reach += 14.0
	if walled and not houses.is_empty():
		reach = maxf(reach, (extent + 3.0) / cos(PI / 8.0) * 1.06 + 9.0)  # roads run on out through the gates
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
	var out_r := maxf(radius, reach)  # the town's ground reaches the ends of its streets
	var wall_plan := {}
	if walled and not houses.is_empty():
		wall_plan = _wall_ring(rng, vr.walled, segs, center, maxf(extent, sq + 6.0), exits)
		out_r = maxf(out_r, float(wall_plan.r) + 10.0)
	# No ground is flat (2027-01-01, developer: "everything looks planned... a scenery"): every place sits on a slope
	# (a hill town on a steep one), rolls, and a town climbs to a crown away from its dock, a tall house on it.
	var hill := snappedf(maxf(float(vr.hill.slope) * (out_r - sq) * (1.0 if hilly else 0.35), 0.6), 0.1)
	var away := -(exits[0] as Vector2).normalized() if not exits.is_empty() else Vector2.from_angle(center.x * 0.013 + center.y * 0.007)
	var top := center + away * out_r * 0.5
	var crown := [top.x, top.y, snappedf(clampf(out_r * 0.07, 2.0, 9.0), 0.1) if square else 0.0]
	var ground := {"pos": [center.x, center.y], "height": y + hill, "hill": hill, "square_r": sq, "radius": out_r, "crown": crown}
	var mark := _landmark_spot(top, houses, segs, out_r, sq) if square else []
	for h: Dictionary in houses:
		if hill > 0.0:
			_level(h, ground)
		else:
			h.y = y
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
		var d: Vector2 = (s.b - s.a).normalized()
		var length: float = s.a.distance_to(s.b)
		var pieces := maxi(1, ceili(length / 8.0)) if hill > 0.0 else 1  # on a hill a street follows the slope
		for k in pieces:
			var a: Vector2 = s.a + (s.b - s.a) * (float(k) / pieces)
			var b: Vector2 = s.a + (s.b - s.a) * (float(k + 1) / pieces)
			var prop := {"type": "path", "name": "Street%s_%d" % [tag, streets.size()], "street": s.street, "from": [a.x, a.y], "to": [b.x, b.y],
				"width": s.w, "y": ground_y(ground, a), "color": color, "town": tag}
			if hill > 0.0:
				prop.y2 = ground_y(ground, b)
			streets.append(prop)
		for k in range(4, int(length) - 3, 12):  # where people stand about (work spots): along the street, off its middle
			var p: Vector2 = s.a + d * k + d.orthogonal() * (s.w * 0.3 if k % 24 == 4 else -s.w * 0.3)
			spots.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		if not signed.has(s.street):  # one name sign per street, at its start, on the street's edge
			signed[s.street] = true
			var at: Vector2 = s.a + d * minf(4.0, length * 0.5) + d.orthogonal() * (s.w / 2.0 + 0.5)
			signs.append({"type": "sign", "name": "Sign%s_%d" % [tag, signs.size()], "pos": [at.x, at.y], "y": ground_y(ground, at), "rot": rad_to_deg(atan2(-d.orthogonal().x, -d.orthogonal().y)), "text": s.street})  # faces the street
	var walls: Array = _wall_props(vr.walled, wall_plan, ground, tag) if not wall_plan.is_empty() else []
	return {"plan": plan, "walled": not walls.is_empty(), "hill": hill, "height": y + hill, "radius": out_r, "square_r": sq,
		"houses": houses, "streets": streets, "signs": signs, "walls": walls, "districts": districts,
		"street_names": signed.keys(), "spots": spots, "gates": wall_plan.get("gates", []), "crown": crown, "landmark": mark}


## Move a made town (make()'s result) by `d` on the map and `dh` up: everything it placed moves with it.
static func shift(plan: Dictionary, d: Vector2, dh: float) -> void:
	plan.height = float(plan.height) + dh
	plan.crown = [float(plan.crown[0]) + d.x, float(plan.crown[1]) + d.y, plan.crown[2]]
	for list: String in ["houses", "streets", "signs", "walls"]:
		for prop: Dictionary in plan[list]:
			for key: String in ["pos", "from", "to"]:
				if prop.has(key):
					prop[key] = [float(prop[key][0]) + d.x, float(prop[key][1]) + d.y]
			for key: String in ["y", "y2"]:
				if prop.has(key):
					prop[key] = float(prop[key]) + dh
	if not plan.landmark.is_empty():
		plan.landmark = [float(plan.landmark[0]) + d.x, float(plan.landmark[1]) + d.y]
	for list: String in ["spots", "gates"]:
		for k in plan[list].size():
			plan[list][k] = [float(plan[list][k][0]) + d.x, float(plan[list][k][1]) + d.y]


## A clear patch for the town's landmark, as near its high ground as there is one ([] = none).
static func _landmark_spot(top: Vector2, houses: Array, segs: Array, r: float, sq: float) -> Array:
	var c := top
	for k in 90:
		var p := top + Vector2.from_angle(k * 2.4) * sqrt(float(k)) * r * 0.08
		var clear := p.distance_to(c) < r and segs.all(func(s: Dictionary) -> bool: return p.distance_to(Geometry2D.get_closest_point_to_segment(p, s.a, s.b)) > float(s.w) / 2.0 + 7.0)
		if clear and houses.all(func(h: Dictionary) -> bool: return p.distance_to(Vector2(h.pos[0], h.pos[1])) > Vector2(h.size[0], h.size[2]).length() / 2.0 + 9.0):
			return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	return []


## The ground of a town at `p`: flat at its height, or on a hill town falling from the square (the top) to the edge.
## src/sim/terrain.gd shapes the land with this same formula, so houses, streets and the ground agree.
static func ground_y(town: Dictionary, p: Vector2) -> float:
	var hill := float(town.get("hill", 0.0))
	if hill <= 0.0:
		return float(town.height)
	var c := Vector2(town.pos[0], town.pos[1])
	var d := p.distance_to(c)
	var sq := float(town.get("square_r", 0.0))
	var wide := float(town.radius)
	var q := p - c
	var lump := 1.1 * sin(q.x * 0.071 + wide * 7.3) * sin(q.y * 0.057 + hill * 3.1) + 0.45 * sin((q.x + q.y) * 0.17 + wide * 2.9)  # (seeded by what a move keeps)
	var crown: Array = town.get("crown", [c.x, c.y, 0.0])
	lump += float(crown[2]) * (1.0 - smoothstep(0.0, wide * 0.4, p.distance_to(Vector2(crown[0], crown[1]))))
	# (the square stays level, and the edge meets the land)
	return float(town.height) - hill * smoothstep(sq, wide, d) + lump * smoothstep(sq + 2.0, sq + 16.0, d) * (1.0 - smoothstep(wide * 0.75, wide, d))


## The district a point lies in ("" outside any): towns are cut into angle sectors round their middle.
static func district_at(districts: Array, center: Vector2, p: Vector2) -> String:
	if districts.is_empty():
		return ""
	var a := fposmod((p - center).angle() - float(districts[0].from), TAU)
	return String(districts[mini(int(a / (TAU / districts.size())), districts.size() - 1)].name)


## How big a place this many houses is: by rank (data/worldgen.json "ranks": hamlet, village, town, city).
static func rank(cfg: Dictionary, n: int) -> String:
	for r: Array in cfg.ranks:
		if n <= int(r[0]):
			return r[1]
	return cfg.ranks[-1][1]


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
	var numbered := "%s %d" % [kinds[0], names.used.size()]  # shortcut: numbered after 30 clashes (cities with 100+ streets)
	names.used[numbered] = true
	return numbered


## Grow the street network (see the top). Heads are road ends still growing; the one nearest the middle grows
## first, so a town fills out evenly. Growth stops once there is street enough for the houses wanted.
## more: grow this much more street than usual. roads_to: how far out main roads run (past a town wall: its gates).
static func _grow(rng: RandomNumberGenerator, cfg: Dictionary, plan: String, names: Dictionary, segs: Array, c: Vector2, r: float, sq: float, n: int, exits: Array, more: float, roads_to: float) -> void:
	var g: Dictionary = cfg.plan_rules[plan].grow
	var main_w: float = cfg.street_width.main
	var lane_w: float = cfg.street_width.lane
	var axis := rng.randf() * TAU  # the town's own orientation (a grid keeps to it)
	var budget := (30.0 + float(n) * float(g.per_house)) * more
	var start_r := sq + main_w / 2.0 if sq > 0.0 else 3.0
	if plan == "radial" and sq > 0.0:
		_ring(segs, c, start_r, axis, _name(rng, cfg, names, "square"), main_w)
	var grid := {}
	for i in segs.size():
		_index(grid, segs, i)
	var heads: Array = []
	var through: bool = g.get("through", false)
	var mains := 2 if through else clampi(rng.randi_range(g.mains[0], g.mains[1]) + n / 40, 1, int(g.mains[1]) + 2)
	for k in mains:
		var a := axis + TAU * k / mains + rng.randf_range(-0.25, 0.25)
		if k < exits.size():
			a = (exits[k] as Vector2).angle()  # the first road heads for the dock
		elif through and k == 1:
			a = heads[0].h + PI
		if g.has("snap"):
			a = _snap(a, axis)
		if heads.any(func(o: Dictionary) -> bool: return absf(angle_difference(o.h, a)) < 0.4):
			continue
		heads.append(_head(rng, g, c + Vector2.from_angle(a) * start_r, a, _name(rng, cfg, names, "main"), main_w, true))
	var grown := 0.0
	var sprouts := 0
	for guard in 4000:
		if grown >= budget:
			break
		if heads.is_empty():
			sprouts += 1
			if sprouts > 80 or not _sprout(rng, cfg, g, names, segs, c, lane_w, heads):
				break
			continue
		var best := 0
		for i in heads.size():
			if c.distance_to(heads[i].p) < c.distance_to(heads[best].p):
				best = i
		var hd: Dictionary = heads.pop_at(best)
		var step := rng.randf_range(g.seg[0], g.seg[1])
		var h := _steer(rng, g, plan, hd, c, axis, step)
		var q: Vector2 = hd.p + Vector2.from_angle(h) * step
		var stop := false
		if c.distance_to(q) > (roads_to if hd.main else r - 3.0):  # the town's edge: main roads run out of town, lanes just end
			if not hd.main:
				continue
			var t := Geometry2D.segment_intersects_circle(hd.p, q, c, roads_to)
			if t < 0.0:
				continue
			q = hd.p + (q - hd.p) * t
			stop = true
		var far: Vector2 = hd.p + Vector2.from_angle(h) * (step + 5.0)
		var hit: Variant = _hit(_nearby(grid, segs, hd.p, far, 1.0), hd.p, far)  # meets a street (or nearly): join it
		var gap: float = float(g.min_gap) if not hd.main else float(g.min_gap) * 0.6
		if hit != null:
			q = hit
			stop = true
		elif _crowded(_nearby(grid, segs, hd.p, q, gap), hd.p, q, gap, [hd.street, hd.parent]):
			continue  # no room for houses between this and the street alongside
		if hd.p.distance_to(q) < 2.0:
			continue
		segs.append({"street": hd.street, "a": hd.p, "b": q, "w": hd.w, "main": hd.main})
		_index(grid, segs, segs.size() - 1)
		grown += hd.p.distance_to(q)
		if stop:
			continue
		hd.since += step
		hd.len += step
		hd.p = q
		hd.h = h
		if hd.since >= hd.next:
			hd.since = 0.0
			hd.next = rng.randf_range(g.branch_every[0], g.branch_every[1])
			if hd.main or rng.randf() < float(g.lane_branch):
				for side in [-1.0, 1.0]:
					if rng.randf() < float(g.branch_chance):
						var bh: float = h + side * deg_to_rad(float(g.branch_angle) + rng.randf_range(-float(g.branch_jitter), float(g.branch_jitter)))
						if g.has("snap"):
							bh = _snap(bh, axis)
						var b := _head(rng, g, q, bh, _name(rng, cfg, names, "lane"), lane_w, false)
						b.turn = side
						b.parent = hd.street
						b.ring_r = c.distance_to(q)
						heads.append(b)
		if hd.len < hd.max:
			heads.append(hd)


static func _head(rng: RandomNumberGenerator, g: Dictionary, p: Vector2, h: float, street: String, w: float, main: bool) -> Dictionary:
	return {"p": p, "h": h, "street": street, "w": w, "main": main, "since": 0.0, "next": rng.randf_range(g.branch_every[0], g.branch_every[1]) * 0.6,
		"len": 0.0, "max": INF if main else rng.randf_range(g.lane_len[0], g.lane_len[1]), "turn": 0.0, "ring_r": 0.0, "parent": ""}


## Where a road end heads next: a grid keeps to its axes, radial ring lanes curve round the middle, the rest wander.
static func _steer(rng: RandomNumberGenerator, g: Dictionary, plan: String, hd: Dictionary, c: Vector2, axis: float, step: float) -> float:
	var j := deg_to_rad(float(g.jitter))
	if g.has("snap"):
		return _snap(hd.h, axis) + rng.randf_range(-j, j) * 0.3
	if plan == "radial" and not hd.main and hd.ring_r > 1.0:  # follow the circle it started on
		var theta: float = (hd.p - c).angle() + float(hd.turn) * step / float(hd.ring_r)
		var target: Vector2 = c + Vector2.from_angle(theta) * hd.ring_r
		return (target - hd.p).angle() + rng.randf_range(-j, j) * 0.3
	var h: float = hd.h + rng.randf_range(-j, j)
	if plan == "radial" and hd.main:
		h = lerp_angle(h, (hd.p - c).angle(), 0.3)  # spokes keep heading out
	return h


const CELL := 24.0  ## the street index's cell (metres): nearby-street questions only look at a few cells


## Add segs[i] to the index (every cell its box touches).
static func _index(grid: Dictionary, segs: Array, i: int) -> void:
	var s: Dictionary = segs[i]
	for key: Vector2i in _cells(s.a, s.b, 0.0):
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)


static func _cells(a: Vector2, b: Vector2, pad: float) -> Array:
	var out: Array = []
	var lo := Vector2i(floori((minf(a.x, b.x) - pad) / CELL), floori((minf(a.y, b.y) - pad) / CELL))
	var hi := Vector2i(floori((maxf(a.x, b.x) + pad) / CELL), floori((maxf(a.y, b.y) + pad) / CELL))
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			out.append(Vector2i(x, y))
	return out


## The streets whose cells come within `pad` of the box round a..b.
static func _nearby(grid: Dictionary, segs: Array, a: Vector2, b: Vector2, pad: float) -> Array:
	var seen := {}
	for key: Vector2i in _cells(a, b, pad):
		for i: int in grid.get(key, []):
			seen[i] = true
	var out: Array = []
	for i: int in seen:
		out.append(segs[i])
	return out


static func _snap(a: float, axis: float) -> float:
	return axis + roundf((a - axis) / (PI / 2.0)) * (PI / 2.0)


## The first street the piece p->q crosses (not the one it starts on), as the point where it does, or null.
static func _hit(segs: Array, p: Vector2, q: Vector2) -> Variant:
	var best: Variant = null
	var best_d := INF
	for s: Dictionary in segs:
		var x: Variant = Geometry2D.segment_intersects_segment(p, q, s.a, s.b)
		if x != null and (x as Vector2).distance_to(p) > 1.0 and (x as Vector2).distance_to(p) < best_d:
			best_d = (x as Vector2).distance_to(p)
			best = x
	return best


## A new piece too close alongside another street (not its own, not the one it branched off): no room for houses.
static func _crowded(segs: Array, p: Vector2, q: Vector2, gap: float, family: Array) -> bool:
	var mid := (p + q) / 2.0
	for s: Dictionary in segs:
		if s.get("square", false) or s.street in family or p.distance_to(Geometry2D.get_closest_point_to_segment(p, s.a, s.b)) < 0.5:
			continue  # (nobody builds in the square: a street may run close to its edge)
		for x: Vector2 in [mid, q]:
			if x.distance_to(Geometry2D.get_closest_point_to_segment(x, s.a, s.b)) < gap:
				return true
	return false


## When every road end has stopped short of the street the town needs: a new lane off the middle of a street.
static func _sprout(rng: RandomNumberGenerator, cfg: Dictionary, g: Dictionary, names: Dictionary, segs: Array, c: Vector2, lane_w: float, heads: Array) -> bool:
	var open: Array = segs.filter(func(s: Dictionary) -> bool: return not s.get("square", false) and s.a.distance_to(s.b) > 8.0)
	if open.is_empty():
		return false
	var s: Dictionary = open[rng.randi() % open.size()]
	var mid: Vector2 = (s.a + s.b) / 2.0
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var b := _head(rng, g, mid, (s.b - s.a).angle() + side * PI / 2.0, _name(rng, cfg, names, "lane"), lane_w, false)
	b.turn = side
	b.ring_r = c.distance_to(mid)
	b.parent = s.street
	heads.append(b)
	return true


## The square's own edge street (radial towns).
static func _ring(segs: Array, c: Vector2, radius: float, a0: float, street: String, w: float) -> void:
	var parts := maxi(8, int(TAU * radius / 14.0))
	for k in parts:
		segs.append({"street": street, "a": c + Vector2.from_angle(a0 + TAU * k / parts) * radius,
			"b": c + Vector2.from_angle(a0 + TAU * (k + 1) / parts) * radius, "w": w, "square": true, "main": true})


## Houses along both sides of every street, nearest the middle first, none overlapping each other, a street
## or the square. Each faces its street (door = local +Z).
static func _place(rng: RandomNumberGenerator, cfg: Dictionary, look: Dictionary, plan: String, segs: Array, c: Vector2, r: float, sq: float, n: int, tag: String) -> Array:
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
				var p: Vector2 = s.a + d * (at + w / 2.0) + nrm * (s.w / 2.0 + rng.randf_range(setback[0], float(setback[1]) * 1.4) + depth / 2.0)
				var face: Vector2 = -nrm  # the door looks at the street
				var turn := rng.randf_range(-10.0, 10.0) if plan == "cluster" else rng.randf_range(-7.0, 7.0)
				lots.append({"p": p, "w": w, "d": depth, "rot": rad_to_deg(atan2(face.x, face.y)) + turn, "type": t, "street": s.street,
					"floors": rng.randi_range(t.floors[0], t.floors[1]) + (1 if rng.randf() < 0.2 and kind != "hut" else 0), "kind": kind, "i": lots.size()})
				at += w + rng.randf_range(gap[0], gap[1])
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := c.distance_to(a.p)
		var db := c.distance_to(b.p)
		return da < db if absf(da - db) > 0.001 else a.i < b.i)
	var out: Array = []
	var taken: Array = []
	var floor_h: float = cfg.floor_height
	var grid := {}
	for i in segs.size():
		_index(grid, segs, i)
	for lot: Dictionary in lots:
		if out.size() >= n:
			break
		var half := maxf(lot.w, lot.d) / 2.0
		var dist: float = c.distance_to(lot.p)
		if dist + half > r or (sq > 0.0 and dist - half < sq + 1.0):
			continue
		var box := _corners(lot.p, lot.w, lot.d, lot.rot)
		var front := Vector2(sin(deg_to_rad(lot.rot)), cos(deg_to_rad(lot.rot)))
		var door := _corners(lot.p + front * (lot.d / 2.0 + 1.7), 3.0, 3.2, lot.rot)  # the space before the door stays free
		if _on_street(box, lot.p, _nearby(grid, segs, lot.p, lot.p, half * 1.5 + 12.0), 0.35) or taken.any(func(o: Dictionary) -> bool:
				return o.p.distance_to(lot.p) < 45.0 and (_overlap(o.box, box) or _overlap(o.door, box) or _overlap(o.box, door))):  # (45: a wing can reach further from its middle)
			continue
		taken.append({"p": lot.p, "box": box, "door": door})
		var height: float = floor_h * lot.floors + (0.4 if lot.floors > 1 else 0.6)
		var wing := _wing("GenHouse%s_%d" % [tag, out.size()], lot, taken, _nearby(grid, segs, lot.p, lot.p, half * 2.5 + 16.0), floor_h, c, r)
		out.append({"type": "house", "name": "GenHouse%s_%d" % [tag, out.size()], "pos": [lot.p.x, lot.p.y], "y": 0.0,
			"size": [lot.w, snappedf(height, 0.1), lot.d], "rot": lot.rot, "floors": lot.floors, "kind": lot.kind, "street": lot.street,
			"color": "#" + Color(str(walls[rng.randi() % walls.size()])).darkened(rng.randf_range(-0.14, 0.2)).to_html(false), "roof": roofs[rng.randi() % roofs.size()], "roof_style": look.get("roof_style", "pitched"),
			"clutter": float(gap[0]) >= 1.6})  # row houses: no barrels between them
		if not wing.is_empty():
			out[-1]["wing"] = wing
	# A last look: a wing touching any other house (or the space before its door) goes, whatever the order they came in.
	var boxes: Array = []
	for h: Dictionary in out:
		var hp := Vector2(h.pos[0], h.pos[1])
		var front := Vector2(sin(deg_to_rad(h.rot)), cos(deg_to_rad(h.rot)))
		boxes.append([hp, _corners(hp, float(h.size[0]), float(h.size[2]), float(h.rot)), _corners(hp + front * (float(h.size[2]) / 2.0 + 1.7), 3.0, 3.2, float(h.rot))])
	for i in out.size():
		var h: Dictionary = out[i]
		if not h.has("wing"):
			continue
		var fw := Vector2(sin(deg_to_rad(h.rot)), cos(deg_to_rad(h.rot)))
		var wc: Vector2 = Vector2(h.pos[0], h.pos[1]) + Vector2(fw.y, -fw.x) * float(h.wing.off[0]) + fw * float(h.wing.off[1])
		var wb := _corners(wc, float(h.wing.size[0]) - 0.1, float(h.wing.size[2]) - 0.1, float(h.rot))
		for j in boxes.size():
			if j != i and (boxes[j][0] as Vector2).distance_to(wc) < 45.0 and (_overlap(boxes[j][1], wb) or _overlap(boxes[j][2], wb)):
				h.erase("wing")
				break
	return out


## On a hill a house stands level: its floor at the highest ground under it, a plinth down to the lowest, and a
## ramp ("step", metres to come down) from the door to the street when the door ends up above the ground.
static func _level(h: Dictionary, ground: Dictionary) -> void:
	var p := Vector2(h.pos[0], h.pos[1])
	var box := _corners(p, float(h.size[0]), float(h.size[2]), float(h.rot))
	var hi := -INF
	var lo := INF
	for v: Vector2 in box:
		hi = maxf(hi, ground_y(ground, v))
		lo = minf(lo, ground_y(ground, v))
	var front := Vector2(sin(deg_to_rad(float(h.rot))), cos(deg_to_rad(float(h.rot))))
	var door_ground := ground_y(ground, p + front * (float(h.size[2]) / 2.0 + 1.0))
	h.y = snappedf(hi + 0.05, 0.01)
	h.plinth = snappedf(h.y - minf(lo, door_ground) + 0.3, 0.01)
	if h.y - door_ground > 0.12:
		h.step = snappedf(h.y - door_ground, 0.01)


## A town wall: a ring of straight stretches round every house, gates where a street leaves, towers at the corners.
## Main roads already run out past it (_grow roads_to), so every gate leads somewhere.
static func _wall_ring(rng: RandomNumberGenerator, wcfg: Dictionary, segs: Array, c: Vector2, extent: float, exits: Array) -> Dictionary:
	var sides := clampi(int(TAU * extent / 34.0), 8, 22)
	var r := (extent + 3.0) / cos(PI / sides)  # the straight stretches stay clear of every house
	var a0 := rng.randf() * TAU
	var corners: Array = []
	for k in sides:
		corners.append(c + Vector2.from_angle(a0 + TAU * k / sides) * r * rng.randf_range(1.0, 1.06))
	var gates: Array = []
	var pieces: Array = []  # [a, b] stretches of wall between gates
	var crossed := segs.any(func(s: Dictionary) -> bool: return range(sides).any(func(k: int) -> bool: return Geometry2D.segment_intersects_segment(corners[k], corners[(k + 1) % sides], s.a, s.b) != null))
	var facing := (exits[0] as Vector2).angle() if not exits.is_empty() else a0
	var gate_edge := 0  # the stretch facing the dock: where a gate goes if no road reaches the wall
	for k in sides:
		var m: Vector2 = (corners[k] + corners[(k + 1) % sides]) / 2.0 - c
		if absf(angle_difference(m.angle(), facing)) < absf(angle_difference(((corners[gate_edge] + corners[(gate_edge + 1) % sides]) / 2.0 - c).angle(), facing)):
			gate_edge = k
	for k in sides:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % sides]
		var cuts: Array = []  # [t_from, t_to] along a->b
		if not crossed and k == gate_edge:  # no road reaches the wall: a gate facing the dock anyway
			cuts.append([0.5 - 2.5 / a.distance_to(b), 0.5 + 2.5 / a.distance_to(b)])
			gates.append([snappedf((a.x + b.x) / 2.0, 0.01), snappedf((a.y + b.y) / 2.0, 0.01)])
		for s: Dictionary in segs:
			var x: Variant = Geometry2D.segment_intersects_segment(a, b, s.a, s.b)
			if x != null:
				var half := (float(s.w) / 2.0 + 1.4) / a.distance_to(b)
				var t := (x as Vector2).distance_to(a) / a.distance_to(b)
				cuts.append([t - half, t + half])
				gates.append([snappedf((x as Vector2).x, 0.01), snappedf((x as Vector2).y, 0.01)])
		cuts.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
		var t0 := 0.0
		for cut: Array in cuts:
			if cut[0] > t0:
				pieces.append([a + (b - a) * t0, a + (b - a) * minf(cut[0], 1.0)])
			t0 = maxf(t0, cut[1])
		if t0 < 1.0:
			pieces.append([a + (b - a) * t0, b])
	return {"r": r, "corners": corners, "pieces": pieces, "gates": gates}


static func _wall_props(wcfg: Dictionary, plan: Dictionary, ground: Dictionary, tag: String) -> Array:
	var out: Array = []
	for k in plan.pieces.size():
		var a: Vector2 = plan.pieces[k][0]
		var b: Vector2 = plan.pieces[k][1]
		if a.distance_to(b) < 0.8:
			continue
		var mid := (a + b) / 2.0
		out.append({"type": "wall", "name": "Wall%s_%d" % [tag, k], "from": [a.x, a.y], "to": [b.x, b.y], "y": ground_y(ground, mid),
			"height": wcfg.height, "thick": wcfg.thick, "color": wcfg.color, "town": tag})
	var towers: Array = plan.corners.duplicate()
	for k in plan.pieces.size():  # a tower either side of every gate (the ends of the stretches that aren't corners)
		for end: Vector2 in plan.pieces[k]:
			if not towers.any(func(t: Vector2) -> bool: return t.distance_to(end) < 3.0):
				towers.append(end)
	for k in towers.size():
		var t: Vector2 = towers[k]
		out.append({"type": "tower", "name": "WallTower%s_%d" % [tag, k], "pos": [t.x, t.y], "y": ground_y(ground, t) - 0.5,
			"radius": 1.9, "height": float(wcfg.height) + 2.5, "color": wcfg.color, "roof": wcfg.roof})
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
	var count := clampi(n / int(cfg.houses_per_district), 2, mini(cfg.district_names.size(), 8))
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
static func _overlap(a0: PackedVector2Array, b0: PackedVector2Array) -> bool:
	var origin := a0[0]  # (measure from one corner: 32-bit numbers 37 km out are only good to ~4 mm, enough to flip a 0.3 m test)
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	for v in a0:
		a.append(v - origin)
	for v in b0:
		b.append(v - origin)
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
static func _on_street(box: PackedVector2Array, p: Vector2, segs: Array, margin: float = 0.3) -> bool:
	var points: Array = [p]
	for k in 4:
		points.append(box[k])
		points.append((box[k] + box[(k + 1) % 4]) / 2.0)
	for s: Dictionary in segs:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s.a, s.b)) > 20.0:
			continue
		for q: Vector2 in points:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, s.a, s.b)) < s.w / 2.0 + margin:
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


## A lower wing joined to a house (2026-12-14, developer: "footprints beyond the rectangle"): behind one corner (an L),
## behind the middle (a T) or beside it, flush with its back; only where it touches no street, no other house and no
## space before a door. Its own dice (the house's name), so the rest of the town is drawn the same. {} = none.
## {"size": [x, height, z] (local), "off": [x, z] (its middle, in the house's own frame), "floors"}
static func _wing(name: String, lot: Dictionary, taken: Array, near: Array, floor_h: float, c: Vector2, r: float) -> Dictionary:
	var wr := RandomNumberGenerator.new()
	wr.seed = hash([name, "wing"])
	if wr.randf() > 0.55 or lot.w < 5.0:
		return {}
	var ww := clampf(lot.w * wr.randf_range(0.45, 0.7), 3.5, lot.w)
	var wd := wr.randf_range(3.5, 5.5)
	var kind := wr.randi() % 4
	var size := Vector2(ww, wd)
	var off := Vector2.ZERO
	match kind:
		0, 1:  # behind a corner: an L
			off = Vector2((1.0 if kind == 0 else -1.0) * (lot.w - ww) / 2.0, -(lot.d / 2.0 + wd / 2.0))
		2:  # behind the middle: a T
			off = Vector2(0.0, -(lot.d / 2.0 + wd / 2.0))
		3:  # beside it, flush with its back
			var side := 1.0 if wr.randf() < 0.5 else -1.0
			size = Vector2(wd, minf(ww, lot.d))
			off = Vector2(side * (lot.w / 2.0 + wd / 2.0), -(lot.d - size.y) / 2.0)
	var fwd := Vector2(sin(deg_to_rad(lot.rot)), cos(deg_to_rad(lot.rot)))
	var right := Vector2(fwd.y, -fwd.x)
	var centre: Vector2 = lot.p + right * off.x + fwd * off.y
	var box := _corners(centre, size.x, size.y, lot.rot)
	var test := _corners(centre, size.x - 0.1, size.y - 0.1, lot.rot)  # (it touches its own house)
	if _on_street(test, centre, near, 0.35) or centre.distance_to(c) + size.length() / 2.0 > r:  # (inside the town, like its houses)
		return {}
	for o: Dictionary in taken.slice(0, taken.size() - 1):
		if o.p.distance_to(centre) < 45.0 and (_overlap(o.box, test) or _overlap(o.door, test)):
			return {}
	var floors := maxi(int(lot.floors) - 1, 1)
	taken.append({"p": centre, "box": box, "door": box})
	return {"size": [snappedf(size.x, 0.1), snappedf(floor_h * floors + 0.4, 0.1), snappedf(size.y, 0.1)], "off": [off.x, off.y], "floors": floors}
