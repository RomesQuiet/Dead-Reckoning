extends RefCounted
const TownPlan := preload("res://src/sim/town_plan.gd")
## Ground height of the big generated islands (M2.1), anywhere in the sea. Pure + deterministic: the same
## island list gives the same ground, so chunks built at different times always meet without cracks.
## islands: [{"pos": [x, z], "radius", "peak", "seed", "towns": [{"pos": [x, z], "radius", "height"}]}]
## (the same dictionaries src/sim/worldgen.gd makes and saves).

const SEA_BED := -6.0  ## (old flat shelf depth; kept for callers) the sea floor now varies: _seabed()
const OPEN_SEA := -30.0  ## the open sea's floor (+- OPEN_VARY): deep blue water you swim over
const OPEN_VARY := 8.0
const WATER_LEVEL := -0.4  ## the sea's surface (player.gd WATER_LEVEL)
const SHOAL_TOP := -1.7  ## sandbars rise to here, no higher: a boat's keel (y -0.3 - ~1 m) still clears them
const CELL := 64.0  ## river index cell (m)
const TOWN_BANK := 1.5  ## a river's bank in a town (metres from the water's edge to the street)
const RIVER_BELOW_TOWN := 1.2  ## a river through a town runs this far under its streets
const FALL_MIN := 10.0  ## a river dropping more than this in one step of its course becomes a waterfall
const FALL_RUN := 2.5  ## ...falling over this many metres (a near-vertical sheet)
const MESA_TOP := 150.0  ## tablelands rise no higher than this (cliffs of 45 m at most)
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
var _detail: Array = []  ## fine bumps and crags (a few metres across), added to the relief
var _crag: Array = []  ## crags, ribs and gullies on the high ground (more the higher and the steeper the relief)
var _mask: Array = []  ## where on the island the mountains are (the rest is plains/hills)
var _form: Array = []  ## {shape, lobes, angle, style, bay, volcano}
var _sea: Array = []  ## per island: the shelf's bumps and sandbars
var _open := FastNoiseLite.new()  ## the open sea floor
var _river_cells: Array = []  ## per island: {Vector2i cell: [[river, segment], ...]}


func _init(island_list: Array) -> void:
	islands = island_list
	_open.seed = 4242
	_open.frequency = 1.0 / 900.0
	for isl: Dictionary in islands:
		var sea := FastNoiseLite.new()
		sea.seed = int(isl.seed) + 4
		sea.frequency = 1.0 / 180.0
		sea.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		_sea.append(sea)
		_river_cells.append(_index_rivers(isl))
		var hill := FastNoiseLite.new()
		hill.seed = int(isl.seed)
		hill.frequency = 1.0 / 320.0
		hill.fractal_octaves = 4  # (finest ~20 m across)
		_hill.append(hill)
		var detail := FastNoiseLite.new()  # 2026-12-06: the bigger islands looked smooth: fine bumps on top of the hills
		detail.seed = int(isl.seed) + 5
		detail.frequency = 1.0 / 26.0
		detail.fractal_octaves = 3
		_detail.append(detail)
		var crag := FastNoiseLite.new()  # 2026-12-14 (developer: "mountains don't look good"): broken ridges and gullies up high
		crag.seed = int(isl.seed) + 9
		crag.frequency = 1.0 / 95.0  # (broader: at 70 m ridged it made sawtooth peaks)
		crag.fractal_type = FastNoiseLite.FRACTAL_FBM
		crag.fractal_octaves = 4
		crag.fractal_gain = 0.55
		_crag.append(crag)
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
		ridge.frequency = 1.0 / maxf(float(isl.radius) * 0.55, 120.0)
		ridge.fractal_octaves = clampi(int(ceil(log(1.0 / ridge.frequency / 45.0) / log(2.0))), 4, 7)  # bigger islands: more octaves, so the finest crests stay ~45 m (not 300)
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
	var best := OPEN_SEA + _open.get_noise_2d(x, z) * OPEN_VARY
	for i in islands.size():
		var isl: Dictionary = islands[i]
		var d := Vector2(x, z).distance_to(Vector2(isl.pos[0], isl.pos[1]))
		if d < float(isl.radius) * BOUND:
			best = maxf(best, _island_height(i, isl, x, z, d))
	return best


