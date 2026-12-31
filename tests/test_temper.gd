extends "res://tests/test_base.gd"
## 2026-12-26: one clear temperament for everybody, and people who react to what happens in front of them.

const Temper := preload("res://src/sim/temper.gd")
const Traits := preload("res://src/sim/traits.gd")
const Chatter := preload("res://src/sim/chatter.gd")
const Talk := preload("res://src/view/talk.gd")
const Happenings := preload("res://src/view/happenings.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	# 1. Pure: everybody has one, they are spread out, and each speaks differently
	check(Temper.of({"aggression": 0.95}) == "hot" and Temper.of({"bravery": 0.05}) == "timid" and Temper.of({"greed": 0.95}) == "greedy", "what stands out decides")
	var count := {}
	for k in 600:
		var rng := RandomNumberGenerator.new()
		rng.seed = k
		var t := {}
		for n: String in Traits.ALL:
			t[n] = rng.randf()
		var id := Temper.of(Traits.complete(t, "p%d" % k, "fisher"))
		count[id] = int(count.get(id, 0)) + 1
	check(count.size() == 10 and count.values().max() < 200, "ten kinds of people, none of them everywhere (%s)" % str(count))
	for ev: String in Happenings.EVENTS:
		check(Talk.lines().get("ev_" + ev, []).size() >= 5, "lines for \"%s\" (%d)" % [ev, Talk.lines().get("ev_" + ev, []).size()])
	var own := 0
	for k in 200:
		var line := Chatter.pick(Talk.pool("ev_fight"), {"role": "", "traits": {}, "temper": "joker", "time": "", "weather": ""}, randf(), [])
		if line in ["And I thought today would be dull!", "Mind the furniture!"]:
			own += 1
	check(own > 130, "a merry one mostly says what only a merry one would (%d of 200)" % own)

	# 2. In the world: a man goes down in the square, and those who see it turn, act and speak, each their own way
	var gen: Node = main.get_node("Generated")
	await wait(200)
	var near: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.can_talk() and not n.name in ["StartBrute"] and n.global_position.distance_to(player.global_position) < 60.0)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	check(near.size() >= 6, "%d people about" % near.size())
	var at: Vector3 = player.global_position + Vector3(6, 0, 6)
	var tempers := ["hot", "timid", "kind", "joker", "grim"]
	for k in 5:
		var n: Node3D = near[k]
		n._temper = tempers[k]
		n.pastime.stop(n)
		n.global_position = player.global_position + Vector3(cos(k * 1.25), 0.2, sin(k * 1.25)) * 7.0
		n._set_action("idle")
		n.doing = "stroll"
	await wait(10)
	Happenings.forget()
	var said := Happenings.tell("gave_in", player.global_position + Vector3(0, 0, 1), "Bram Hale", true)
	check(said >= 2, "%d of them have something to say" % said)
	var heard := {}
	for f in 240:
		await wait(1)
		for k in 5:
			if near[k]._bubble_left > 0.0 and near[k]._bubble.text in Talk.lines().ev_gave_in.map(func(l: Variant) -> String: return l.t if l is Dictionary else l):
				heard[tempers[k]] = near[k]._bubble.text
	check(heard.size() >= 2, "said: %s" % str(heard))
	check(heard.keys().all(func(t: String) -> bool: return Temper.word(t) in near[tempers.find(t)].known), "and now you can tell what they are like")

	# 3. Later the island talks of it: not at once, and not elsewhere
	var one: Node3D = near[0]
	Happenings.talked = {one.island: [{"kind": "fight", "who": "Bram Hale", "at": float(root.get_node("World").clock.minutes)}]}
	check(Happenings.gossip(one) == "", "news needs a little time to go round")
	Happenings.talked[one.island][0].at -= 60.0
	check(Happenings.gossip(one) != "", "then they speak of it: %s" % Happenings.gossip(one))
	one.island = "Elsewhere"
	check(Happenings.gossip(one) == "", "on another island nobody knows")
	check(gen != null, "")
