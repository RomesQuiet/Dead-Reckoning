extends "res://tests/test_base.gd"
## ADR-005 ashore (2026-12-08, developer: "I haven't seen any marine officer"): the officers who are in their building
## today stand in its yard, by rank and name; a killed one stays dead; every ship class has its own look.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var console: Node = main.get_node("HUD/CheatConsole")
	var now: float = root.get_node("World").clock.minutes
	console.run("god; tp hq")
	var site: Dictionary = console._site("hq")
	var due: Array = gen.order.Ashore(int(site.island), now).filter(func(e: Dictionary) -> bool: return e.mode == "hq")
	check(due.any(func(e: Dictionary) -> bool: return e.post == "commander") and due.any(func(e: Dictionary) -> bool: return e.post == "admiral"),
		"the commander and the admirals are at the HQ (%d officers)" % due.size())
	gen.get_node("OrderShips").refresh(player.global_position)
	var seen: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.has_meta("unit"))
	check(seen.size() == due.size() and seen.all(func(n: Node) -> bool: return n.display_name.contains(" ") and n.faction == "navy"),
		"each of them is there in person, with rank and name (%d bodies, e.g. %s)" % [seen.size(), seen[0].display_name if seen else "-"])
	var strong := true
	for n: Node in seen:
		strong = strong and n.power > 4.0 and n.global_position.distance_to(Vector3(site.pos[0], site.y, site.pos[1])) < float(site.radius)
	check(strong, "inside the walls, and stronger than a soldier")
	var view: Node = gen.get_node("OrderShips")
	var team := func(id: int) -> Array: return get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.has_meta("soldier_of") and int(n.get_meta("soldier_of")) == id)
	var total := 0
	var behind := true
	for e: Dictionary in due:
		var men: Array = team.call(int(e.id))
		total += men.size()
		behind = behind and (men.is_empty() == (e.post == "commander"))
		for n: Node in men:
			behind = behind and n.global_position.distance_to(Vector3(site.pos[0], site.y, site.pos[1])) < float(site.radius)
	check(behind and total >= due.size() and total <= int(load("res://src/sim/order.gd").cfg().view.yard_max) + due.size(),
		"every officer but the commander has soldiers of his own in the yard (%d soldiers)" % total)
	var admiral: Array = due.filter(func(e: Dictionary) -> bool: return e.post == "admiral")
	if admiral:
		var id := int(admiral[0].id)
		var man: Node = team.call(id)[0]
		var had := int(gen.order.UnitInfo(id).crew)
		man.take_hit(1000000, man.global_position + Vector3(1, 0, 0), 0.0, "player")
		await wait(2)
		man.kill()
		check(int(gen.order.UnitInfo(id).crew) == had - 1, "a killed soldier is one fewer in that admiral's unit")
	if seen:
		var who: Node = seen.filter(func(n: Node) -> bool: return not team.call(int(n.get_meta("unit"))).is_empty())[0]
		var unit := int(who.get_meta("unit"))
		who.take_hit(1000000, who.global_position + Vector3(1, 0, 0), 0.0, "player")
		await wait(2)
		who.kill()
		check(who.dead and gen.order.Ashore(int(site.island), now).all(func(e: Dictionary) -> bool: return int(e.id) != unit), "a killed officer is dead in the world order too")
		view.refresh(player.global_position)
		await wait(2)
		check(not team.call(unit).is_empty(), "his soldiers don't vanish in front of you")
	# A fortress: its vice-admiral is there on his fortress days.
	var forts := 0
	var held := 0
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			if s.kind == "fortress":
				forts += 1
				held += 1 if gen.order.Ashore(int(s.island), now).any(func(e: Dictionary) -> bool: return e.post == "vice_admiral" and e.mode == "fortress") else 0
	check(held >= int(forts * 0.6), "most fortresses have their vice-admiral at home today (%d of %d)" % [held, forts])

	# Seven ship classes, seven looks.
	var Assets := load("res://src/view/assets.gd")
	var looks := {}
	for id: String in ["sloop", "cutter", "brig", "frigate", "warship", "galleon", "man_of_war"]:
		var s: Dictionary = Assets.slot("marine_" + id)
		looks[str([s.get("build"), s.get("livery"), s.get("length"), s.get("gun_decks")])] = true
		var holder := Node3D.new()
		main.add_child(holder)
		var model: Node3D = Assets.dress(holder, "marine_" + id, 1)
		var ports := holder.find_child("GunPorts", true, false)
		if int(s.get("gun_decks", 0)) > 0:
			check(model != null and ports != null and ports.multimesh.instance_count >= int(s.gun_decks) * 10, "%s has its gun decks (%d ports)" % [id, ports.multimesh.instance_count if ports else 0])
		holder.free()
	check(looks.size() == 7, "no two ship classes look the same (%d looks)" % looks.size())
