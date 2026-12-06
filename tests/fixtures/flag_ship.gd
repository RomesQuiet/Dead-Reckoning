extends Node3D
## A stand-in ship for test_flags: a free pirate crew (no faction) with a made-up id.
var entry := {"kind": "pirate", "faction": "", "id": 999999}


func _ready() -> void:
	add_to_group("hull")


func hit_radius() -> float:
	return 8.0
