extends "res://tests/test_base.gd"
## 2026-12-28: the first morning in the start town (src/sim/first_day.gd, guide.gd): slower first fights, practice with the teacher,
## and every step done the way a player does it, before anybody speaks of sailing.

const Day := preload("res://src/sim/first_day.gd")
const Combat := preload("res://src/sim/combat.gd")
const QuestWorld := preload("res://src/view/quest_world.gd")

var guide: Node


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _step() -> String:
	var at: int = guide.town_step(player)
	return str(Day.STEPS[at].id) if at < Day.STEPS.size() else "sea"


func _until(id: String, frames := 120) -> bool:
	for i in frames:
		if _step() == id:
			return true
		await wait(1)
	return false


func run() -> void:
	# 1. Rules
	check(Combat.ease_at(1) >= 1.4 and Combat.ease_at(1) > Combat.ease_at(2) and Combat.ease_at(2) > Combat.ease_at(4) and Combat.ease_at(5) == 1.0 and Combat.ease_at(40) == 1.0, "the first levels are fought slower, and it wears off (%.2f, %.2f, %.2f)" % [Combat.ease_at(1), Combat.ease_at(2), Combat.ease_at(4)])
	check(Day.next(0, {"hits": 2, "heavies": 1}) == 0 and Day.next(0, {"hits": 4, "heavies": 1}) == 1, "one step at a time")
	check(Day.next(0, {"teacher": false, "trader": false, "settled": true, "has_board": false, "parcels": false, "friend": true, "saved": true}) == Day.STEPS.size(), "what can't be done here is left out: nobody gets stuck")
	guide = root.get_node("Errands").guide
	for s: Dictionary in Day.STEPS:
		check(not guide._names(guide._keys(s.text + s.title), player, player.get_tree().get_first_node_in_group("world_gen").get_node("StartMentor")).contains("{"), "%s: no raw key names" % s.id)

	# 2. The morning, as it is played
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var box: Node = get_first_node_in_group("dialogue_box")
	var m: Node3D = gen.get_node("StartMentor")
	var brute: Node3D = gen.get_node("StartBrute")
	await wait(30)
	await settled()
	check(guide.now().title == "Find your feet", "first: somebody waves")
	player.global_position = m.global_position + Vector3(2.0, 0.3, 0)
	box.open(m)
	box.choose(0)
	box.close()
	for i in 90:
		if m.sparring:
			break
		await wait(1)
	await wait(20)
	check(_step() == "hit" and m.sparring and m.fighter != null and m.fighter.drill() == "hit", "you promise to get the purse back, and practice begins")
	var life: int = player.health.current
	await wait(120)
	check(player.health.current == life, "while you learn to hit nobody hits you")
	for k in 3:
		player.fight.landed("fists")
	check(guide.now().share > 0.7 and _step() == "hit", "three blows: nearly there")
	player.fight.landed("fists", true)
	check(await _until("parry"), "and a heavy one: next")
	check(m.fighter.drill() == "gold", "now they strike back, gold only")
	var kinds := {}
	var slowest := 0.0
	for i in 900:
		await wait(1)
		player.global_position = m.global_position + Vector3(1.4, 0.0, 0)
		if m._windup_left > 0.0:
			kinds[m._attack_kind] = true
			slowest = maxf(slowest, m._windup_left)
			player.health.heal_full()
		if m._windup_left > 0.0 and m._windup_left < 0.05:
			player.blocking = true
			player._block_time = 0.0
			player.fight.rest()
			Input.action_press("block")
		elif m._windup_left == 0.0:
			Input.action_release("block")
		if _step() != "parry":
			break
	Input.action_release("block")
	check(kinds.keys() == ["punch"] and slowest > 0.8, "every blow of the lesson can be parried, and is seen coming (%s, %.2f s)" % [str(kinds.keys()), slowest])
	check(_step() == "dodge", "two parries: next (%s, %d)" % [_step(), player.fight.did.parry])
	await wait(40)
	check(m.fighter.drill() == "red", "now the red ones")
	player.fight.gain("perfect_dodge")
	player.fight.gain("perfect_dodge")
	var coins: int = player.coins
	check(await _until("buy") and not m.sparring, "two dodges: practice is over")
	await wait(40)
	check(player.coins == coins + 400 and guide.markers()[0].name == "Trader", "coins for the trader, who is marked")
	player.bag.meal = 1
	check(await _until("eat"), "bought")
	errands.use_item("meal")
	check(await _until("climb"), "eaten")
	check(guide.markers()[0].name == "A roof", "a roof to climb is marked")
	var town_y: float = gen.terrain.terrain.height(player.global_position.x, player.global_position.z)
	check(not Day.done("climb", {"high": false}) and Day.done("climb", guide.town_facts(player, m).merged({"high": true}, true)) and town_y > -5.0, "up there counts")
	player.guide.town = Day.index("trouble")
	await wait(40)
	check(int(player.bag.get("club", 0)) == 1 and player.weapon == "club", "a club for the road")

	# 3. The quiet way: creeping up on him works, walking up does not
	brute.global_position = player.global_position + Vector3(0, 0.2, 8)
	brute.set_physics_process(true)
	brute.look_at(brute.global_position + Vector3(0, 0, 10))
	player.stealth.crouched = true
	check(brute.sense().player_in_aggro == 0.0 or brute.sees_you(), "crouched behind his back he has not noticed you")
	player.stealth.crouched = false
	check(brute.sense().player_in_aggro == 1.0, "standing, he has")
	brute.set_physics_process(false)
	var had: int = player.coins
	brute.traits.merge({"cunning": 0.0}, true)
	player.stealth.purse(brute, 0.0)
	check(player.stealth.practice > 0 and player.coins > had, "the purse is lifted")
	check(await _until("tell"), "and that settles it, without a blow")
	player.global_position = m.global_position + Vector3(20, 0.5, 0)
	check(guide.markers()[0].name == m.real_name, "back to the teacher")
	box.open(m)
	check(box.last_line.contains("purse"), "who is glad (\"%s\")" % box.last_line)
	box.close()
	root.get_node("Quests").check_now()
	check(root.get_node("Quests").state.get("start_trouble") == "done", "the quest is done")

	# 4. Work, people, saving; then, and only then, the sea
	player.points = 0
	check(await _until("board"), "paid work next (%s)" % _step())
	errands.notices(gen.island_near(player.global_position))
	box.close()
	check(await _until("job"), "read")
	var parcel: Dictionary = QuestWorld.board_jobs(errands, gen.island_near(player.global_position)).filter(func(j: Dictionary) -> bool: return j.kind == "parcel")[0]
	QuestWorld.take_job(errands, parcel)
	check(await _until("carry") and guide.now().text.contains(parcel.target_name), "taken: %s" % guide.now().text)
	player.asks.erase(parcel.giver)
	check(await _until("word"), "delivered")
	await wait(40)
	var other: Node3D = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n != m and n != brute and n.role != "trader" and not n.met() and n.global_position.distance_to(player.global_position) < 400.0)[0]
	other.talked()
	check(await _until("save"), "a new face")
	check(not m.memory.has("town_done"), "not a word of boats so far")
	player.guide.saved = true
	check(await _until("sea") and m.memory.has("town_done") and guide.now().title == "Learn to sail", "now the sea")

	# 5. In a hurry
	player.guide = {}
	m.memory.remember("knows_ropes", "player", 1.0)
	check(await _until("sea") and guide.now().title == "Learn to sail", "whoever knows it all goes straight to the boat")
