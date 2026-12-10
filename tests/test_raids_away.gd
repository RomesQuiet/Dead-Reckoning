extends "res://tests/test_base.gd"
## In the real world: a pirate you kill is one fewer for his crew, and crews raid islands you are nowhere near.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(30)
	var gen: Node = main.get_node("Generated")
	var raids: Node = load("res://src/view/raids.gd").new()
	gen.get_node("OrderShips").add_child(raids)
	raids.set_physics_process(false)
	var crew := {}
	for e: Dictionary in raids.moored(Vector3.ZERO, 400000.0):
		if e.members > 2:
			crew = e
	check(not crew.is_empty(), "a crew lies at some island")
	var before: int = gen.order.CrewMembers(int(crew.id))
	var hand: Node3D = main.get_tree().get_nodes_in_group("npc")[0]
	hand.set_meta("pirate_of", int(crew.id))
	hand.knocked_out = true
	hand.kill("pirates")
	check(gen.order.CrewMembers(int(crew.id)) == before - 1, "the crew is one short (%d -> %d)" % [before, before - 1])
	var happened: Array = []
	var day := 1
	while happened.is_empty() and day < 40:
		day += 1
		happened = raids.away(day, Vector3(999999, 0, 999999))
	check(not happened.is_empty(), "a crew raided somewhere while you were away: %s" % ("" if happened.is_empty() else happened[0].text))
	if not happened.is_empty():
		var i: int = happened[0].island
		var region: Dictionary = gen.ledger[gen.world.islands[i].get("id", "gen_%d" % i)]
		check(region.news.any(func(n: Dictionary) -> bool: return n.text == happened[0].text), "and that island's news has it")
