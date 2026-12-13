extends SceneTree
## Phase 1.7 C1: the bridge to the C# Ledger (src/sim/ledger.gd -> src/bridge/LedgerBridge.cs -> csharp/Sim).
## The C# rules themselves are tested by csharp/SimTests (golden numbers from the old GDScript Ledger, which
## matched C# exactly over 400 steps before it was deleted, 2026-11-30). Here: what crosses the bridge.

const Ledger := preload("res://src/sim/ledger.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")

var _failed := false


func _initialize() -> void:
	var config := Data.load_json("res://data/worldgen.json")
	var world := WorldGen.generate(20261129, config, true)
	var regions := Ledger.create(world.islands, config, 20261129)
	_check(regions.size() == world.islands.size() and regions.has("start"), "every island gets a region, keyed by its id (%d)" % regions.size())
	var r: Dictionary = regions.values()[1]
	_check(typeof(r.population) == TYPE_INT and typeof(r.food) == TYPE_FLOAT and typeof(r.unrest) == TYPE_BOOL and r.news is Array, "numbers keep their GDScript types (whole people, float food)")
	_check(JSON.stringify(regions) == JSON.stringify(Ledger.create(world.islands, config, 20261129)), "same seed = same regions")
	r.control = "kingdom_0"  # factions.gd's fields...
	r.rebel_support = 12.5
	var same_dict := r
	r.food = 0.0
	for k in 8:
		Ledger.step(regions, 0.5, 480.0 + k * 720.0)
	_check(regions.values()[1] == same_dict and r.control == "kingdom_0" and r.rebel_support == 12.5, "a step changes the regions in place and leaves other systems' fields alone")
	_check(r.food > 0.0 and r.news.any(func(n: Dictionary) -> bool: return n.kind == "famine" or n.kind.begins_with("trade_")), "the numbers really move: the emptied island gets food by ship or starves, and it's news (%s)" % str(r.news.map(func(n: Dictionary) -> String: return n.kind)))
	_check(is_equal_approx(Ledger.price(r), Ledger.BASE_PRICE * clampf(10.0 / maxf(Ledger.stock(r), 0.1), 0.7, 4.0)) and Ledger.wage_factor(r) >= 0.4 and Ledger.stock(r) >= 0.0, "price, wage factor, stock come back through the bridge")
	print("RESULT: " + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	_failed = _failed or not ok
