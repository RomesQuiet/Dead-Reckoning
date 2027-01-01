extends "res://tests/test_base.gd"
## Town plans (2026-12-04): grown street networks (radial, grid, lane, cluster styles, never a fixed pattern),
## walled and hill towns, named streets and districts, houses of many sizes and storeys; islands of many sizes
## (islets to city islands) with settlements from hamlets to cities.
## Over many seeds: every house fits, none overlap each other, a street or a town wall, every door faces its street,
## nobody's home spot is inside a house, hill towns' houses and streets sit on the ground the terrain makes, and the
## plans/house types/sizes really vary. In the scene: the HUD names your street, directions name it.

const WorldGen := preload("res://src/sim/worldgen.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
const Data := preload("res://src/sim/data.gd")
const Terrain := preload("res://src/sim/terrain.gd")


func run() -> void:
	var config := Data.load_json("res://data/worldgen.json")
	var plans := {}
	var kinds := {}
	var floors := {}
	var short: Array[String] = []
	var overlaps: Array[String] = []
	var wing_bad: Array[String] = []
	var wings := 0
	var on_street: Array[String] = []
	var bad_door: Array[String] = []
	var inside: Array[String] = []
	var bad_names: Array[String] = []
	var bad_districts: Array[String] = []
	var hamlet_plans := {}
	var towns_total := 0
	var ranks := {}
	var sizes := {}
	var templates := {}
	var biggest := 0
	var walled := 0
	var gateless: Array[String] = []
	var wall_hits: Array[String] = []
	var hills := 0
	var off_ground: Array[String] = []
	var grid_gaps: Array = []
	# (12 whole worlds of 8000 houses each: made four at a time on worker threads; every check looks only at what is near enough to touch)
	var made := {}
	var lock := Mutex.new()
	var make := func(k: int, from: int) -> void:
		var one := WorldGen.generate(from + k, config, (from + k) % 2 == 0)
		lock.lock()
		made[from + k] = one
		lock.unlock()
	for seed in range(200, 212):
		if not made.has(seed):
			WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(make.bind(seed), 4))
		var w: Dictionary = made[seed]
		made[seed] = {}
		var of_town := {}  # settlement -> its houses
		var houses_by_town := {}
		var streets_by_town := {}
		for p: Dictionary in w.props:
			if p.type == "house":
				var key := String(p.name).trim_prefix("GenHouse").rsplit("_", true, 1)[0]
				if not of_town.has(key):
					of_town[key] = []
				of_town[key].append(p)
			if p.type == "path" and p.has("town"):
				if not streets_by_town.has(p.town):
					streets_by_town[p.town] = []
				streets_by_town[p.town].append(p)
		var land := Terrain.new(w.islands)
		var walls_by_town := {}
		for p: Dictionary in w.props:
			if p.type == "wall":
				if not walls_by_town.has(p.town):
					walls_by_town[p.town] = []
				walls_by_town[p.town].append(p)
		for isl: Dictionary in w.islands:
			sizes[isl.get("size", "start")] = true
			templates[isl.template] = true
			for town: Dictionary in isl.towns:
				towns_total += 1
				ranks[town.rank] = true
				biggest = maxi(biggest, int(town.houses))
				var tag: String = town.streets_key
				var c := Vector2(town.pos[0], town.pos[1])
				plans[town.plan] = plans.get(town.plan, 0) + 1
				if town.get("kind", "town") == "hamlet":
					hamlet_plans[town.plan] = true
				var mine: Array = of_town.get(tag, [])
				houses_by_town[tag] = mine
				if mine.size() != int(town.houses) and not (town.get("river", false) and mine.size() >= int(town.houses) * 0.5):  # (a river through a town takes the houses that would stand in it)
					short.append("%s/%s: %d of %d (%s)" % [seed, tag, mine.size(), town.houses, town.plan])
				var segs: Array = streets_by_town.get(tag, [])
				var ways: Array = segs.map(func(s: Dictionary) -> Dictionary: return {"a": Vector2(s.from[0], s.from[1]), "b": Vector2(s.to[0], s.to[1]), "w": float(s.width)})
				var names := {}
				for s: Dictionary in segs:
					names[s.street] = true
				if names.size() != town.streets.size() or (town.streets.is_empty() and int(town.houses) > 0):
					bad_names.append("%s/%s" % [seed, tag])
				if town.get("kind", "town") == "town" and int(town.houses) >= int(config.towns.district_min_houses) and not (town.districts.size() >= 2 and town.districts.size() <= 8):
					bad_districts.append("%s/%s: %d" % [seed, tag, town.districts.size()])
				var boxes: Array = []
				var box_names: Array = []
				var near_boxes := {}  # (40 m squares -> which boxes: no house reaches further)
				for h: Dictionary in mine:
					kinds[h.kind] = true
					floors[int(h.floors)] = true
					if town.districts.size() >= 2 and String(h.district) == "":
						bad_districts.append("%s %s has no district" % [seed, h.name])
					if float(town.hill) > 0.0:  # the floor is at or above the ground under every corner, the plinth reaches it
						for v: Vector2 in TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot)):
							var g: float = land.height(v.x, v.y)
							if g > float(h.y) + 0.01 or g < float(h.y) - float(h.plinth):
								off_ground.append("%s %s corner ground %.2f floor %.2f plinth %.2f" % [seed, h.name, g, h.y, h.plinth])
					var p := Vector2(h.pos[0], h.pos[1])
					var box := TownPlan._corners(p, float(h.size[0]), float(h.size[2]), float(h.rot))
					for o: PackedVector2Array in _round(near_boxes, p):
						if TownPlan._overlap(o, box):
							overlaps.append("%s %s" % [seed, h.name])
					var others := _round(near_boxes, p)
					_keep(near_boxes, p, box)
					boxes.append(box)
					box_names.append(String(h.name) + " " + str(h.size) + " rot " + str(h.rot))
					if h.has("wing"):  # a wing (town_plan._wing): on no street, over no other house
						wings += 1
						var yaw := deg_to_rad(float(h.rot))
						var fw := Vector2(sin(yaw), cos(yaw))
						var wc: Vector2 = p + Vector2(fw.y, -fw.x) * float(h.wing.off[0]) + fw * float(h.wing.off[1])
						var wbox := TownPlan._corners(wc, float(h.wing.size[0]) - 0.1, float(h.wing.size[2]) - 0.1, float(h.rot))
						for o: PackedVector2Array in others:
							if TownPlan._overlap(o, wbox):
								wing_bad.append("%s %s %s wing %s over %s" % [seed, h.name, str(h.size), str(h.wing), box_names[boxes.find(o)] if boxes.find(o) < box_names.size() else "?"])
						if TownPlan._on_street(wbox, wc, _streets_near(ways, p)):
							wing_bad.append("%s %s wing on a street" % [seed, h.name])
						boxes.append(wbox)
						box_names.append(String(h.name) + " wing")
						_keep(near_boxes, wc, wbox)
					if TownPlan._on_street(box, p, _streets_near(ways, p)):
						on_street.append("%s %s" % [seed, h.name])
					# The door (local +Z) looks onto its own street: a few metres out of it you're on that street.
					var out := p + Vector2(sin(deg_to_rad(h.rot)), cos(deg_to_rad(h.rot))) * (float(h.size[2]) / 2.0 + 5.0)
					var near := segs.any(func(s: Dictionary) -> bool:
						return s.street == h.street and out.distance_to(Geometry2D.get_closest_point_to_segment(out, Vector2(s.from[0], s.from[1]), Vector2(s.to[0], s.to[1]))) < float(s.width) / 2.0 + 3.6)  # (a cluster house turned 8 degrees at a bend ended 5.01 m out, 2026-12-06)
					if not near:
						bad_door.append("%s %s (%s)" % [seed, h.name, town.plan])
				if town.walled:
					walled += 1
					if town.gates.is_empty():
						gateless.append("%s/%s" % [seed, tag])
					for wp: Dictionary in walls_by_town.get(tag, []):
						var a := Vector2(wp.from[0], wp.from[1])
						var b := Vector2(wp.to[0], wp.to[1])
						for h: Dictionary in mine:
							if Geometry2D.get_closest_point_to_segment(Vector2(h.pos[0], h.pos[1]), a, b).distance_to(Vector2(h.pos[0], h.pos[1])) > 30.0:
								continue
							var box := TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot))
							if Geometry2D.is_point_in_polygon((a + b) / 2.0, box) or range(4).any(func(k: int) -> bool: return Geometry2D.segment_intersects_segment(a, b, box[k], box[(k + 1) % 4]) != null):
								wall_hits.append("%s %s x %s" % [seed, wp.name, h.name])
				if float(town.hill) > 0.0:
					hills += 1
					for s: Dictionary in segs:  # streets lie on the slope, both ends
						for end: Array in [[s.from, s.y], [s.to, s.get("y2", s.y)]]:
							var g: float = land.height(end[0][0], end[0][1])
							if town.get("river", false) and _by_river(land, Vector2(end[0][0], end[0][1])):
								continue  # (where a street meets the river's channel a bridge carries it)
							if absf(g - float(end[1])) > 0.05:
								off_ground.append("%s %s end %.2f ground %.2f" % [seed, s.name, end[1], g])
				if town.plan == "grid" and segs.size() >= 6:  # streets a varying distance apart: grown, not a fixed lattice
					var axis := (Vector2(segs[0].to[0], segs[0].to[1]) - Vector2(segs[0].from[0], segs[0].from[1])).normalized()
					var offsets := {}
					for s: Dictionary in segs:
						var d := (Vector2(s.to[0], s.to[1]) - Vector2(s.from[0], s.from[1])).normalized()
						if absf(d.dot(axis)) > 0.99:
							offsets[roundi(axis.cross((Vector2(s.from[0], s.from[1]) + Vector2(s.to[0], s.to[1])) / 2.0 - c) / 2.0) * 2] = true
					var sorted: Array = offsets.keys()
					sorted.sort()
					for k in range(1, sorted.size()):
						if sorted[k] - sorted[k - 1] > 8:  # (a street's pieces wobble a metre or two: same street)
							grid_gaps.append(sorted[k] - sorted[k - 1])
		var at_home := {}
		for tag: String in houses_by_town:
			for h: Dictionary in houses_by_town[tag]:
				_keep(at_home, Vector2(h.pos[0], h.pos[1]), h)
		for person: Dictionary in w.people:  # (distance first: is_point_in_polygon said yes for a point 5 km away, 2026-12-04)
			var at := Vector2(person.home[0], person.home[1])
			for h: Dictionary in _round(at_home, at):
				if at.distance_to(Vector2(h.pos[0], h.pos[1])) < 9.0 and Geometry2D.is_point_in_polygon(at, TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot))):
					inside.append("%s %s in %s" % [seed, person.name, h.name])
	check(short.size() * 1000 <= towns_total, "every settlement (but one in a thousand: a city out of room) gets all its houses (%d towns) %s" % [towns_total, str(short.slice(0, 4))])
	check(overlaps.is_empty(), "no two houses overlap %s" % str(overlaps.slice(0, 4)))
	check(wings > 0 and wing_bad.is_empty(), "houses grow wings (%d: L, T and side shapes), none on a street or over a house %s" % [wings, str(wing_bad.slice(0, 4))])
	check(on_street.is_empty(), "no house stands on a street %s" % str(on_street.slice(0, 4)))
	check(bad_door.is_empty(), "every door opens onto its own street %s" % str(bad_door.slice(0, 4)))
	check(inside.is_empty(), "nobody's home spot is inside a house %s" % str(inside.slice(0, 4)))
	check(bad_names.is_empty(), "every settlement's streets have names %s" % str(bad_names.slice(0, 4)))
	check(bad_districts.is_empty(), "towns are cut into 2-8 named districts, every house in one %s" % str(bad_districts.slice(0, 4)))
	check(sizes.has("islet") and sizes.has("small") and sizes.has("medium") and sizes.has("large") and sizes.has("huge"), "islands come in every size, islet to huge %s" % str(sizes.keys()))
	check(templates.has("deserted") and templates.has("city"), "almost deserted islands and city islands both happen %s" % str(templates.keys()))
	check(ranks.size() == 4 and biggest >= 60, "settlements from hamlets to cities (%s, biggest %d houses)" % [str(ranks.keys()), biggest])
	check(walled > 0 and gateless.is_empty(), "walled towns happen (%d), every one with gates where roads leave %s" % [walled, str(gateless)])
	check(wall_hits.is_empty(), "no town wall runs through a house %s" % str(wall_hits.slice(0, 4)))
	check(hills > 0 and off_ground.is_empty(), "hill towns happen (%d); their houses and streets sit on the ground %s" % [hills, str(off_ground.slice(0, 4))])
	grid_gaps.sort()
	check(grid_gaps.size() >= 4 and float(grid_gaps[-1]) - float(grid_gaps[0]) > 6.0, "grid towns' streets are grown, unevenly spaced (gaps %s)" % str(grid_gaps.slice(0, 12)))
	check(plans.size() == 4, "all four plans happen: radial, grid, lane, cluster %s" % str(plans))
	check(not hamlet_plans.has("radial") and not hamlet_plans.has("grid"), "hamlets are lanes or clusters, never ring roads or grids %s" % str(hamlet_plans.keys()))
	check(kinds.size() == 5 and floors.has(1) and floors.has(2) and floors.has(3), "house types: huts to halls, one to three storeys %s %s" % [str(kinds.keys()), str(floors.keys())])

	# In the scene: the HUD shows the street you're standing on, as its sign names it.
	var gen: Node = main.get_node("Generated")
	var street: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.has("town"))[0]
	var mid := (Vector2(street.from[0], street.from[1]) + Vector2(street.to[0], street.to[1])) / 2.0
	check(gen.street_at(Vector3(mid.x, float(street.y), mid.y)).begins_with(street.street), "street_at names the street you're on (%s)" % gen.street_at(Vector3(mid.x, float(street.y), mid.y)))
	check(gen.street_at(Vector3(0, 0, 0)) == "" or gen.world.islands[0].template == "start", "off the streets it says nothing")
	gen.stream_props(mid, 100000)  # (towns are built round you: build this one, as walking there would)
	var sign := gen.find_child("Sign%s_0" % street.town, false, false)
	check(sign != null and sign.find_children("*", "Label3D", true, false).size() == 1, "each street has a name sign")
	var told: String = gen.directions(Vector3(mid.x + 300.0, 0, mid.y), Vector3(mid.x, float(street.y), mid.y))
	check(told.begins_with("on " + street.street), "directions name the street (%s)" % told)
	check(gen.directions(Vector3.ZERO, Vector3(5000, 0, 0)).begins_with("about 5000 metres"), "off the streets: a distance and a compass side")


## Things by 40 m squares; _round = what lies in the square of `p` and the eight round it.
func _keep(cells: Dictionary, p: Vector2, what: Variant) -> void:
	var key := Vector2i((p / 40.0).floor())
	if not cells.has(key):
		cells[key] = []
	cells[key].append(what)


func _round(cells: Dictionary, p: Vector2) -> Array:
	var out: Array = []
	var key := Vector2i((p / 40.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			out.append_array(cells.get(key + Vector2i(x, y), []))
	return out


func _streets_near(ways: Array, p: Vector2) -> Array:
	return ways.filter(func(s: Dictionary) -> bool: return Geometry2D.get_closest_point_to_segment(p, s.a, s.b).distance_to(p) < 40.0 + s.w)


## Within a few metres of a river's water (its channel and bank).
func _by_river(land: RefCounted, p: Vector2) -> bool:
	for k in 9:
		var q := p + (Vector2.from_angle(TAU * k / 8.0) * 5.0 if k < 8 else Vector2.ZERO)
		if land.water_at(q.x, q.y) > land.height(q.x, q.y):
			return true
	return false
