extends "res://tests/test_base.gd"
## 2026-12-26 (developer: "NPCs don't understand the world around them while combating, they also don't have their specific
## style"): styles, taking turns, no blow through a friend, no step off an edge, the kick at the edge, eyes for a heavy
## blow, a blow that lands when its motion lands; and the keys: parry on Q, dodge on Ctrl.

const Fighter := preload("res://src/view/npcs/fighter.gd")
const Combat := preload("res://src/sim/combat.gd")


func _has_key(action: String, key: Key) -> bool:
	return InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == key)


func run() -> void:
	check(_has_key("block", KEY_Q) and _has_key("dodge", KEY_CTRL) and not _has_key("dodge", KEY_Q) and not _has_key("block", KEY_C), "parry on Q, dodge on Ctrl")

	# 1. Styles: by what they hold and who they are, always the same for the same person
	var hot := {"aggression": 0.9, "pride": 0.3}
	var seen := {}
	for c: Array in [["pistol", "pistol", "pirate", 4.0], ["", "", "farmer", 1.0], ["", "", "thug", 2.0], ["", "", "brute", 20.0], ["knife", "knife", "pirate", 4.0], ["cutlass", "cutlass", "soldier", 4.0], ["cutlass", "cutlass", "pirate", 4.0], ["sabre", "sabre", "captain", 12.0]]:
		var s := Fighter.style_of(c[0], c[1], c[2], {"aggression": 0.2} if c[2] == "farmer" else hot, c[3], "Jack")
		check(Fighter.cfg().styles.has(s), "%s with %s fights as: %s" % [c[2], c[1] if c[1] != "" else "bare hands", s])
		seen[s] = true
	check(seen.size() == 8, "eight different ways to fight (%d)" % seen.size())
	var rig_clips := PackedStringArray()
	for s: String in Fighter.cfg().styles:
		for b: Array in Fighter.cfg().styles[s].blows:
			if not load("res://src/bridge/PersonBridge.cs").new().Has(b[0]):
				rig_clips.append(b[0])
	check(rig_clips.is_empty(), "every blow has a motion (%s)" % ", ".join(rig_clips))

	await remove_npcs(["Brawler", "BrawlerFarIsland", "Rook", "Tess"])
	var them: Array[CharacterBody3D] = [main.get_node("Brawler"), main.get_node("BrawlerFarIsland"), main.get_node("Rook"), main.get_node("Tess")]
	player.global_position = Vector3(0, 0, 0)
	player.health.maximum = 100000
	player.health.current = 100000
	for i in them.size():
		var n := them[i]
		n.global_position = Vector3(sin(i * 1.2 - 1.8), 0, -cos(i * 1.2 - 1.8)) * 4.0
		n._home = n.global_position
		n.weapon = "cutlass"
		n.hunts = true
		n._stats.max_health = 1000
		n.health.maximum = 1000
		n.health.current = 1000

	# 2a. While you are new to it (level 1, 2) they come one at a time
	var at_first := 0
	for k in 40:
		await wait(6)
		at_first = maxi(at_first, them.filter(func(n: Node) -> bool: return n._windup_left > 0.0).size())
	check(at_first == 1, "a beginner is struck at by one at a time (%d)" % at_first)
	player.xp = 100000

	# 2. They take turns: never more than two at you at once, though all four want to; and all four get their turn
	var most := 0
	var swung := {}
	var nearest_pair := INF
	for k in 90:
		await wait(6)
		var now := 0
		for n in them:
			if n._windup_left > 0.0:
				now += 1
				swung[n.name] = true
		most = maxi(most, now)
		if k > 30:
			for a in them:
				for b in them:
					if a != b:
						nearest_pair = minf(nearest_pair, a.global_position.distance_to(b.global_position))
	check(most >= 1 and most <= 2, "at most two strike at once (%d)" % most)
	check(swung.size() >= 3, "but the others get their turn (%d of 4)" % swung.size())
	check(nearest_pair > 0.55, "and they don't stand in each other (%.2f m)" % nearest_pair)

	# 3. Nobody strikes through a friend
	for n in them:
		n.set_physics_process(false)
		n.global_position = Vector3(30, 0, 30)
	var one := them[0]
	var two := them[1]
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	one.global_position = Vector3(0, 0, -4)
	two.global_position = Vector3(0, 0, -2)
	await wait(3)
	check(one._fighter().friend_between(player), "a friend in the line is seen")
	two.global_position = Vector3(3, 0, -2)
	await wait(3)
	check(not one._fighter().friend_between(player), "and one beside it is not in the way")

	# 4. The edge: they don't walk off it, and they kick you off it
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 0.5, 6)
	cs.shape = box
	deck.add_child(cs)
	deck.add_to_group("walkable")
	main.add_child(deck)
	deck.global_position = Vector3(0, 12, -80)
	player.global_position = Vector3(0, 12.3, -82.4)  # at the far edge
	one.global_position = Vector3(0, 12.3, -80.9)
	one.set_physics_process(true)
	one._stats.traits.aggression = 0.9
	await wait(8)
	var f: Fighter = one._fighter()
	check(f.drop_at(player.global_position + Vector3(0, 0, -1.9)) and not f.drop_at(Vector3(0, 12.3, -80)), "they see where the deck ends")
	var kicks := 0
	for k in 12:
		f.strike(player, 1.5, Vector3(0, 0, -1))
		kicks += int(one._attack_kind == "shove")
		one._windup_left = 0.0
		f.left_in_chain = 0
	check(kicks >= 7, "somebody at the edge of a deck gets kicked off it (%d of 12)" % kicks)
	one._attack_kind = "punch"
	player.global_position = Vector3(0, 0, 0)  # you are gone: they may pace about, but not off the deck
	one.foe = null
	await wait(6)
	check(f._tread(Vector3(0, 0, 3), Vector3(0, 0, 1)).length() >= 0.0 and f.bad(Vector3(0, 12.3, -76.0)), "a step off it is no step")
	deck.free()

	# 5. A heavy blow is stepped out of (by those who are quick), a blow lands when its motion lands
	one.global_position = Vector3(0, 0, -2.4)
	one.weapon = "knife"
	one._stats.traits.cunning = 1.0
	one.set_physics_process(false)
	await wait(3)
	var hops := 0
	for k in 20:
		f.hop_left = 0.0
		f._seen_blow = false
		one.breath = 100.0  # (nobody hops twenty times running: law 6, they tire too)
		one.winded = false
		player._heavy_left = 0.3
		player._attack_recent_left = 0.5
		f.pick()
		f._watch(player, 2.4, Vector3(0, 0, 1), 0.016)
		hops += int(f.hop_left > 0.0)
	check(f.style == "cutthroat" and hops >= 8, "a cutthroat steps out of a heavy blow (%d of 20)" % hops)
	player._heavy_left = 0.0
	if one._rig:
		var body: Node = one._rig.body
		var at: float = body.Lands("sword_regular_b")
		check(at > 0.08 and at < 0.56, "the blow in a motion is found (%.2f s)" % at)
	print("lands: ", ["punch_jab", "punch_cross", "melee_hook", "kick_front", "kick_side", "sword_regular_a", "sword_regular_b", "sword_regular_c", "sword_attack", "spear_thrust", "dagger_stab", "two_handed_overhead_slam"].map(func(c: String) -> String: return "%s %.2f" % [c, one._rig.body.Lands(c)]))
