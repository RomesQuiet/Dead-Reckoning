extends RefCounted
## Hit points with invulnerability. Pure logic (no nodes): unit-testable and server-ready.

var maximum: int
var current: int
var invulnerable: bool = false


func _init(max_hp: int) -> void:
	maximum = max_hp
	current = max_hp


## Returns true if the damage landed.
func take_damage(amount: int) -> bool:
	if invulnerable or amount <= 0 or current == 0:
		return false
	current = maxi(current - amount, 0)
	return true


func heal_full() -> void:
	current = maximum
