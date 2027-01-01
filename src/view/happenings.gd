extends RefCounted
## What people do and say when something happens in front of them (2026-12-26, developer: "more and accurate speeches should
## appear above people's heads while something in the world happens"; "the world should interact with the quests and my
## actions"). Anybody can tell() of an event at a place; the two or three nearest who really see (or hear) it turn to it,
## each reacts as their temperament has it (src/sim/temper.gd) and says a line that fits the event and them
## (data/lines.json "ev_*"). What you did is talked of later on that island ("talk_*"): only there, only once word had
## time to go round. Static.

const Temper := preload("res://src/sim/temper.gd")
const Talk := preload("res://src/view/talk.gd")

## event -> [how far it carries (m), must they see it, seconds before the same thing is remarked on again, voices]
const EVENTS := {"fight": [22.0, true, 9.0, 3], "blow": [14.0, true, 5.0, 1], "gave_in": [22.0, true, 6.0, 2], "kill": [24.0, true, 4.0, 3], "brute_down": [30.0, true, 30.0, 3],
	"draw": [9.0, true, 25.0, 1], "cannon": [90.0, false, 14.0, 3], "sunk": [220.0, false, 20.0, 3], "landing": [45.0, true, 60.0, 2], "pirates": [60.0, false, 40.0, 3],
	"rain": [18.0, false, 300.0, 2], "storm": [25.0, false, 300.0, 2], "night": [18.0, false, 600.0, 1], "wet": [8.0, true, 45.0, 1], "run": [4.0, true, 40.0, 1], "fall": [12.0, true, 20.0, 2],
	"break": [14.0, true, 12.0, 1], "job": [12.0, true, 5.0, 2], "job_done": [16.0, true, 5.0, 3], "mail": [18.0, true, 5.0, 3], "launch": [90.0, false, 60.0, 3], "ruin": [70.0, false, 12.0, 3], "theft": [16.0, false, 20.0, 2]}
const WORD_MINUTES := 25.0  ## game minutes before those who weren't there have heard
const TALK_HOURS := 36.0

static var _said := {}  ## event -> when (ms) it was last remarked on
static var talked := {}  ## island -> [{"kind", "who", "at" (game minute)}] what they say of you


## Something happens at `at`. by_you: it was your doing (it will be talked of). who: the name of whoever it befell.
## except: people it doesn't surprise (those in it).
static func tell(event: String, at: Vector3, who := "", by_you := false, except: Array = []) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var how: Array = EVENTS.get(event, [])
	if how.is_empty() or tree == null:
		return 0
	var told: String = {"gave_in": "fight", "brute_down": "fight", "job_done": "job"}.get(event, event)
	if by_you and Talk.lines().has("talk_" + told):
		_remember(tree, told, at, who)
	var books := tree.get_first_node_in_group("world_gen")
	var land: Node = books.get_node_or_null("Land") if books and told in ["kill", "fight", "pirates", "ruin", "sunk"] else null
	if land and land.has_method("note"):  # (who was there for it remembers the place: src/view/land.gd)
		var seers: Array = tree.get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return not n.knocked_out and n.is_physics_processing() and n.global_position.distance_to(at) < minf(float(how[0]), 30.0) and (not bool(how[1]) or n.sees(at)))
		land.note(told, at, who, by_you, seers)
	var now := Time.get_ticks_msec()
	if now - int(_said.get(event, -1000000)) < float(how[2]) * 1000.0:
		return 0
	var near: Array = []
	for n: Node3D in tree.get_nodes_in_group("npc"):
		if n in except or n.knocked_out or not n.is_physics_processing() or not n.can_talk() or n.global_position.distance_squared_to(at) > float(how[0]) * float(how[0]):
			continue
		if n.action in ["attack_player", "fight_foe", "block"] or (n.doing == "sleep" and n.action == "idle"):
			continue
		near.append(n)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	var voices: Array = []
	for n: Node3D in near.slice(0, 14):
		if voices.size() >= int(how[3]):
			break
		if bool(how[1]) and not n.sees(at):
			continue
		if voices.any(func(o: Node3D) -> bool: return Temper.of(o.traits) == Temper.of(n.traits) or o.global_position.distance_to(n.global_position) < 1.5):
			continue  # (two alike say the same: let the next one speak)
		voices.append(n)
	if voices.is_empty():
		return 0
	_said[event] = now
	for k in voices.size():
		var n: Node3D = voices[k]
		tree.create_timer(0.25 + 1.15 * k, false).timeout.connect(func() -> void:
			if is_instance_valid(n):
				n.react_to(event, at, who))
	return voices.size()


static func _remember(tree: SceneTree, event: String, at: Vector3, who: String) -> void:
	var gen := tree.get_first_node_in_group("world_gen")
	var world := tree.root.get_node_or_null("World")
	if gen == null or world == null or not gen.has_method("island_near"):
		return
	var isl: String = gen.island_near(at)
	var all: Array = talked.get(isl, [])
	all.append({"kind": event, "who": who if who != "" else "somebody", "at": float(world.clock.minutes)})
	talked[isl] = all.slice(-6)


## A line about something you did here not long ago, or "": only once they can have heard of it.
static func gossip(npc: Node3D) -> String:
	var world := npc.get_node_or_null("/root/World")
	if world == null:
		return ""
	var now: float = world.clock.minutes
	var known: Array = talked.get(npc.island, []).filter(func(t: Dictionary) -> bool: return now - float(t.at) > WORD_MINUTES and now - float(t.at) < TALK_HOURS * 60.0)
	if known.is_empty():
		return ""
	var t: Dictionary = known[randi() % known.size()]
	return Talk.line(npc, "talk_" + str(t.kind)).replace("{who}", str(t.who))


static func forget() -> void:
	_said.clear()
	talked.clear()


# ---------------------------------------------------------------- what goes on by itself (asked once a second)

static var _was := {}


static func watch(p: Node3D) -> void:
	var gen := p.get_tree().get_first_node_in_group("world_gen")
	var sky: Node = gen.get_node_or_null("Sky") if gen else null
	if sky == null:
		return
	var at := p.global_position
	var world := p.get_node("/root/World")
	var rains: bool = float(sky.rain_now) > 0.12
	if rains and not _was.get("rains", rains):
		tell("storm" if float(world.storm) > 0.4 else "rain", at)
	_was.rains = rains
	var dark: bool = float(sky.night) > 0.55
	if dark and not _was.get("dark", dark):
		tell("night", at)
	_was.dark = dark
	if p._boat == null:
		var speed := Vector2(p.velocity.x, p.velocity.z).length()
		if speed > 6.5:
			tell("run", at)
		if float(p.get_meta("wet", 0.0)) > 0.6 and not p.swimming:
			tell("wet", at)
