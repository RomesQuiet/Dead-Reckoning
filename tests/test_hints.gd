extends SceneTree
## Pure test of src/sim/hints.gd: the "What now?" hint walks a new player through talk -> board -> sail.
const Hints := preload("res://src/sim/hints.gd")
const KEYS := {"talk": "T", "interact": "E", "map": "M"}
var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_check("press T to talk" in Hints.next({"talks": 0, "board_near": true}, KEYS), "nobody talked to yet: talk first, even beside a board")
	_check("notice board" in Hints.next({"talks": 2, "board_near": true}, KEYS), "talked, board close: read it")
	_check("boat" in Hints.next({"talks": 2, "board_near": false, "sailed": 0.0}, KEYS), "never sailed: board the boat")
	_check("shipyard" in Hints.next({"talks": 2, "sailed": 5000.0, "coins": 9000}, KEYS), "rich sailor: bigger ship")
	_check("(M)" in Hints.next({"talks": 2, "sailed": 5000.0, "coins": 10}, KEYS), "otherwise: general ideas with the map key")
	print("RESULT: " + ("FAIL" if _fails > 0 else "PASS"))
	quit(1 if _fails > 0 else 0)
