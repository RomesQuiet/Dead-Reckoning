extends "res://tests/test_base.gd"
## Headless: which stories a real world holds by itself (src/view/stories.gd), island by island, and what looking for them costs.
## Godot --headless --path . --script tests/probe_stories.gd        (DAYS=n first lets n game days pass, default 5)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var S: Node = root.get_node("Errands").stories
	S.set_process(false)
	var days := int(OS.get_environment("DAYS")) if OS.get_environment("DAYS") != "" else 5
	for k in days * 2:
		world.clock.minutes += 720.0
		gen.live()
	var kinds := {}
	var truths := {}
	var with := 0
	var towns := 0
	var worst := 0
	var land: Node = gen.get_node("Land")
	print("debts of 60 and more: %d" % get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.debts.values().any(func(d: Variant) -> bool: return float(d) >= 60.0)).size())
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		if isl.get("towns", []).is_empty():
			continue
		towns += 1
		land._past(i)  # (what went on here before you came)
		var t := Time.get_ticks_usec()
		var list: Array = S.sparks(isl.name)
		var t2 := Time.get_ticks_usec()
		var told: Array = []
		var most := 0
		for sp: Dictionary in list:
			var t3 := Time.get_ticks_usec()
			var s: Dictionary = S.story_of(sp)
			most = maxi(most, Time.get_ticks_usec() - t3)
			kinds[sp.spark] = int(kinds.get(sp.spark, 0)) + 1
			if not s.is_empty():
				told.append("%s (%s, %s)" % [s.title, sp.spark, s.motive])
				truths[s.truth] = int(truths.get(s.truth, 0)) + 1
		worst = maxi(worst, maxi(t2 - t, most))
		with += 1 if not told.is_empty() else 0
		print("%s: looked %.1f ms, casting at most %.1f ms: %s" % [isl.name, (t2 - t) / 1000.0, most / 1000.0, ", ".join(told)])
	print("after %d days: %d of %d islands have a story; events %s; truths %s; worst step %.1f ms" % [days, with, towns, kinds, truths, worst / 1000.0])
