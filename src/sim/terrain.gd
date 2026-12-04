extends RefCounted
const TownPlan := preload("res://src/sim/town_plan.gd")
## Ground height of the big generated islands (M2.1), anywhere in the sea. Pure + deterministic: the same
## island list gives the same ground, so chunks built at different times always meet without cracks.
## islands: [{"pos": [x, z], "radius", "peak", "seed", "towns": [{"pos": [x, z], "radius", "height"}]}]
## (the same dictionaries src/sim/worldgen.gd makes and saves).

const SEA_BED := -6.0  ## height of the sea floor around islands (the open sea is deeper)
const BEACH := 0.35  ## share of the radius over which the land rises out of the sea
const WARP := 0.18  ## how much the noise bends the coastline (share of the radius)
const BOUND := 1.0 + WARP + 0.07  ## beyond radius * BOUND an island adds nothing

var islands: Array = []
var _hill: Array = []  ## FastNoiseLite per island
var _warp: Array = []


func _init(island_list: Array) -> void:
	islands = island_list
	for isl: Dictionary in islands:
		var hill := FastNoiseLite.new()
		hill.seed = int(isl.seed)
		hill.frequency = 1.0 / 320.0
		hill.fractal_octaves = 3
		_hill.append(hill)
		var warp := FastNoiseLite.new()
		warp.seed = int(isl.seed) + 1
		warp.frequency = 1.0 / maxf(float(isl.radius) * 0.6, 60.0)
		_warp.append(warp)


func height(x: float, z: float) -> float:
	var best := SEA_BED - 4.0
	for i in islands.size():
		var isl: Dictionary = islands[i]
		var d := Vector2(x, z).distance_to(Vector2(isl.pos[0], isl.pos[1]))
		if d < float(isl.radius) * BOUND:
			best = maxf(best, _island_height(i, isl, x, z, d))
	return best


## Which island (index) covers this point, or -1 for open sea.
func island_at(x: float, z: float) -> int:
	for i in islands.size():
		var isl: Dictionary = islands[i]
		if Vector2(x, z).distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * BOUND:
			return i
	return -1


func _island_height(i: int, isl: Dictionary, x: float, z: float, d: float) -> float:
	var r: float = d / float(isl.radius) + _warp[i].get_noise_2d(x, z) * WARP
	var land := smoothstep(0.0, 1.0, clampf((1.0 - r) / BEACH, 0.0, 1.0))
	var hills: float = (_hill[i].get_noise_2d(x, z) * 0.5 + 0.5) * float(isl.peak) * clampf(1.0 - r, 0.0, 1.0)
	var h := lerpf(SEA_BED, 1.5 + hills, land)
	for town: Dictionary in isl.get("towns", []):  # towns sit on flat ground (a hill town: on its hill)
		var td := Vector2(x, z).distance_to(Vector2(town.pos[0], town.pos[1]))
		if td >= float(town.radius) * 1.6:
			continue
		var flat := 1.0 - smoothstep(float(town.radius), float(town.radius) * 1.6, td)
		var th: float = float(town.height) if float(town.get("hill", 0.0)) <= 0.0 else TownPlan.ground_y(town, Vector2(x, z))
		h = lerpf(h, th, flat)
	return h
