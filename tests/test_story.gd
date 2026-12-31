extends SceneTree
## Pure test of the story generator (src/sim/story.gd + data/stories.json): thousands of stories played to the end by a robot with a
## coin to toss. Godot --headless --path . --script tests/test_story.gd        (LOUD=n prints n of them, as you'd read them)
const Story := preload("res://src/sim/story.gd")

const ROLES := ["fisher", "farmer", "navigator", "weaver", "woodcutter", "miner", "trader", "thug", "soldier", "hermit"]
const FIRST := ["Ada", "Bram", "Cole", "Dina", "Edda", "Finn", "Greta", "Hugo", "Iris", "Jory", "Kaia", "Lorn", "Mina", "Nils", "Orla", "Pell"]
const LAST := ["Marlow", "Reed", "Voss", "Tarn", "Holm", "Quill"]
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + message)
	failed = failed or not ok


func folk(rng: RandomNumberGenerator, island: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		var t := {}
		for k: String in ["bravery", "aggression", "kindness", "curiosity", "greed", "honesty", "loyalty", "pride"]:
			t[k] = rng.randf()
		out.append({"id": "%s_%d" % [island, i], "name": "%s %s" % [FIRST[(i + rng.randi() % 3 * 5) % FIRST.size()], LAST[rng.randi() % LAST.size()]], "role": ROLES[rng.randi() % ROLES.size()], "island": island,
			"woman": rng.randf() < 0.5, "traits": t, "coins": rng.randf_range(20, 900), "street": ["Hill Road", "Tar Lane", "Saint's Steps", ""][rng.randi() % 4], "likes": rng.randf_range(-30, 30), "owes": 0.0})
	return out


func facts(k: int, spark: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([k, "facts"])
	var all := folk(rng, "Homay", rng.randi_range(9, 30))
	var there := folk(rng, "Farrow Key", 8)
	var f := {"giver": all[0], "folk": all, "abroad": ["Farrow Key", there], "crew": {}, "words": {"thing": "my father's compass", "good": "timber", "dead": "Tom Marlow", "power": "the Crown", "rel": "sister"}}
	if spark == "buttons":
		f.debtor = all[2]
		f.words.merge({"debtor": all[2].name, "owed": "140"})
	if spark in ["raid", "stolen", "cargo", "ruin", "sunk", "wreckage", "drift", "turned", "payer"] or spark == "kill" and k % 2 == 0:
		f.crew = {"id": 7, "name": "the Bone Pirates", "captain": "Sel Varga"}
	if spark == "kin":
		f.kin = there[3]
	return f


## Plays one to the end. Returns {story, scenes, text}.
func play(k: int, spark: String, deaths := false) -> Dictionary:
	var s := Story.begin(spark, facts(k, spark), hash([k, spark]))
	if s.is_empty():
		return {}
	s.v.merge({"where": "last seen off Homay", "spot": "the quay", "place": "the Crooked Oak", "sum": "120"})
	var rng := RandomNumberGenerator.new()
	rng.seed = k
	var said: Array = ["== %s  [%s / %s / %s]" % [s.title, s.spark, s.truth, s.motive], s.open]
	var gone: Array = []
	var kinds: Array = []
	var acts := 0
	var rounds := 0
	for step in 40:
		if deaths and rng.randf() < 0.06:
			var who: String = ["witness", "herring", "culprit", "giver", "crew", "ally", "contact"][rng.randi() % 7]
			if not who in gone and (s.cast.has(who) or who == "crew" and not s.crew.is_empty()) and not (who == "culprit" and s.truth != "hand") and not (who == "giver" and s.truth == "giver"):
				gone.append(who)
				for r: String in s.cast:
					if who != "crew" and s.cast[r].get("id", "") == s.cast[who].get("id", "?") and not r in gone:
						gone.append(r)
				said.append("   !! " + Story.turn(s, who))
		var sc := Story.next(s, gone)
		if sc.is_empty():
			break
		kinds.append(sc.id)
		said.append("-- %d.%d %s [%s] %s\n   = %s" % [s.act, s.n, sc.id, sc.do, sc.why, sc.goal])
		if sc.do in ["search", "break", "loot", "dive", "free", "walk", "chase", "burn", "sting", "fight", "ambush", "tail", "sea", "escort"]:
			acts += 1
		elif sc.id in ["accuse", "any_clue", "wrong_day"]:  # (a robot that guesses goes round and round here)
			rounds += 1
		var how := ""
		if sc.has("seen") and rng.randf() < 0.3:
			how = "seen"
		elif sc.has("fled") and rng.randf() < 0.3:
			how = "fled"
		elif sc.has("killed") and rng.randf() < 0.3:
			how = "killed"
		if sc.do == "sea" and rng.randf() < 0.4:
			how = "beat"
		if sc.has("lost") and rng.randf() < 0.3:
			how = "lost"
		elif sc.do == "break" and rng.randf() < 0.4:
			how = "seen"
		elif sc.do == "sting" and s.truth != "hand":
			how = "nobody"
		said.append("   " + str(sc.get(how, sc.say)))
		var list: Array = Story.choices(s) if how != "beat" else []
		var c := {}
		if not list.is_empty():
			c = list[rng.randi() % list.size()]
			if c.has("ask"):
				var them := Story.faces(s)
				c = them[rng.randi() % them.size()]
			said.append("   > " + c.t)
			if c.has("id"):
				c.merge(Story.accuse(s, c))
			if c.has("say"):
				said.append("   " + c.say)
		Story.done(s, c, how)
	var e := Story.ending(s)
	said.append("== THE END: %s. %s" % [e.title, e.text])
	return {"story": s, "scenes": kinds, "acts": acts, "rounds": rounds, "text": "\n".join(said), "end": e.id}


func run() -> void:
	var loud := int(OS.get_environment("LOUD")) if OS.get_environment("LOUD") != "" else 0
	var ends := {}
	var openings := {}
	var routes := {}
	var truths := {}
	var motives := {}
	var used := {}
	var lengths: Array = []
	var bad: Array = []
	var none := 0
	var made := 0
	var one_mark := 0
	var talk_only: Array = []
	var share := 0.0
	for spark: String in Story.book().sparks:
		for k in (400 if spark == "kin" else 100):
			var r := play(k, spark, k % 3 == 2)
			if r.is_empty():
				none += 1
				continue
			made += 1
			share += float(r.acts) / maxf(r.scenes.size() - r.rounds, 1.0)
			var s: Dictionary = r.story
			if not s.over:
				bad.append("never ends: " + str(r.scenes))
			for mark: String in ["{", "}", "  "]:
				if r.text.replace("  [", " [").replace("\n   ", "\n").contains(mark):
					bad.append("%s in %s" % [mark, r.text.substr(maxi(r.text.find(mark) - 60, 0), 130)])
			if k % 3 != 2:
				lengths.append(r.scenes.size())
			ends[r.end] = int(ends.get(r.end, 0)) + 1
			truths[s.truth] = int(truths.get(s.truth, 0)) + 1
			motives[s.motive] = int(motives.get(s.motive, 0)) + 1
			openings[s.open] = true
			routes[str(r.scenes)] = true
			for id: String in r.scenes:
				used[id] = int(used.get(id, 0)) + 1
			if k < 1 and loud > 0 or loud > 1 and k < loud:
				print(r.text, "\n")
			if s.truth == "hand":  # solvable: every clue true of the one who did it, each other suspect ruled out by at least one
				var mine: Array = Story.marks(s.cast.culprit)
				if not s.clues.all(func(c: Array) -> bool: return c in mine):
					bad.append("a false clue")
				for role: String in ["herring", "other"]:
					if s.clues.all(func(c: Array) -> bool: return c in Story.marks(s.cast[role])):
						one_mark += 1
	lengths.sort()
	print("made %d, not possible %d; scenes min %d, median %d, max %d" % [made, none, lengths[0], lengths[lengths.size() / 2], lengths[-1]])
	print("truths %s\nmotives %s\nends %s\nscenes %s" % [truths, motives, ends, used])
	check(bad.is_empty(), "every story ends, every blank is filled (%d bad) %s" % [bad.size(), str(bad.slice(0, 4))])
	check(lengths[lengths.size() / 2] >= 9 and lengths[0] >= 5, "they are long (median %d scenes)" % lengths[lengths.size() / 2])
	check(share / made > 0.5, "more than half of what you do is not talk (%.0f%%)" % (100.0 * share / made))
	check(one_mark == 0, "the clues always leave one name")
	var silent: Array = Story.book().scenes.keys().filter(func(k: String) -> bool: return Story.book().scenes[k].do == "fight" and not Story.book().scenes[k].has("killed"))
	check(silent.is_empty(), "every fight has words for when they die of it (law 11) %s" % str(silent))
	check(routes.size() > made * 8 / 10, "hardly two run the same way (%d ways in %d stories)" % [routes.size(), made])
	var never: Array = Story.book().scenes.keys().filter(func(i: String) -> bool: return not used.has(i) and i != "runaway")
	check(never.is_empty(), "every scene is used (%s never)" % str(never))
	var lost: Array = Story.book().endings.map(func(e: Dictionary) -> String: return e.id).filter(func(i: String) -> bool: return not ends.has(i))
	check(lost.is_empty(), "every ending can be reached (%s never)" % str(lost))
	check(play(5, "raid").text == play(5, "raid").text, "same world, same choices: the same story")
	print("RESULT: " + ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)