## height() on a HEIGHT_GRID-metre grid, remembered (the terrain never changes within a world) and blended between the
## 4 corners: ~10x cheaper. For callers that only need the ground roughly (within a few cm), e.g. walkers' routes.
const HEIGHT_GRID := 0.6
const HEIGHT_CACHE_MAX := 600000  ## corners remembered before the store is emptied (~60 MB at most)
var _hcache := {}
var known := Callable()  ## (x, z) -> the height where the ground is already laid, or NAN (terrain_view.gd: it has the near chunks worked out)


func height_fast(x: float, z: float) -> float:
	if known.is_valid():
		var h: float = known.call(x, z)
		if not is_nan(h):
			return h
	var gx := x / HEIGHT_GRID
	var gz := z / HEIGHT_GRID
	var ix := floori(gx)
	var iz := floori(gz)
	var fx := gx - ix
	var fz := gz - iz
	return lerpf(lerpf(_corner(ix, iz), _corner(ix + 1, iz), fx), lerpf(_corner(ix, iz + 1), _corner(ix + 1, iz + 1), fx), fz)


func _corner(ix: int, iz: int) -> float:
	var key := Vector2i(ix, iz)
	var h: Variant = _hcache.get(key)
	if h == null:
		if _hcache.size() >= HEIGHT_CACHE_MAX:
			_hcache.clear()
		h = height(ix * HEIGHT_GRID, iz * HEIGHT_GRID)
		_hcache[key] = h
	return h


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
	var h := _ground(i, isl, x, z)
	var in_town := 0.0
	for town: Dictionary in isl.get("towns", []):  # towns sit on flat ground (a hill town: on its hill)
		var td := Vector2(x, z).distance_to(Vector2(town.pos[0], town.pos[1]))
		if td >= float(town.radius) * 1.6:
			continue
		var flat := 1.0 - smoothstep(float(town.radius), float(town.radius) * 1.6, td)
		var th: float = float(town.height) if float(town.get("hill", 0.0)) <= 0.0 else TownPlan.ground_y(town, Vector2(x, z))
		h = lerpf(h, th, flat)
		in_town = maxf(in_town, flat)
	for pad: Dictionary in isl.get("pads", []):  # Marine bases, fortresses, shipyards (src/sim/sites.gd): flat land, the sea stays sea
		var pd := Vector2(x, z).distance_to(Vector2(pad.pos[0], pad.pos[1]))
		if pd >= float(pad.radius) * 1.3 or h < -0.5:
			continue
		var flat := 1.0 - smoothstep(float(pad.radius), float(pad.radius) * 1.3, pd)
		h = lerpf(h, float(pad.height), flat)
		in_town = maxf(in_town, flat)
	return _carve(i, isl, x, z, h, in_town)  # after the towns: a river through a town cuts its channel in the town's ground


## The sea floor round an island: a shelf falling from the beach to the deep, bumpy, with sandbars on it.
func _seabed(i: int, x: float, z: float, r: float) -> float:
	var t := smoothstep(1.0, BOUND, r)
	var bed := lerpf(-2.5, OPEN_SEA, t) + _open.get_noise_2d(x, z) * OPEN_VARY * t
	var bars := pow(maxf(_sea[i].get_noise_2d(x, z), 0.0), 3.0) * 14.0 * (1.0 - t)  # ridged noise: long sand ridges
	return minf(bed + bars, SHOAL_TOP)


