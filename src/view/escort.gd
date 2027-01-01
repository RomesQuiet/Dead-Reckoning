extends Node3D
## A ship of an admiral's fleet besides the flagship (order_ship.gd "Hull1".."Hull5"): she keeps her place in the line, but she
## is a real ship: solid, hit by balls, sunk one by one, and the fleet has one ship fewer then (ADR-023, laws 0 and 2).

const ShipModel := preload("res://src/view/ship_model.gd")
var flagship: Node3D
var length := 40.0
var hull := 100.0
var max_hull := 100.0


## Her body, once her model is on her. cls = her class (data/order.json).
func rig_up(cls: Dictionary) -> void:
	length = float(cls.length)
	max_hull = float(cls.hull)
	hull = max_hull
	add_to_group("hull")
	add_to_group("escort_ship")
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(length * 0.25, 2.2), 4.0, length * 0.85)
	shape.shape = box
	shape.position = Vector3(0, 0.5, 0)
	body.add_child(shape)
	add_child(body)
	ShipModel.fit(shape, self)


func hit_radius() -> float:
	return maxf(length * 0.45, 4.0)


func lead() -> Vector3:
	return flagship.lead() if is_instance_valid(flagship) else Vector3.ZERO


func hit(damage: int, by_player: bool) -> void:
	hull -= damage
	if is_instance_valid(flagship):
		flagship.escort_hit(by_player)
	if hull <= 0.0:
		var root: Node = flagship if is_instance_valid(flagship) else self
		if root.has_method("escort_lost"):
			root.escort_lost(by_player)
		load("res://src/view/wreck.gd").sink(self, length)
		remove_from_group("hull")
		queue_free()
