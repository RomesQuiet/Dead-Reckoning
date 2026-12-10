extends "res://tests/test_base.gd"
## What people say about you comes only from the news that reached their island (info rule).


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(30)
	_standing()


func _standing() -> void:
	var Talk := load("res://src/view/talk.gd")
	var gen: Node = main.get_node_or_null("Generated")
	var who: Node = null
	for n in get_nodes_in_group("npc"):
		if gen and n.name.begins_with("Gen_"):
			who = n
			break
	if who == null:
		check(false, "a generated person to ask")
		return
	var island: String = gen.island_of(who)
	var before: Dictionary = gen.known
	gen.known = {}
	check(Talk.standing(who) == "", "nobody told them anything: nothing to say about you")
	gen.known = {island: {"rep": {}, "bounty": {"navy": 50}, "members": []}}
	check(Talk.standing(who) == "rep_wanted", "word of a bounty reached them")
	gen.known = {"Somewhere Else": {"rep": {}, "bounty": {"navy": 50}, "members": []}}
	check(Talk.standing(who) == "", "news that only reached another island is not known here")
	gen.known = {island: {"rep": {"navy": -20}, "bounty": {}, "members": []}}
	check(Talk.standing(who) == "rep_bad", "a bad name travels")
	gen.known = before