## Land and sea floor, before rivers, lakes and towns.
func _ground(i: int, isl: Dictionary, x: float, z: float) -> float:
	var rad := float(isl.radius)
	var f: Dictionary = _form[i]
	var local := (Vector2(x, z) - Vector2(isl.pos[0], isl.pos[1])) / rad
	var r: float = _shape_r(f, local) + _warp[i].get_noise_2d(x, z) * WARP
	var land := smoothstep(0.0, 1.0, clampf((1.0 - r) / BEACH, 0.0, 1.0))
	var bed := _seabed(i, x, z, r)
	if land <= 0.0:
		return bed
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
			relief = rolling * peak * 0.25 + ridges * peak * 1.8 * maxf(where, 0.35)
		"mixed":  # mountains on one part of the island, open plains on the rest
			relief = rolling * peak * 0.15 + ridges * peak * 1.9 * where
		"plateau":  # flat-topped tablelands with cliffs between steps (mesas)
			var top := minf(peak, MESA_TOP)  # (a step is 30% of this: uncapped, a tall island had 160 m walls, grey towers)
			var raw := rolling * top * 1.2
			var step := maxf(top * 0.3, 6.0)
			var k := floorf(raw / step)
			relief = (k + smoothstep(0.65, 1.0, raw / step - k)) * step
		"volcano":  # one cone (a crater on top) over gentle slopes
			var vd := local.distance_to(f.volcano) / 0.6
			var cone := pow(clampf(1.0 - vd, 0.0, 1.0), 1.7)
			relief = rolling * peak * 0.2 + cone * peak * 1.6 - smoothstep(0.88, 1.0, 1.0 - vd) * peak * 0.35
	var bumps: float = _detail[i].get_noise_2d(x, z) * clampf(peak * 0.02, 0.4, 2.0) * (0.25 if f.style == "plateau" else 1.0)  # (mesa tops stay flat)
	# Knolls, dells and ledges away from the shore (2027-01-01: the land read as one smooth sheet).
	var knoll: float = _detail[i].get_noise_2d(x * 0.29 + 500.0, z * 0.29)
	bumps += (knoll + 0.35 * smoothstep(0.25, 0.33, knoll)) * clampf(peak * 0.07, 2.0, 5.0) * smoothstep(0.1, 0.4, inland) * (1.0 - smoothstep(0.15, 0.5, relief / maxf(peak, 1.0))) * ({"plateau": 0.25, "mountains": 0.0, "volcano": 0.5, "mixed": 0.6}.get(f.style, 1.0))
	# Up high the ground breaks into crags (2026-12-14): ridged noise, stronger toward the tops of the relief (lowland,
	# towns and mesa tops untouched). Ribs stand out, gullies cut down; up to ~8% of the peak (12 m at most).
	var high := clampf((relief / maxf(peak, 1.0) - 0.3) / 0.9, 0.0, 1.0)
	if high > 0.0 and f.style != "plateau":
		var cr: float = _crag[i].get_noise_2d(x, z)  # -1..1, ridged: sharp crests
		bumps += (cr - 0.1) * minf(peak * 0.06, 9.0) * high * high
	return lerpf(bed, 1.5 + (relief + bumps) * smoothstep(0.0, 0.25, inland), land)


# --- Rivers and lakes (developer 2026-12-04). Data in the island dict (island.rivers / island.lakes), planned by
# plan_water() before any town and trimmed out of towns (trim_water), like towns themselves: the terrain only reads it.
# river: {"pts": [[x, z, surface, width], ...], "depth"}; lake: {"pos": [x, z], "r", "level", "depth"}.

func _index_rivers(isl: Dictionary) -> Dictionary:
	var cells := {}
	var rivers: Array = isl.get("rivers", [])
	for ri in rivers.size():
		var pts: Array = rivers[ri].pts
		for si in pts.size() - 1:
			var a := Vector2(pts[si][0], pts[si][1])
			var b := Vector2(pts[si + 1][0], pts[si + 1][1])
			var reach := maxf(float(pts[si][3]), float(pts[si + 1][3])) * 1.5 + 6.0  # channel + banks
			var lo := Vector2i(floori((minf(a.x, b.x) - reach) / CELL), floori((minf(a.y, b.y) - reach) / CELL))
			var hi := Vector2i(floori((maxf(a.x, b.x) + reach) / CELL), floori((maxf(a.y, b.y) + reach) / CELL))
			for cx in range(lo.x, hi.x + 1):
				for cz in range(lo.y, hi.y + 1):
					var key := Vector2i(cx, cz)
					if not cells.has(key):
						cells[key] = []
					cells[key].append([ri, si])
	return cells


