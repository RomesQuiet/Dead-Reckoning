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

## Island SHAPES (coastline) and terrain STYLES (relief), picked from each island's own seed (developer 2026-12-04:
## "the most variable forms and terrains and mountains and plains"). Every lobe stays inside the radius, so BOUND holds.
const SHAPES := {
	"round": [[0.0, 0.0, 1.0]],
	"long": [[-0.45, 0.0, 0.55], [0.0, 0.0, 0.6], [0.45, 0.0, 0.55]],
	"twin": [[-0.42, 0.08, 0.58], [0.47, -0.08, 0.5]],
	"crescent": [[0.0, 0.0, 1.0]],  # + a bay bitten out of one side
	"ragged": [[0.0, 0.0, 0.95]],  # + a finer, stronger coast noise: coves and headlands
	"spine": [[-0.6, 0.0, 0.38], [-0.2, 0.0, 0.42], [0.2, 0.0, 0.42], [0.6, 0.0, 0.38]],
}
const STYLES := ["hills", "mountains", "plains", "plateau", "volcano", "mixed"]

var islands: Array = []
var _hill: Array = []  ## FastNoiseLite per island
var _warp: Array = []
var _ridge: Array = []  ## ridged noise: mountain ranges
var _mask: Array = []  ## where on the island the mountains are (the rest is plains/hills)
var _form: Array = []  ## {shape, lobes, angle, style, bay, volcano}


func _init(island_list: Array) -> void:
	islands = island_list
	for isl: Dictionary in islands:
		var hill := FastNoiseLite.new()
		hill.seed = int(isl.seed)
		hill.frequency = 1.0 / 320.0
		hill.fractal_octaves = 3
		_hill.append(hill)
		var rng := RandomNumberGenerator.new()  # its own dice: the world's rng (and so every island's place) is untouched
		rng.seed = int(isl.seed) + 7
		var shape: String = "round" if isl.get("template") == "start" else SHAPES.keys()[rng.randi() % SHAPES.size()]
		var style: String = STYLES[rng.randi() % STYLES.size()]
		match str(isl.get("biome", "")):  # some lands have their own relief
			"volcanic": style = "volcano"
			"snowy", "highland": style = "mountains" if rng.randf() < 0.7 else style
			"desert", "badlands": style = "plateau" if rng.randf() < 0.6 else style
			"swamp": style = "plains"
		if isl.get("template") == "start":
			style = "hills"
		var warp := FastNoiseLite.new()
		warp.seed = int(isl.seed) + 1
		warp.frequency = 1.0 / maxf(float(isl.radius) * (0.18 if shape == "ragged" else 0.6), 40.0)
		warp.fractal_octaves = 4 if shape == "ragged" else 3
		_warp.append(warp)
		var ridge := FastNoiseLite.new()
		ridge.seed = int(isl.seed) + 2
		ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		ridge.fractal_octaves = 4
		ridge.frequency = 1.0 / maxf(float(isl.radius) * 0.55, 120.0)
		_ridge.append(ridge)
		var mask := FastNoiseLite.new()
		mask.seed = int(isl.seed) + 3
		mask.frequency = 1.0 / maxf(float(isl.radius) * 0.9, 150.0)
		_mask.append(mask)
		var bay_dir := Vector2.from_angle(rng.randf() * TAU)
		_form.append({"shape": shape, "lobes": SHAPES[shape], "angle": rng.randf() * TAU, "style": style,
			"bay": bay_dir * rng.randf_range(0.55, 0.75), "bay_r": rng.randf_range(0.35, 0.5),
			"volcano": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.3)})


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


## How far inside the coastline a point is: 0 = middle, 1 = the shore (before the coast noise), > 1 = sea.
func _shape_r(f: Dictionary, local: Vector2) -> float:
	var q := local.rotated(-float(f.angle))
	var r := INF
	for l: Array in f.lobes:
		r = minf(r, q.distance_to(Vector2(l[0], l[1])) / float(l[2]))
	if f.shape == "crescent":  # the bay: sea inside its circle
		r = maxf(r, 2.0 - local.distance_to(f.bay) / float(f.bay_r))
	return r


func _island_height(i: int, isl: Dictionary, x: float, z: float, d: float) -> float:
	var rad := float(isl.radius)
	var f: Dictionary = _form[i]
	var local := (Vector2(x, z) - Vector2(isl.pos[0], isl.pos[1])) / rad
	var r: float = _shape_r(f, local) + _warp[i].get_noise_2d(x, z) * WARP
	var land := smoothstep(0.0, 1.0, clampf((1.0 - r) / BEACH, 0.0, 1.0))
	if land <= 0.0:
		return SEA_BED
	var inland := clampf(1.0 - r, 0.0, 1.0)
	var peak := float(isl.peak)
	var rolling: float = _hill[i].get_noise_2d(x, z) * 0.5 + 0.5
	var ridges: float = pow(_ridge[i].get_noise_2d(x, z) * 0.5 + 0.5, 2.0)  # sharp crests, wide valleys
	var where: float = smoothstep(-0.1, 0.45, _mask[i].get_noise_2d(x, z))  # mountains here, plains there
	var relief := 0.0
	match f.style:
		"plains":  # wide flat lowland, a few low rises
			relief = rolling * peak * 0.18
		"hills":
			relief = rolling * peak
		"mountains":  # a range of ridges over low foothills
			relief = rolling * peak * 0.25 + ridges * peak * 1.4 * maxf(where, 0.35)
		"mixed":  # mountains on one part of the island, open plains on the rest
			relief = rolling * peak * 0.15 + ridges * peak * 1.5 * where
		"plateau":  # flat-topped tablelands with cliffs between steps (mesas)
			var raw := rolling * peak * 1.2
			var step := maxf(peak * 0.3, 6.0)
			var k := floorf(raw / step)
			relief = (k + smoothstep(0.75, 1.0, raw / step - k)) * step
		"volcano":  # one cone (a crater on top) over gentle slopes
			var vd := local.distance_to(f.volcano) / 0.6
			var cone := pow(clampf(1.0 - vd, 0.0, 1.0), 1.7)
			relief = rolling * peak * 0.2 + cone * peak * 1.6 - smoothstep(0.88, 1.0, 1.0 - vd) * peak * 0.35
	var h := lerpf(SEA_BED, 1.5 + relief * smoothstep(0.0, 0.25, inland), land)
	for town: Dictionary in isl.get("towns", []):  # towns sit on flat ground (a hill town: on its hill)
		var td := Vector2(x, z).distance_to(Vector2(town.pos[0], town.pos[1]))
		if td >= float(town.radius) * 1.6:
			continue
		var flat := 1.0 - smoothstep(float(town.radius), float(town.radius) * 1.6, td)
		var th: float = float(town.height) if float(town.get("hill", 0.0)) <= 0.0 else TownPlan.ground_y(town, Vector2(x, z))
		h = lerpf(h, th, flat)
	return h
