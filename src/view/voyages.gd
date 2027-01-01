extends RefCounted
## People who go to live on another island, or home again, go there by ship (law 3): off their island for as long as the way
## takes, met by nobody, then ashore at its dock. The crowd's rows do the same in csharp/Sim/Met.cs (Sail); this is for those with a
## name, whose body waits hidden meanwhile. meta "voyage" = {to, from, arrive}; meta "departs" = an island: they leave for it
## once you don't stand beside them. All static; world_gen.gd calls tick() with every heartbeat.

const Living := preload("res://src/sim/living.gd")
const Books := preload("res://src/sim/books.gd")
const UNSEEN := 40.0  ## metres from you before somebody sets off


static func away(n: Node) -> bool:
	return n.has_meta("voyage")


## They set sail now. line = what their diary says.
static func start(gen: Node, n: Node3D, island: String, now: float, line := "") -> void:
	var from: String = n.island if n.island != "" else str(n.home_island)
	n.remove_meta("departs")
	var row: int = n.get_meta("row", -1)
	if row >= 0 and gen._bg.get(row) == n:
		gen.population.Finish()
		if line != "":
			Living.write(n, now, line)
		n.island = from
		gen._despawn(row)
		if from != island:
			gen.population.SailTo(row, island, now, true)
		return
	if from != island:
		gen.heads(from, island)
		gen.new_home(n, island)
	if line != "":
		Living.write(n, now, line)
	n.home_island = island
	n.island = ""
	n.following = false
	n.set_meta("voyage", {"to": island, "from": from, "arrive": now + gen.population.SailTime(from if from != island else _near(gen, n), island)})
	hide(gen, n)


static func _near(gen: Node, n: Node3D) -> String:
	var here: String = gen.island_near(n.global_position)
	return here


static func hide(gen: Node, n: Node3D) -> void:
	gen._set_active(n, false)
	n.visible = false


## Whoever let go of you (crew) or has a reason to leave goes when you don't look; whoever is due lands.
static func tick(gen: Node, now: float) -> void:
	var me := gen.get_tree().get_first_node_in_group("player") as Node3D
	for n: Variant in gen._people.duplicate():
		if not is_instance_valid(n):
			continue
		if n.has_meta("voyage"):
			if now >= float(n.get_meta("voyage").arrive):
				land(gen, n, now)
		elif n.has_meta("departs") and not n.aboard and not n.knocked_out and not n.has_meta("on_ship"):
			if me == null or n.global_position.distance_to(me.global_position) > UNSEEN and (not n.is_physics_processing() or gen._out_of_sight(Vector2(n.global_position.x, n.global_position.z), n.get_viewport().get_camera_3d())):
				start(gen, n, str(n.get_meta("departs")), now)


## The ship is in: they stand on their island's dock, and walk home from there.
static func land(gen: Node, n: Node3D, now: float) -> void:
	var v: Dictionary = n.get_meta("voyage")
	n.remove_meta("voyage")
	n.island = str(v.to)
	n.home_island = n.island
	n.global_position = dock_of(gen, n.island, n._home)
	n.remove_meta("frozen_at")
	Living.write(n, now, "landed on %s" % n.island)
	n._last_minutes = now  # (the ship fed them; nobody paid them)


## Where people come ashore on an island ("" dock: at home).
static func dock_of(gen: Node, island: String, otherwise: Vector3) -> Vector3:
	var i: int = gen.island_index(island)
	if i >= 0 and gen.world.islands[i].has("dock"):
		var at := Vector2(gen.world.islands[i].dock[0], gen.world.islands[i].dock[1])
		for d: Node3D in gen.get_tree().get_nodes_in_group("dock"):
			var from: Vector3 = d.get_meta("from")
			if Vector2(from.x, from.z).distance_to(at) < 60.0 or Vector2(d.get_meta("to").x, d.get_meta("to").z).distance_to(at) < 60.0:
				return from + Vector3.UP * 0.3
	return otherwise


## Off your crew, or a guest who has had enough: they go home, on foot if it is this island, else by the next ship.
static func leave_you(gen: Node, n: Node3D) -> void:
	n.following = false
	var home: String = str(n.home_island)
	if gen == null or home == "":
		return
	if gen.island_near(n.global_position) == home:
		n.island = home
		n._update_routine()
		return
	n.island = home
	n.set_meta("departs", home)
	var dock := dock_of(gen, gen.island_near(n.global_position), n.global_position)
	n.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": dock.x, "z": dock.z, "until": float(gen.get_node("/root/World").clock.minutes) + 2880.0, "told": true, "stay": true})
	n._update_routine()


static func save_of(n: Node) -> Dictionary:
	return n.get_meta("voyage") if n.has_meta("voyage") else {}


static func load_into(n: Node, d: Variant) -> void:
	n.remove_meta("voyage")
	if d is Dictionary and d.get("to") is String and (d.get("arrive") is float or d.get("arrive") is int):
		n.set_meta("voyage", {"to": d.to, "from": str(d.get("from", "")), "arrive": float(d.arrive)})
		n.island = ""
		n.home_island = str(d.to)
		n.set_physics_process(false)
		n.visible = false