## The nearest river spot to p: {dist, surface, width} (dist INF when no river is near).
func _river_near(i: int, isl: Dictionary, x: float, z: float) -> Dictionary:
	var best := {"dist": INF, "surface": WATER_LEVEL, "width": 0.0}
	var list: Array = _river_cells[i].get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
	if list.is_empty():
		return best
	var p := Vector2(x, z)
	var rivers: Array = isl.rivers
	for e: Array in list:
		var pts: Array = rivers[e[0]].pts
		var pa: Array = pts[e[1]]
		var pb: Array = pts[e[1] + 1]
		var a := Vector2(pa[0], pa[1])
		var b := Vector2(pb[0], pb[1])
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var dist := p.distance_to(a + ab * t)
		if dist < best.dist:
			best = {"dist": dist, "surface": lerpf(float(pa[2]), float(pb[2]), t), "width": lerpf(float(pa[3]), float(pb[3]), t), "depth": float(rivers[e[0]].depth)}
	return best


## Rivers cut channels with sloping banks; lakes sit in bowls.
func _carve(i: int, isl: Dictionary, x: float, z: float, h: float, in_town := 0.0) -> float:
	# lakes first: a river's banks win over a lake's rim (a lake beside a river must not cut its bank away)
	for lake: Dictionary in isl.get("lakes", []):
		var ld := Vector2(x, z).distance_to(Vector2(lake.pos[0], lake.pos[1]))
		var lr := float(lake.r)
		if ld < lr:
			h = minf(h, float(lake.level) - float(lake.depth) * (1.0 - pow(ld / lr, 2.0)) - 0.05)
		elif ld < lr * 1.3:
			h = minf(h, lerpf(float(lake.level) + 0.15, h, smoothstep(lr, lr * 1.3, ld)))
	if isl.has("rivers"):
		var rv := _river_near(i, isl, x, z)
		var half: float = rv.width * 0.5
		var bank: float = lerpf(rv.width + 4.0, TOWN_BANK, in_town)  # in a town: a narrow stone-edged channel, the streets right up to it
		# The bed is the bed even over a dip, and the banks rise to hold the water there (a levee): no river hangs in the air.
		if rv.dist < half:
			h = float(rv.surface) - float(rv.depth) * (1.0 - pow(rv.dist / half, 2.0)) - 0.05
		elif rv.dist < half + bank:
			var edge := float(rv.surface) + 0.15
			var f := smoothstep(half, half + bank, rv.dist)
			h = lerpf(edge, h, f) if h > edge else lerpf(edge + 0.3, h, f * f)
		if rv.dist >= half and rv.dist < INF:
			h = maxf(h, _other_banks(i, isl, x, z, h, bank))
	return h


## Two channels side by side at different levels (a river passing a lower one, or itself further down): the lower
## one's banks must not cut away the higher one's. The highest bank any river nearby needs here (-INF = none).
func _other_banks(i: int, isl: Dictionary, x: float, z: float, h: float, bank: float) -> float:
	var list: Array = _river_cells[i].get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
	var need := -INF
	if list.size() < 2:
		return need
	var p := Vector2(x, z)
	var rivers: Array = isl.rivers
	for e: Array in list:
		var pts: Array = rivers[e[0]].pts
		var pa: Array = pts[e[1]]
		var pb: Array = pts[e[1] + 1]
		var a := Vector2(pa[0], pa[1])
		var ab := Vector2(pb[0], pb[1]) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var dist := p.distance_to(a + ab * t)
		var half := lerpf(float(pa[3]), float(pb[3]), t) * 0.5
		if dist < half or dist >= half + bank:
			continue
		var edge := lerpf(float(pa[2]), float(pb[2]), t) + 0.15
		if edge > h:
			var f := smoothstep(half, half + bank, dist)
			need = maxf(need, lerpf(edge + 0.3, h, f * f))
	return need


