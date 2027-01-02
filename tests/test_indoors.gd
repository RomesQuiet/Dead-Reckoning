extends "res://tests/test_base.gd"
## Developer, 2027-01-02: people in their houses didn't move, and "take me there" got "I don't know a place like that".

const Asking := preload("res://src/view/asking.gd")
const Acts := preload("res://src/view/talk_acts.gd")


func run() -> void:
	await wait(30)
	var errands: Node = root.get_node("Errands")
	var npc: Node3D = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.visible and not n.aboard)[0]
	var houses: Array = get_nodes_in_group("building").filter(func(h: Node3D) -> bool: return h.has_meta("half") and h.get_script() == null and errands.house_at(h.global_position + Vector3.UP * 0.5) == h)
	check(not houses.is_empty(), "there is a house to stand in (%d)" % houses.size())
	if houses.is_empty():
		return
	var house: Node3D = houses[0]
	var half: Vector3 = house.get_meta("half")
	var out := house.to_global(Vector3(3.0, 0, half.z + 6.0))
	npc.global_position = house.to_global(Vector3(half.x * 0.5, 0.2, -half.z * 0.4))
	npc._home = out
	npc._routine = []
	npc.pastime.stop(npc)
	npc.set_physics_process(true)
	player.global_position = house.to_global(Vector3(0, 0.2, half.z + 4.0))
	npc.set_meta("leads", {"x": out.x, "z": out.z, "name": "the street", "stop": 2.0, "until": 1e12, "called": 0})
	for i in 900:
		await physics_frame
		if errands.house_at(npc.global_position + Vector3.UP * 0.3) != house:
			break
	check(errands.house_at(npc.global_position + Vector3.UP * 0.3) != house, "they walk out of their door (%s)" % house.to_local(npc.global_position))
	npc.remove_meta("leads")
	Asking.flag(npc, "The well", Vector2(out.x + 30.0, out.z))
	for said: String in ["take me there", "can you take me there?", "show me the way"]:
		var r: Dictionary = Acts.lead(npc, "", said)
		check(not "don't know" in str(r.get("line", "")) and not "none here" in str(r.get("line", "")), "'%s' means the place they told you of: %s" % [said, r.get("line", "")])
		npc.remove_meta("leads")
	# fast travel: your crew comes from further off too (unless you turned it off), and the world lives the hours
	var travel: RefCounted = errands.known.go
	var me: Node3D = get_first_node_in_group("player")
	npc.following = true
	me.crew.append(npc.id)
	npc.global_position = me.global_position + Vector3(90, 0, 0)
	var settings: Node = root.get_node("Settings")
	settings.values.crew_travel = "on"
	var isle_ok: bool = travel._place_of(travel._flat(npc.global_position)) == travel._place_of(travel._flat(me.global_position))
	check(not isle_ok or npc in travel.company(), "a crewman 90 m off comes with you")
	settings.values.crew_travel = "off"
	check(not npc in travel.company(), "...not when you turned that off")
	settings.values.crew_travel = "on"
	var gen: Node = main.get_node("Generated")
	gen.live(false)
	var was: float = gen._living_minutes
	var books := var_to_str(gen.ledger.values())
	root.get_node("World").clock.minutes += 600.0
	gen.live(false)
	check(gen._living_minutes - was >= 600.0 and var_to_str(gen.ledger.values()) != books, "ten hours of travel are ten hours lived by the islands")
	# the things beside a house stand on the ground there, not at the height of its floor (hill towns)
	var ground: RefCounted = gen.terrain.terrain
	var steep: Array = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "house" and p.get("clutter", true) and float(p.get("step", 0.0)) > 0.7)
	var seen := 0
	var floating := 0
	var down := 0
	for k in mini(steep.size(), 30):
		var p: Dictionary = steep[k].duplicate()
		p.name = "Steep%d" % k
		gen._house(p)
		var built: Node3D = gen.find_child("Steep%d" % k, true, false)
		for c: Node in built.get_children():
			if c is StaticBody3D and c.is_in_group("prop") and absf(c.position.x) > float(p.size[0]) / 2.0:
				seen += 1
				floating += int(absf(c.global_position.y - ground.height(c.global_position.x, c.global_position.z)) > 0.05)
				down += int(c.position.y < -0.3)
	check(seen > 0 and floating == 0 and down > 0, "%d things beside %d hill houses, %d off the ground (%d stand a step or more down)" % [seen, mini(steep.size(), 30), floating, down])
