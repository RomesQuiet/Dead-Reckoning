extends RefCounted
## A hint now and then (developer, 2026-12-27: "sometimes the game should give hints"): each once in a game, only when it is of
## use at that moment, never two close together, never over a fight or a lesson. Words: data/tips.json. Owned by guide.gd;
## which ones you have had is in player.guide.tips (saved). Settings > Interface > Hints turns them off.

const Data := preload("res://src/sim/data.gd")
const APART := 70.0  ## seconds between two hints

var _wait := 25.0
var _played := 0.0
var _near := 0.0


## Which hint fits now, or "". f = plain facts (pure, for the test).
static func due(f: Dictionary, had: Dictionary) -> String:
	for id: String in ["hurt", "cannon", "boarding", "gold", "orders", "lock", "swim", "lure", "hunted", "noticed", "gun", "tired", "sheet", "theft", "wanted", "swap", "yard", "points", "crouch", "climb", "save", "crew", "trade", "night", "map"]:
		if f.get(id, false) and not had.has(id):
			return id
	return ""


func tick(p: Node3D, guide: Node, delta: float) -> String:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	_played += delta
	if _wait > 0.0 or p.is_busy() or guide.get_node("/root/Settings").values.get("hints", "on") == "off":
		return ""
	var had: Dictionary = p.guide.get("tips", {})
	var id := due(facts(p, guide), had)
	if id == "":
		return ""
	_wait = APART
	had[id] = true
	p.guide.tips = had
	guide.get_node("/root/SaveGame").announce(guide.tr("Hint"), guide._keys(guide.tr(str(Data.shared("res://data/tips.json").tips[id]))))
	return id


func get_errands(p: Node) -> Node:
	return p.get_node("/root/Errands")


func facts(p: Node3D, guide: Node) -> Dictionary:
	var world: Node = guide.get_node("/root/World")
	var tree := guide.get_tree()
	var ashore: bool = p._boat == null and not p.swimming
	var foes: int = tree.get_nodes_in_group("enemy").filter(func(n: Node3D) -> bool: return n.global_position.distance_to(p.global_position) < 9.0).size()
	var gen := tree.get_first_node_in_group("world_gen")
	var thefts: Array = gen.get_node("Land").thefts.all if gen and gen.has_node("Land") else []
	var soldiers: bool = ashore and foes == 0 and tree.get_nodes_in_group("npc").any(func(n: Node3D) -> bool: return n.role == "soldier" and n.is_physics_processing() and n.global_position.distance_to(p.global_position) < 22.0)
	var ships: Array = tree.get_nodes_in_group("order_ship").filter(func(s: Node3D) -> bool: return s.global_position.distance_to(p.global_position) < 330.0) if p._boat != null else []
	var yard: Vector3 = guide._yard(p) if ashore and foes == 0 else Vector3(INF, INF, INF)
	var bounty := 0.0
	for v: Variant in p.bounty.values():
		bounty += float(v)
	return {"orders": ashore and foes >= 1 and not get_errands(p).command.hands().is_empty(), "lock": ashore and foes >= 2, "swap": foes == 0 and p.hotbar().size() >= 2, "swim": p.swimming, "lure": p.stealth.crouched and p.stealth.tricks.inside == null and p.stealth.seen_best > 0.0,
		"cannon": ships.any(func(s: Node3D) -> bool: return s.fighting() and not s.disabled()), "boarding": ships.any(func(s: Node3D) -> bool: return s.disabled() and s.global_position.distance_to(p.global_position) < 120.0),
		"yard": yard.is_finite() and yard.distance_to(p.global_position) < 40.0, "hurt": float(p.health.current) < 0.4 * float(p.health.maximum), "gold": ashore and foes > 0, "hunted": p.stealth.tricks.hunted > 0.0, "noticed": p.stealth.crouched and not p.stealth.minds.is_empty(),
		"gun": p.held().get("kind", "") == "gun", "tired": p.stamina < 15.0, "sheet": p._boat != null and p.at_helm and p.crew.is_empty() and p.guide.get("lesson", "") == "" and p.sailed > 600.0 and absf(p._boat._speed) < 1.5 and not p._boat.moored,
		"theft": not thefts.is_empty(), "wanted": bounty >= 1.0, "points": p.points > 0 and foes == 0, "crouch": soldiers and p.guide.get("sails", false), "climb": ashore and foes == 0 and _played > 240.0, "save": _played > 480.0 and foes == 0,
		"crew": p.crew.is_empty() and p.coins >= 1500 and p.guide.get("sails", false) and ashore and foes == 0, "trade": p.prices_seen.size() >= 2, "night": ashore and foes == 0 and world.clock.hour() > 21.0, "map": ashore and foes == 0 and _played > 150.0}
