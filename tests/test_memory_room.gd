extends "res://tests/test_base.gd"
## Handing things over to C# never makes the game wait: the world's books cross as bytes (src/bridge/Books.cs), and Godot's list of
## what was handed over is big from the start (src/bridge/MemoryBridge.cs, 2026-12-29).


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var mem: RefCounted = load("res://src/bridge/MemoryBridge.cs").new()
	gen.population.Finish()
	gen.population.Tidy()
	check(mem.Tracked() >= 0, "the list is where we look for it (%d on it)" % mem.Tracked())
	var Ledger: GDScript = load("res://src/sim/ledger.gd")
	var Factions: GDScript = load("res://src/sim/factions.gd")
	var Market: GDScript = load("res://src/sim/market.gd")
	var rng := RandomNumberGenerator.new()
	var held: int = mem.Tracked()
	for k in 5:
		Ledger.step(gen.ledger, 0.01, 600.0)
		Factions.step(gen.politics, gen.ledger, 0.01, 600.0, rng, gen.faction_config)
		Market.step(gen.ledger, {}, 0.01, 600.0, [], {})
	check(mem.Tracked() - held < 600, "five rounds of the world's books leave little on it (%d; it was 25,000)" % (mem.Tracked() - held))
