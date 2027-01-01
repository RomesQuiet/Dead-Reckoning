extends StaticBody3D
## (tests/probe_hitboxes.gd: something that has a hull's outline)


var entry := {}


func disabled() -> bool:
	return false


func hit_radius() -> float:
	return 10.0


func engaged() -> bool:
	return false