## Where the water's surface is here: the sea (WATER_LEVEL), or a lake's or river's if you're in one. Swimming,
## plants and settlements ask this.
func water_at(x: float, z: float) -> float:
	var s := WATER_LEVEL
	for i in islands.size():
		var isl: Dictionary = islands[i]
		if Vector2(x, z).distance_to(Vector2(isl.pos[0], isl.pos[1])) >= float(isl.radius) * BOUND:
			continue
		for lake: Dictionary in isl.get("lakes", []):
			if Vector2(x, z).distance_to(Vector2(lake.pos[0], lake.pos[1])) < float(lake.r):
				s = maxf(s, float(lake.level))
		if isl.has("rivers"):
			var rv := _river_near(i, isl, x, z)
			if rv.dist < float(rv.width) * 0.5:
				s = maxf(s, float(rv.surface))
	return s


## How the water moves here (m/s, x and z): a river runs downstream, faster the steeper its bed and in mid-channel,
## and fast over a waterfall; a lake only drifts a little before the wind (Terrain callers add the sea's own current
## for the open sea: World.current_at). Zero on land. Swimmers, boats and anything floating ask this.
func flow_at(x: float, z: float, wind := Vector2.ZERO) -> Vector2:
	for i in islands.size():
		var isl: Dictionary = islands[i]
		if Vector2(x, z).distance_to(Vector2(isl.pos[0], isl.pos[1])) >= float(isl.radius) * BOUND:
			continue
		if isl.has("rivers"):
			var rv := _river_near(i, isl, x, z)
			if rv.dist < float(rv.width) * 0.5:
				var list: Array = _river_cells[i].get(Vector2i(floori(x / CELL), floori(z / CELL)), [])
				var p := Vector2(x, z)
				var best := INF
				var out := Vector2.ZERO
				for e: Array in list:
					var pts: Array = isl.rivers[e[0]].pts
					var pa: Array = pts[e[1]]
					var pb: Array = pts[e[1] + 1]
					var a := Vector2(pa[0], pa[1])
					var b := Vector2(pb[0], pb[1])
					var ab := b - a
					var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
					var d := p.distance_to(a + ab * t)
					if d < best and ab.length() > 0.01:
						best = d
						var drop := maxf(float(pa[2]) - float(pb[2]), 0.0)
						var slope := drop / ab.length()
						var speed := clampf(0.35 + 9.0 * sqrt(slope), 0.3, 3.5)
						if is_fall(pa, pb):
							speed = 5.5  # over the lip of a waterfall
						out = ab.normalized() * speed * (1.0 - 0.55 * pow(d / maxf(float(rv.width) * 0.5, 0.01), 2.0))  # slower at the banks
				return out
		for lake: Dictionary in isl.get("lakes", []):
			if Vector2(x, z).distance_to(Vector2(lake.pos[0], lake.pos[1])) < float(lake.r):
				return wind * 0.2  # a lake: the surface drifts before the wind
	return Vector2.ZERO


