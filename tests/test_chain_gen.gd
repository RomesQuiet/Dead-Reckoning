extends SceneTree
## Pure test of src/sim/chain_gen.gd: a chain grows from the facts it is given, the same each time.
const ChainGen := preload("res://src/sim/chain_gen.gd")
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


## The first chain of this motive over seeds 0..59 ({} if none).
func _find(facts: Dictionary, motive: String, words: Dictionary) -> Dictionary:
	for s in 60:
		var c: Dictionary = ChainGen.make(facts, s, words)
		if c.get("motive") == motive:
			return c
	return {}


func _initialize() -> void:
	var words: Dictionary = preload("res://src/sim/data.gd").load_json("res://data/chains.json").grammar
	var base := {"giver": "Ana Reed", "home": "Home Isle", "near": ["Far Cay", "Gull Rock"], "crews": {"Home Isle": [], "Far Cay": [{"id": 5, "name": "The Red Sharks"}], "Gull Rock": []}}
	_check(ChainGen.make(base.merged({"crews": {}}, true), 1, words).is_empty(), "nothing in their world: no chain")
	var lost := base.merged({"lost": {"good": "cloth", "from": "Far Cay"}}, true)
	var c := _find(lost, "lost", words)
	_check(not c.is_empty() and c.steps[0].kind == "visit" and c.steps[0].island == "Far Cay" and c.steps[1].kind == "crew" and int(c.steps[1].crew_id) == 5 and c.steps[-1].kind == "return",
		"a cargo ship taken: ask where she sailed from, beat the crew on its notices, go back (%s)" % str(c.get("steps", []).map(func(s: Dictionary) -> String: return s.kind)))
	_check(not c.is_empty() and c.title.find("{") < 0 and c.offer.contains("Far Cay") and c.steps.all(func(s: Dictionary) -> bool: return s.text.find("{") < 0), "every word filled in: \"%s\" / %s" % [c.get("title"), c.get("offer")])
	_check(ChainGen.make(lost, 7, words) == ChainGen.make(lost, 7, words), "the same world and person: the same chain")
	var k := _find(base.merged({"kin": {"name": "Tom Reed", "rel": "brother", "island": "Gull Rock"}}, true), "kin", words)
	_check(not k.is_empty() and k.steps[0].island == "Gull Rock" and int(k.reward) > 0, "a brother on another island: go and see him (%s)" % k.get("title"))
	var w := _find(base, "wolves", words)
	_check(not w.is_empty() and w.steps.any(func(s: Dictionary) -> bool: return s.kind == "crew" and int(s.crew_id) == 5), "a crew on a near island's notices: hunt it (%s)" % w.get("title"))
	var seen := {}
	var all := base.merged({"kin": {"name": "Tom Reed", "rel": "brother", "island": "Gull Rock"}, "lost": lost.lost, "short": {"good": "iron", "cheap": "Gull Rock"}}, true)
	for s in 40:
		seen[ChainGen.make(all, s, words).title] = true
	_check(seen.size() >= 5, "different people, different chains: %d titles from 40 seeds" % seen.size())
	print("RESULT: " + ("FAIL" if _fails > 0 else "PASS"))
	quit(1 if _fails > 0 else 0)
