extends "res://tests/test_base.gd"
## Nobody is set down on a roof, and a workplace stays where it is, one set for whoever works there (2026-12-27: baskets floated
## over a city, seven sets of them on one spot, laid out by strangers who had been put on a rooftop).


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(120)
	var gen: Node = main.get_node("Generated")
	var on_top := 0
	var asked := 0
	for b: Node3D in get_nodes_in_group("building"):
		if not b.has_meta("half") or b.global_position.distance_to(player.global_position) > 120.0:
			continue
		for off: Vector2 in [Vector2.ZERO, Vector2(1.5, 1.0), Vector2(-1.5, -1.0)]:
			asked += 1
			var at := Vector2(b.global_position.x, b.global_position.z) + off
			var spot: Vector3 = gen._free_spot(at)
			if spot != Vector3.INF and spot.y > gen.terrain.terrain.height(spot.x, spot.z) + 2.9:
				on_top += 1
	check(asked >= 6 and on_top == 0, "nobody is set down on a roof (%d spots asked, %d on top)" % [asked, on_top])
	var who: Node3D = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return str(n.name).begins_with("Bg_") or str(n.name).begins_with("Gen_"))[0]
	var Worksite: GDScript = preload("res://src/view/worksite.gd")
	var spot: Vector3 = who.global_position
	var site: Node3D = Worksite.at_work(who, "produce", spot, 0.0)
	await wait(2)
	check(is_instance_valid(site), "a workplace stands while they are there")
	who.get_parent().remove_child(who)
	await wait(3)
	check(is_instance_valid(site) and site.is_inside_tree(), "and still stands there when they have gone: things don't vanish with people (ADR-023)")
	var next: Node3D = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return str(n.name).begins_with("Bg_") or str(n.name).begins_with("Gen_"))[0]
	check(Worksite.at_work(next, "produce", spot, 0.0) == site, "the next one to work there uses the same place, no second set on the same spot")
	Worksite.tidy(spot + Vector3(60, 0, 0))
	await wait(2)
	check(is_instance_valid(site), "near you it is never cleared away")
	Worksite.tidy(spot + Vector3(300, 0, 0))
	await wait(2)
	check(not is_instance_valid(site), "only far from you")
	who.free()