## Rivers (from high ground downhill to the sea, a lake where one gets stuck) and lakes for island i, from its own
## seed. Call before towns exist; worldgen stores the result in the island and later trims it out of towns.
func plan_water(i: int) -> Dictionary:
	var isl: Dictionary = islands[i]
	var rad := float(isl.radius)
	var center := Vector2(isl.pos[0], isl.pos[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(isl.seed) + 11
	var rivers: Array = []
	var lakes: Array = []
	var dry := str(isl.get("biome", "")) in ["desert", "badlands"]
	var wet := str(isl.get("biome", "")) in ["swamp", "jungle"]
	var n_rivers := 0 if isl.get("template") == "start" else int(round(rad / 900.0 * rng.randf_range(0.6, 1.5) * (0.3 if dry else 1.0)))
	var step := clampf(rad / 40.0, 25.0, 70.0)
	for attempt in n_rivers * 3:
		if rivers.size() >= n_rivers:
			break
		var src := Vector2.ZERO
		var src_h := -INF
		for k in 14:  # the highest of a few spots inland
			var q := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.05, 0.6) * rad
			var hq := _ground(i, isl, q.x, q.y)
			if hq > src_h:
				src_h = hq
				src = q
		if src_h < 12.0:
			continue
		var surf := src_h - 0.6
		var dir := (src - center).normalized() if src.distance_to(center) > 1.0 else Vector2.from_angle(rng.randf() * TAU)
		var pts: Array = [[src.x, src.y, surf]]
		var p := src
		var to_sea := false
		var stuck := false
		for n in 160:
			var best_q := p
			var best_h := INF
			var best_cost := INF
			for a_deg: float in [-70.0, -40.0, -20.0, 0.0, 20.0, 40.0, 70.0]:
				var q := p + dir.rotated(deg_to_rad(a_deg)) * step
				var hq := _ground(i, isl, q.x, q.y)
				var cost := hq + absf(a_deg) / 70.0 * 1.5  # downhill first, then straight on
				if cost < best_cost:
					best_cost = cost
					best_h = hq
					best_q = q
			if best_h > surf + 8.0:
				stuck = true  # a hollow: the river ends in a lake
				break
			dir = (best_q - p).normalized()
			p = best_q
			surf = maxf(minf(surf, best_h - 0.6), WATER_LEVEL)
			pts.append([p.x, p.y, surf])
			if best_h < WATER_LEVEL:
				to_sea = true
				break
			var joined := false
			for o: Dictionary in rivers:  # meets another river: it flows into it
				for op: Array in o.pts:
					if p.distance_to(Vector2(op[0], op[1])) < step * 0.8:
						joined = true
			if joined:
				break
		if pts.size() < 6:
			continue
		# A long step down a mountainside follows the ground in short steps (2026-12-12: a step of 70 m kept its water at the
		# top and then dropped 290 m at once: a river hanging in the air over the slope and a 290 m slab of a waterfall).
		# Down a slope the water now runs in rapids; only where the ground itself drops like a cliff is it a waterfall.
		var dense: Array = [pts[0]]
		for j in range(1, pts.size()):
			var a: Array = dense[-1]
			var b: Array = pts[j]
			var pa := Vector2(a[0], a[1])
			var pb := Vector2(b[0], b[1])
			if true:  # (every step: a dip between two points must not leave the water hanging over it either)
				var steep := float(a[2]) - float(b[2]) > FALL_MIN * 0.5
				var pieces := clampi(ceili(pa.distance_to(pb) / (5.0 if steep else 9.0)), 1, 30)
				var s := float(a[2])
				for m in range(1, pieces):
					var q := pa.lerp(pb, float(m) / pieces)
					s = maxf(minf(s, _ground(i, isl, q.x, q.y) - 0.6), float(b[2]))
					dense.append([q.x, q.y, s])
			dense.append(b)
		pts = dense
		# Where the water drops more than FALL_MIN in one step it runs level, then falls (a waterfall: is_fall()).
		var k := 1
		while k < pts.size():
			var up: Array = pts[k - 1]
			var down: Array = pts[k]
			var run := Vector2(up[0], up[1]).distance_to(Vector2(down[0], down[1]))
			if float(up[2]) - float(down[2]) > FALL_MIN and run > FALL_RUN * 2.0:
				var lip := Vector2(up[0], up[1]).lerp(Vector2(down[0], down[1]), 1.0 - FALL_RUN / run)
				pts.insert(k, [lip.x, lip.y, float(up[2])])
				k += 1
			k += 1
		var wmax := clampf(rad / 120.0, 8.0, 26.0)
		for j in pts.size():
			pts[j].append(lerpf(4.0, wmax, float(j) / float(pts.size() - 1)))
		if to_sea:
			var last: Array = pts[-1]
			pts.append([float(last[0]) + dir.x * step, float(last[1]) + dir.y * step, WATER_LEVEL, float(last[3]) * 1.3])  # the mouth
		rivers.append({"pts": pts, "depth": clampf(wmax * 0.18, 1.6, 3.2)})
		if stuck:
			var lake := _lake_at(i, isl, p, rng.randf_range(40.0, 120.0))
			if not lake.is_empty():
				lakes.append(lake)
	var n_lakes := int(round(rad / 1500.0 * rng.randf_range(0.0, 2.0) * (3.0 if wet else (0.2 if dry else 1.0))))
	for k in n_lakes * 4:
		if lakes.size() >= n_lakes + rivers.size():
			break
		var q := center + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.1, 0.65) * rad
		var hq := _ground(i, isl, q.x, q.y)
		if hq < 4.0 or hq > float(isl.peak) * 0.6:
			continue
		var lake := _lake_at(i, isl, q, rng.randf_range(50.0, minf(220.0, rad * 0.08)))
		if not lake.is_empty():
			lakes.append(lake)
	return {"rivers": rivers, "lakes": lakes}


