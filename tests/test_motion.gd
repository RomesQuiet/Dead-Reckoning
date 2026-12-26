extends "res://tests/test_base.gd"
## People move like people (2026-12-25): legs match the ground, nothing snaps, hands and lips go with the words, eyes
## look at what matters; they sit, chat and work at real places, step out of your way, sleep indoors. And cloth gets the wind.

const Manner := preload("res://src/view/people/manner.gd")
const Looks := preload("res://src/view/people/looks.gd")
const Cloth := preload("res://src/view/cloth.gd")
const Pastime := preload("res://src/view/pastime.gd")


func run() -> void:
	# --- who they are shows in how they walk and stand
	var brisk := Manner.new("Gen_3", {"energy": 1.0})
	var slow := Manner.new("Gen_3", {"energy": 0.0})
	check(brisk.pace(0.0, 0.0, 12.0) > slow.pace(0.0, 0.0, 12.0) * 1.2 and slow.pace(1.0, 0.0, 12.0) > slow.pace(0.0, 0.0, 12.0) * 1.2, "the restless walk briskly, the slow amble, and everyone hurries in the rain")
	check(slow.pace(0.0, 0.4, 12.0) < slow.pace(0.0, 0.0, 12.0), "and slows down going uphill")
	check(brisk.gait(0.8, 12.0) == "walk_injured" and Manner.new("a", {"pride": 0.9}).gait(0.0, 12.0) == "walk_cool" and Manner.new("a", {}, "", 0.9).gait(0.0, 12.0) == "walk_sore", "the hurt limp, the proud swagger, the old take their time")
	var glad: Array = brisk.face(60.0, false, false, true, 0.0)
	var cross: Array = brisk.face(-60.0, false, false, false, 0.0)
	check(glad[0] > 0.3 and glad[2] == 0.0 and cross[0] == 0.0 and cross[2] > 0.4, "a friend's face smiles, an enemy's doesn't")
	# --- everyone looks like themselves, always the same, and nobody like anybody else
	var a := Looks.person("Mara Quill", {"role": "fisher", "female": true})
	check(a == Looks.person("Mara Quill", {"role": "fisher", "female": true}), "the same person looks the same every time")
	var seen := {}
	for i in 60:
		seen[JSON.stringify(Looks.person("Person %d" % i, {"role": "fisher"}).shape)] = true
	check(seen.size() == 60, "60 fishers, 60 different people (%d)" % seen.size())

	# --- one body, by hand
	var stage := Node3D.new()
	root.add_child(stage)
	var rig: RefCounted = load("res://src/view/rig.gd").attach(stage, Looks.person("Test Walker", {}))
	var body: Node3D = rig.body
	body.Asleep = true  # (only our own steps)
	rig.move(Vector3(0, 0, -1.4), 0.0)
	for i in 60:
		body.StepNow(1.0 / 60.0)
	check(rig.playing() == "move", "walking when they move (%s)" % rig.playing())
	var low := INF
	var high := -INF
	var jump := 0.0
	var last: Vector3 = body.BoneAt("hand_r")
	for i in 90:
		body.StepNow(1.0 / 60.0)
		low = minf(low, body.BoneAt("ball_l").y)
		high = maxf(high, body.BoneAt("ball_l").y)
		jump = maxf(jump, body.BoneAt("hand_r").distance_to(last))
		last = body.BoneAt("hand_r")
	check(high - low > 0.05 and low > -0.05 and low < 0.06, "the foot lifts and comes down on the ground (%.2f to %.2f)" % [low, high])
	rig.move(Vector3.ZERO, 0.0)
	for i in 50:
		body.StepNow(1.0 / 60.0)
		jump = maxf(jump, body.BoneAt("hand_r").distance_to(last))
		last = body.BoneAt("hand_r")
	check(rig.playing() != "move" and jump < 0.09, "they come to a stop without a jerk (the hand never jumps more than %.3f m a frame)" % jump)
	rig.look_at(Vector3(4, 1.6, -4))
	for i in 60:
		body.StepNow(1.0 / 60.0)
	var nose: Vector3 = body.Bones.global_transform.basis * body.Bones.get_bone_global_pose(body.Bones.find_bone("Head")).basis * Vector3(0, 0, 1)
	check(nose.x > 0.35, "their head turns to what they look at (%.2f)" % nose.x)
	rig.say(1.5)
	var open := 0.0
	for i in 40:
		body.StepNow(1.0 / 60.0)
		open = maxf(open, body.FaceNow()[2])
	check(open > 0.12, "lips move while they speak (%.2f)" % open)
	rig.stance("Blocking")
	rig.move(Vector3(0, 0, -1.4), 0.0)
	for i in 60:
		body.StepNow(1.0 / 60.0)
	check(rig.playing() == "move" and body.BoneAt("hand_r").y > 0.84, "a guard is held up while the legs walk on (%.2f)" % body.BoneAt("hand_r").y)
	rig.stance("")
	rig.move(Vector3.ZERO, 0.0)
	rig.once("Death_A")
	for i in 240:
		body.StepNow(1.0 / 60.0)
	check(body.BoneAt("Head").y < 0.45, "someone who falls ends on the ground (head at %.2f)" % body.BoneAt("Head").y)
	stage.free()

	# --- in the world
	await wait(30)
	var npc: Node3D = get_first_node_in_group("npc")
	npc.set_physics_process(true)
	player.global_position = npc.global_position + Vector3(2.5, 0, 0)
	await wait(20)
	var late := 0
	while npc._rig == null and late < 120:  # (bodies are made one a step, on worker threads)
		late += 1
		await wait(1)
	check(npc._rig != null, "%s has a body (%d steps later)" % [npc.name, late])
	if npc._rig == null:
		return
	npc._rig.body.Quit()
	npc.pastime.stop(npc)
	npc.say_line("A fair wind today, and the tide with it.", 5.0)
	await wait(3)
	check(npc._rig != null and npc._rig.playing().contains("talk") or npc.velocity.length() > 0.3, "their hands move while they speak (%s)" % (npc._rig.playing() if npc._rig else "no body"))
	check(npc.attention.eyes(npc).is_finite(), "and they look at you while they say it")
	npc.attention.left = 0.0
	npc.attention._again = 99.0
	check(not npc.attention.eyes(npc).is_finite() or npc.pastime.kind != "", "then they go back to their own business")
	# a step out of your way
	var people := get_nodes_in_group("npc")
	var one: Node3D = people[0]
	var two: Node3D = people[1]
	two.global_position = one.global_position + Vector3(4, 0, 0)
	one._set_action("idle")
	player.global_position = one.global_position + Vector3(1.2, 0, 0)
	player.velocity = Vector3(-3, 0, 0)
	one.attention.think(one, 0.5, player)
	check(one.attention.aside != Vector3.ZERO and absf(one.attention.aside.x) < 0.3, "you walk at them: they step to the side %s" % str(one.attention.aside))
	player.velocity = Vector3.ZERO
	player.global_position = one.global_position + Vector3(0, 0, 60)
	one.attention.aside = Vector3.ZERO
	# somebody in the way: round them, not through them
	one._be_counted()
	two.global_position = one.global_position + Vector3(0.02, 0, -1.2)
	two._be_counted()
	await wait(2)
	var ways: Array = []
	one._push = 0.0
	for k in 3:  # (worked out every third step: within three they have it)
		await physics_frame
		one._crowd = {Vector2i(floori(one.global_position.x / 4.0), floori(one.global_position.z / 4.0)): [one, two], Vector2i(floori(two.global_position.x / 4.0), floori(two.global_position.z / 4.0)): [one, two]}
		ways.append(one._around(Vector3(0, 0, -1.4)))
	ways.sort_custom(func(a: Vector3, b: Vector3) -> bool: return absf(a.x) > absf(b.x))
	var round: Vector3 = ways[0]
	check(absf(round.x) > 0.4 and round.z < 0.0 and absf(round.length() - 1.4) < 0.01, "they walk round someone standing in the way %s" % str(round))
	# a seat taken is nobody else's; a chat is two who face each other, one talks while the other listens
	var bench := Node3D.new()
	bench.set_meta("use", "seat")
	bench.add_to_group("spot")
	main.add_child(bench)
	bench.global_position = one.global_position
	one.doing = "stroll"
	two.doing = "stroll"
	one.pastime.start_sit(one, bench, 20.0)
	check(one.pastime.spot.distance_to(bench.global_position) > 0.25 and not Pastime.is_free(bench), "they step up to the front of a bench, and the place is taken")
	one.global_position = one.pastime.spot
	one.rotation.y = one.pastime.yaw
	one._rig.move(Vector3.ZERO, one.rotation.y)
	one._rig.body.Snap(one.rotation.y)
	one.pastime.think(one, 0.5, true, 12.0)
	check(one.pastime.seated and one.pastime.pose(one).begins_with("sit") and Vector2(one.global_position.x - bench.global_position.x, one.global_position.z - bench.global_position.z).length() < 0.02, "then sit down on it (%s)" % one.pastime.pose(one))
	one.pastime.stop(one)
	check(Pastime.is_free(bench) and not one.pastime.seated and one.global_position.distance_to(bench.global_position) > 0.3, "getting up frees it, and leaves them standing before it")
	one.pastime.start_chat(one, two, 10.0)
	var apart: float = one.pastime.spot.distance_to(two.pastime.spot)
	check(two.pastime.partner == one and apart > 1.0 and apart < 1.6, "two stop for a chat, a pace apart (%.2f m)" % apart)
	for p: Node3D in [one, two]:
		p.global_position = p.pastime.spot
	one.pastime.think(one, 0.5, true, 12.0)
	check(one.pastime.speaker() != null and one.pastime.pose(one) != two.pastime.pose(two) and (one.pastime.pose(one) + two.pastime.pose(two)).contains("listen"), "one talks while the other listens (%s, %s)" % [one.pastime.pose(one), two.pastime.pose(two)])
	one.pastime.think(one, 0.5, false, 12.0)
	check(one.pastime.kind == "", "something more pressing ends it")
	two.pastime.stop(two)
	bench.queue_free()
	# work: at a small workplace of their trade, the tool in their hand, put away after
	one.produces = "timber"
	one.role = "woodcutter"
	one.doing = "work"
	one._set_action("idle")
	one.pastime._rest = 0.0
	one.pastime.think(one, 0.5, true, 12.0)
	check(one._in_hand() == "axe" and one.pastime._site != null and one.pastime._site.get_child_count() > 2, "a woodcutter works at a block, axe in hand")
	one.doing = "stroll"
	one.pastime.think(one, 0.5, false, 12.0)
	check(one._in_hand() == "" and one.pastime._site == null, "and puts it all away after")
	# a shot: everyone near starts, each after their own moment
	one.attention.startle(one, "shot", one.global_position + Vector3(20, 0, 0), null)
	two.attention.startle(two, "shot", one.global_position + Vector3(20, 0, 0), null)
	check(one.attention._starting > 0.1 and absf(one.attention._starting - two.attention._starting) > 0.001, "a shot startles them, each in their own time (%.2f s, %.2f s)" % [one.attention._starting, two.attention._starting])

	# the air: gusts drift with the wind, and a small change of wind must never make the cloth jump (developer, 2026-12-26:
	# "a regular moving, and it isn't by the wind": waves used to run on TIME x wind, hundreds of turns off after each change)
	Cloth.blow(Vector2(0.5, 0.0), 0.016)
	var before: Vector3 = Cloth._air
	Cloth.blow(Vector2(0.55, 0.0), 0.016)
	var step: Vector3 = Cloth._air - before
	check(Cloth.wind == Vector2(0.55, 0.0) and absf(step.x - 0.55 * 12.0 * 0.016) < 0.001 and step.y == 0.0, "the gusts travel with the wind (%.3f m in a frame)" % step.x)
	check(step.z > 0.0 and step.z < 0.12, "a change of wind only changes how fast the cloth flutters, it never jumps (%.3f)" % step.z)
	for f: String in ["cloth", "grass", "blades", "flora", "leaves", "bark", "people/cloth"]:
		var code := FileAccess.get_file_as_string("res://src/view/%s.gdshader" % f)
		check(not code.contains("TIME"), "%s moves by the air, not by the clock" % f)
	check(player._model.find_child("Cape", true, false) == null, "no capes (developer, 2026-12-12)")
