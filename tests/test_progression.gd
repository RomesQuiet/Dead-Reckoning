extends "res://tests/test_base.gd"
## ADR-004 R1: experience from what you do, levels, stat points, and what each stat changes.

const Progression := preload("res://src/sim/progression.gd")
const Trade := preload("res://src/sim/trade.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(10)
	check(Progression.level_for(0) == 1 and Progression.level_for(Progression.need(2)) == 2 and Progression.need(3) > Progression.need(2), "levels: each one needs more XP than the last")
	var lv0: int = Progression.level_for(player.xp)
	for k in 3:
		player.gain_xp("job")
	check(Progression.level_for(player.xp) > lv0 and player.points >= 2, "jobs give XP; a level up gives stat points (level %d, %d points)" % [Progression.level_for(player.xp), player.points])
	var hp0: int = player.health.maximum
	check(player.raise_stat("toughness") and player.health.maximum == hp0 + int(Progression.cfg().effects.toughness), "Toughness raises your health (%d -> %d)" % [hp0, player.health.maximum])
	player.points = 1
	player.raise_stat("strength")
	check(Progression.damage_mult(player.stats) > 1.0 and not player.raise_stat("agility"), "Strength makes hits harder; no points left, no raise")
	# A fight you win gives XP.
	var gen: Node = main.get_node("Generated")
	var xp0: int = player.xp
	var foe: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if foe == null and not n.knocked_out and not n.sparring:
			foe = n
	foe.take_hit(9999, player.global_position, 0.0, "player")
	check(player.xp > xp0 and player.xp - xp0 == int(round(int(Progression.cfg().xp.knockout) * Progression.worth(foe.level(), Progression.level_for(xp0)))), "beat someone in a fight: +%d XP" % (player.xp - xp0))
	check(Progression.level_of_power(1.0) == 1 and Progression.level_of_power(4.0) == 2 and Progression.level_of_power(1450.0 * 0.6) > Progression.level_of_power(400.0 * 0.6), "a citizen is level 1, a soldier 2, an admiral above a vice-admiral")
	# Charisma: better prices.
	var items: Dictionary = root.get_node("Errands").items
	var region: Dictionary = gen.ledger.values()[0]
	check(Trade.price(items, "club", region, {}, 0.15) < Trade.price(items, "club", region, {}), "Charisma takes a share off shop prices")
	# Saved.
	var st: Dictionary = player.save_state()
	player.stats.toughness = 0
	player.xp = 0
	player.load_state(st)
	check(player.stats.toughness == 1 and player.xp == st.xp and player.health.maximum == hp0 + int(Progression.cfg().effects.toughness), "level, XP and stats survive a save + load")
	# The Character page lets you spend points.
	player.points = 1
	var pause: Node = root.get_node("Pause")
	if true:
		pause.open()
		pause._page("skills")
		var b: Button = pause._root.find_child("Raise_charisma", true, false)
		b.pressed.emit()
		pause._root.find_child("Learn", true, false).pressed.emit()
		check(player.stats.charisma == 1 and player.points == 0, "the Character page spends a point (Charisma %d)" % player.stats.charisma)
		pause.close()
