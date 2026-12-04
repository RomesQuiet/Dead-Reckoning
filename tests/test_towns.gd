extends "res://tests/test_base.gd"
## Town plans (2026-12-04): many street plans, named streets and districts, houses of many sizes and storeys.
## Over many seeds: every house fits, none overlap each other or a street, every door faces its street, nobody's
## home spot is inside a house, and the plans/house types really vary. In the scene: the HUD names your street.

const WorldGen := preload("res://src/sim/worldgen.gd")
const TownPlan := preload("res://src/sim/town_plan.gd")
const Data := preload("res://src/sim/data.gd")


func run() -> void:
	var config := Data.load_json("res://data/worldgen.json")
	var plans := {}
	var kinds := {}
	var floors := {}
	var short: Array[String] = []
	var overlaps: Array[String] = []
	var on_street: Array[String] = []
	var bad_door: Array[String] = []
	var inside: Array[String] = []
	var bad_names: Array[String] = []
	var bad_districts: Array[String] = []
	var hamlet_plans := {}
	var towns_total := 0
	for seed in range(200, 225):
		var w := WorldGen.generate(seed, config, seed % 2 == 0)
		var houses_by_town := {}
		var streets_by_town := {}
		for p: Dictionary in w.props:
			if p.type == "path" and p.has("town"):
				if not streets_by_town.has(p.town):
					streets_by_town[p.town] = []
				streets_by_town[p.town].append(p)
		for isl: Dictionary in w.islands:
			for town: Dictionary in isl.towns:
				towns_total += 1
				var tag: String = town.streets_key
				var c := Vector2(town.pos[0], town.pos[1])
				plans[town.plan] = plans.get(town.plan, 0) + 1
				if town.get("kind", "town") == "hamlet":
					hamlet_plans[town.plan] = true
				var mine: Array = w.props.filter(func(p: Dictionary) -> bool: return p.type == "house" and String(p.name).begins_with("GenHouse%s_" % tag))
				houses_by_town[tag] = mine
				if mine.size() != int(town.houses):
					short.append("%s/%s: %d of %d (%s)" % [seed, tag, mine.size(), town.houses, town.plan])
				var segs: Array = streets_by_town.get(tag, [])
				var names := {}
				for s: Dictionary in segs:
					names[s.street] = true
				if names.size() != town.streets.size() or town.streets.is_empty():
					bad_names.append("%s/%s" % [seed, tag])
				if town.get("kind", "town") == "town" and int(town.houses) >= int(config.towns.district_min_houses) and not (town.districts.size() >= 2 and town.districts.size() <= 4):
					bad_districts.append("%s/%s: %d" % [seed, tag, town.districts.size()])
				var boxes: Array = []
				for h: Dictionary in mine:
					kinds[h.kind] = true
					floors[int(h.floors)] = true
					if town.districts.size() >= 2 and String(h.district) == "":
						bad_districts.append("%s %s has no district" % [seed, h.name])
					var p := Vector2(h.pos[0], h.pos[1])
					var box := TownPlan._corners(p, float(h.size[0]), float(h.size[2]), float(h.rot))
					for o: PackedVector2Array in boxes:
						if TownPlan._overlap(o, box):
							overlaps.append("%s %s" % [seed, h.name])
					boxes.append(box)
					if TownPlan._on_street(box, p, segs.map(func(s: Dictionary) -> Dictionary: return {"a": Vector2(s.from[0], s.from[1]), "b": Vector2(s.to[0], s.to[1]), "w": float(s.width)})):
						on_street.append("%s %s" % [seed, h.name])
					# The door (local +Z) looks onto its own street: a few metres out of it you're on that street.
					var out := p + Vector2(sin(deg_to_rad(h.rot)), cos(deg_to_rad(h.rot))) * (float(h.size[2]) / 2.0 + 5.0)
					var near := segs.filter(func(s: Dictionary) -> bool: return s.street == h.street).any(func(s: Dictionary) -> bool:
						return out.distance_to(Geometry2D.get_closest_point_to_segment(out, Vector2(s.from[0], s.from[1]), Vector2(s.to[0], s.to[1]))) < float(s.width) / 2.0 + 3.0)
					if not near:
						bad_door.append("%s %s (%s)" % [seed, h.name, town.plan])
		for person: Dictionary in w.people:
			var at := Vector2(person.home[0], person.home[1])
			for tag: String in houses_by_town:
				for h: Dictionary in houses_by_town[tag]:
					if Geometry2D.is_point_in_polygon(at, TownPlan._corners(Vector2(h.pos[0], h.pos[1]), float(h.size[0]), float(h.size[2]), float(h.rot))):
						inside.append("%s %s in %s" % [seed, person.name, h.name])
	check(short.is_empty(), "every settlement gets all its houses (%d towns) %s" % [towns_total, str(short.slice(0, 4))])
	check(overlaps.is_empty(), "no two houses overlap %s" % str(overlaps.slice(0, 4)))
	check(on_street.is_empty(), "no house stands on a street %s" % str(on_street.slice(0, 4)))
	check(bad_door.is_empty(), "every door opens onto its own street %s" % str(bad_door.slice(0, 4)))
	check(inside.is_empty(), "nobody's home spot is inside a house %s" % str(inside.slice(0, 4)))
	check(bad_names.is_empty(), "every settlement's streets have names %s" % str(bad_names.slice(0, 4)))
	check(bad_districts.is_empty(), "towns are cut into 2-4 named districts, every house in one %s" % str(bad_districts.slice(0, 4)))
	check(plans.size() == 4, "all four plans happen: radial, grid, lane, cluster %s" % str(plans))
	check(not hamlet_plans.has("radial") and not hamlet_plans.has("grid"), "hamlets are lanes or clusters, never ring roads or grids %s" % str(hamlet_plans.keys()))
	check(kinds.size() == 5 and floors.has(1) and floors.has(2) and floors.has(3), "house types: huts to halls, one to three storeys %s %s" % [str(kinds.keys()), str(floors.keys())])

	# In the scene: the HUD shows the street you're standing on, as its sign names it.
	var gen: Node = main.get_node("Generated")
	var street: Dictionary = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.has("town"))[0]
	var mid := (Vector2(street.from[0], street.from[1]) + Vector2(street.to[0], street.to[1])) / 2.0
	check(gen.street_at(Vector3(mid.x, float(street.y), mid.y)).begins_with(street.street), "street_at names the street you're on (%s)" % gen.street_at(Vector3(mid.x, float(street.y), mid.y)))
	check(gen.street_at(Vector3(0, 0, 0)) == "" or gen.world.islands[0].template == "start", "off the streets it says nothing")
	var sign := gen.find_child("Sign%s_0" % street.town, false, false)
	check(sign != null and sign.find_children("*", "Label3D", true, false).size() == 1, "each street has a name sign")