## A waterfall: the stretch of a river from point a (its lip) to point b (its foot) falls steeper than 1 in 1.
static func is_fall(a: Array, b: Array) -> bool:
	return float(a[2]) - float(b[2]) > maxf(Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])), FALL_MIN * 0.5)


## A lake at p if the ground round it holds the water: the level sits just under the lowest of the shore.
func _lake_at(i: int, isl: Dictionary, p: Vector2, r: float) -> Dictionary:
	var low := INF
	for k in 16:
		for reach: float in [1.0, 1.35]:  # (and a little beyond: a lake on a ledge of a hillside spills over its rim)
			var q := p + Vector2.from_angle(TAU * k / 16.0) * r * reach
			low = minf(low, _ground(i, isl, q.x, q.y))
	var level := low - 0.5
	if level < _ground(i, isl, p.x, p.y) - 6.0 or level < 2.0:
		return {}  # the ground falls away on some side (or it's the beach): no bowl to hold it
	return {"pos": [p.x, p.y], "r": r, "level": level, "depth": clampf(r * 0.04, 2.5, 7.0)}


## Towns come after the water: a river runs on through a town whose middle it keeps clear of (bridged,
## worldgen._river_through), else it stops at the town's edge (and goes on beyond it); lakes in a town's way go.
static func trim_water(island: Dictionary) -> void:
	var towns: Array = island.get("towns", [])
	var in_town := func(x: float, z: float, extra: float, river: int) -> bool:
		for t: Dictionary in towns:
			if river in t.get("rivers_through", []):
				continue  # (worldgen._river_through: it runs through this one, bridged)
			if Vector2(x, z).distance_to(Vector2(t.pos[0], t.pos[1])) < float(t.radius) * 1.6 + extra:
				return true
		return false
	var kept: Array = []
	var rivers: Array = island.get("rivers", [])
	for ri in rivers.size():
		var river: Dictionary = rivers[ri]
		var piece: Array = []
		for pt: Array in river.pts:
			if in_town.call(float(pt[0]), float(pt[1]), float(pt[3]) * 2.0 + 6.0, ri):
				if piece.size() >= 4:
					kept.append({"pts": piece, "depth": river.depth})
				piece = []
			else:
				piece.append(pt)
		if piece.size() >= 4:
			kept.append({"pts": piece, "depth": river.depth})
	island.rivers = kept
	island.lakes = island.get("lakes", []).filter(func(l: Dictionary) -> bool: return not in_town.call(float(l.pos[0]), float(l.pos[1]), float(l.r) * 1.3 + 6.0, -1))
	for t: Dictionary in towns:
		if t.has("rivers_through"):
			t.river = not t.rivers_through.is_empty()  # (the numbers change once trimmed: keep only that one runs through)
			t.erase("rivers_through")
