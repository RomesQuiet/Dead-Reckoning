extends "res://tests/test_base.gd"
## ADR-007: your name (10 at most), your own flag (raise, take down, one allegiance), it flies on your boat and in the
## HUD, the nickname comes only after a deed, word of it travels (information rule), and it is all saved.

const PirateName := preload("res://src/sim/pirate_name.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(30)
	# 1. The name
	check(PirateName.clean("Bartholomew the Great") == "Bartholome", "a long name is cut at 10 (%s)" % PirateName.clean("Bartholomew the Great"))
	check(PirateName.clean("  João  ") == "João" and PirateName.clean("O'Mal-ley") == "O'Mal-ley", "accents, ' and - stay; spaces around don't")
	check(PirateName.clean("123 !!") == "Sailor" and PirateName.clean(null) == "Sailor", "nothing usable = Sailor")
	# 2. A flag from parts; nonsense is refused
	var design := PirateName.flag({"pattern": "plain", "colors": ["#8b1a1a", "#151515", "#f2f2f2"], "emblem": "skull"})
	check(design.get("emblem") == "skull" and design.get("mark") == "#f2f2f2", "a chosen design gets a readable emblem colour")
	check(PirateName.flag({"pattern": "spiral", "colors": ["#8b1a1a", "#151515", "#f2f2f2"], "emblem": "skull"}).is_empty()
		and PirateName.flag({"pattern": "plain", "colors": ["red"], "emblem": "skull"}).is_empty() and PirateName.flag(7).is_empty(), "a nonsense design is refused")
	var nick := PirateName.nickname(design, "sink", 5)
	check(nick.split(" ").size() == 2 and (nick.begins_with("Red ") or nick.begins_with("Skull ")), "the nickname comes from the flag and the deed (%s)" % nick)
	# 3. Raising it: easy, no requirements; it flies on your boat
	check(player.flag_key() == "" and player.serving() == "", "a stranger flies nothing and serves nobody")
	gen._fly_flags(player)
	check(boat.get_node_or_null("Flag") == null, "...and their boat flies no flag")
	check(player.raise_flag(design), "anyone can raise a flag")
	gen._fly_flags(player)
	var key: String = player.flag_key()
	check(key.begins_with("player:") and boat.get_meta("flying", "") == key and boat.get_node_or_null("Flag") != null, "your boat flies your flag")
	var cloth: MeshInstance3D = boat.get_node("Flag")
	var mast: Vector3 = gen.mast_top(boat)
	var half: Vector2 = (cloth.mesh as QuadMesh).size / 2.0
	check(mast.y > 2.0 and absf(cloth.position.y + half.y - mast.y) < 0.05 and absf(cloth.position.z - half.x - mast.z) < 0.05,
		"the flag hangs from the top of the mast (mast %.2f m up, z %.2f)" % [mast.y, mast.z])
	check(gen.flag_design(key).emblem == "skull" and player.flags_known.has(key), "it is your design, and you know it")
	boat.apply_class("sloop", {})
	gen._fly_flags(player)
	check(boat.get_node_or_null("Flag") != null and boat.get_meta("flying", "") == key, "a new ship flies it too")
	check(player.bounty.get("navy", 0.0) == 0.0, "raising a flag alone puts no price on you")
	# 4. One allegiance
	player.join_faction("navy")
	check(not player.flag_up and player.flag_key() == "faction:navy" and player.serving() != "", "joining the Marines takes your flag down")
	var crew_id := ""
	for fid: String in gen.politics.factions:
		if gen.politics.factions[fid].kind == "pirates":
			crew_id = fid
	check(player.join_block(crew_id) != "" and player.join_block("navy") == "", "while you serve, nobody else takes you")
	check(player.raise_flag(design) and player.member_of.is_empty() and player.reputation.get("navy", 0.0) == -50.0, "raising your flag leaves the Marines: desertion (%d)" % int(player.reputation.get("navy", 0.0)))
	player.leave_service()
	player.strike_flag()
	player.pirate_crew = 3
	player.pirate_crew_name = "the salt gulls"
	check(player.join_block("navy") != "" and player.flag_key() != "", "a pirate in a crew can't also join the Marines, and flies the crew's flag")
	player.raise_flag(design)
	check(player.pirate_crew == -1, "raising your flag leaves the crew")
	# 5. The nickname: only after a deed, only under your flag
	player.strike_flag()
	player.deed_of_note("rob")
	check(player.nickname == "", "no flag up, no nickname")
	player.raise_flag(design)
	check(player.nickname == "" and player.title() == player.player_name, "no deed yet, no nickname")
	player.word = preload("res://src/sim/word.gd").empty()
	player.deed_of_note("rob")
	var first: String = player.nickname
	check(first != "" and player.title() == "\"%s\" %s" % [first, player.player_name], "the first deed names you: %s" % player.title())
	player.deed_of_note("sink")
	check(player.nickname == first, "and the name stays")
	# 6. Word travels
	var here: String = gen.island_on(player.global_position)
	var far := ""
	for isl: Dictionary in gen.world.islands:
		if Vector2(isl.pos[0] - player.global_position.x, isl.pos[1] - player.global_position.z).length() > 6000.0:
			far = isl.name
	check(here != "" and "nickname" in gen.known_at(here).members, "the island where it happened knows your name")
	check(far != "" and not "nickname" in gen.known_at(far).members, "an island 6+ km away hasn't heard yet (%s)" % far)
	# 7. Saved, and a broken save is harmless
	player.player_name = "Marta"
	var saved: Dictionary = player.save_state()
	player.player_name = "x"
	player.own_flag = {}
	player.flag_up = false
	player.nickname = ""
	player.load_state(saved)
	check(player.player_name == "Marta" and player.flag_up and player.own_flag.emblem == "skull" and player.nickname == first, "name, flag and nickname survive a reload")
	saved.own_flag = {"pattern": 3}
	player.load_state(saved)
	check(not player.flag_up and player.own_flag.is_empty(), "a hand-broken flag loads as no flag")
	# 8. The page: Cancel changes nothing, OK raises it
	var pause: Node = root.get_node("Pause")
	pause.open()
	pause._page("flag")
	await wait(2)
	pause._root.find_child("FlagCancel", true, false).pressed.emit()
	check(not player.flag_up, "Cancel raises nothing")
	pause._page("flag")
	await wait(2)
	var before: String = str(pause._draft)
	pause._root.find_child("Cycle_emblem", true, false).pressed.emit()
	check(str(pause._draft) != before, "the emblem button changes the design")
	var chosen: String = pause._draft.emblem
	pause._root.find_child("FlagOk", true, false).pressed.emit()
	check(player.flag_up and player.own_flag.emblem == chosen, "OK raises what you see")
	pause.close()
