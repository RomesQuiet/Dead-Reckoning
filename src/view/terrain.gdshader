shader_type spatial;
render_mode depth_draw_opaque;
global uniform vec4 sun_dir;
// Ground (art pass, 2026-12-14; photos of 2026-12-25): real CC0 materials (assets/textures/baked/ground_*, layer order =
// tools/surfaces.json "ground") blended by their own height maps, so grass grows between stones and sand fills the cracks instead of
// a soft cross-fade. Zones from UV.x (0 sand, 1 grass, 2 rock), the biome's hue from the vertex colour, slope picks rock,
// cliff and layered stone (three-sided mapping on steep faces), noise picks patches of earth, gravel, moss and mud.
// Detail fades with distance and a second, larger copy of each texture hides the tiling far off.
// UV.y = metres to the nearest street edge (streets are painted, not laid).

uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic; // RGB colour, A height
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic; // RG normal, B rough, A ao
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap; // grey noise, made in terrain_view.gd
uniform float near_cut = 0.0; // the rough far copies are not drawn this close: they poke above the real ground
#include "res://src/view/surf.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
global uniform float wetness;
uniform float stones_to = 0.0;  // metres: how far the real paving stones are drawn
global uniform float rain;

const int SAND = 0;
const int GRASS = 1;
const int MEADOW = 2;
const int FOREST = 3;
const int GRAVEL = 4;
const int ROCK = 5;
const int CLIFF = 6;
const int STRATA = 7;
const int MOSS = 8;
const int MUD = 9;
const int DARK = 10;
const int PAVING = 11;
const int SNOW = 12;
// Those are parts to play (sand, turf, bare patches...). Which PHOTO plays them depends on the island (2026-12-29, developer: "way more
// environmental diversity"): one row for each kind of land, in the order of terrain_view.LANDS. It costs nothing: still one photo a part.
const int LAND[156] = int[156](
//	sand gras mead bare grvl rock clif stra moss mud  dark pave
	0,   1,   2,   3,   4,   5,   6,   7,   8,   9,   10,  11,   // (none)
	15,  1,   2,   17,  4,   5,   6,   7,   8,   9,   10,  11,   // tropical: rippled sand, leaves on the ground
	0,   1,   2,   3,   27,  5,   6,   7,   8,   9,   10,  11,   // temperate
	0,   1,   25,  16,  27,  5,   6,   7,   8,   16,  10,  11,   // autumn: fallen leaves
	27,  1,   25,  18,  27,  5,   6,   7,   8,   9,   10,  11,   // snowy: shingle, needles
	0,   14,  14,  24,  4,   23,  23,  7,   5,   24,  10,  11,   // desert: gravelly sand, cracked clay, sandstone
	28,  28,  28,  25,  28,  10,  10,  10,  8,   28,  10,  11,   // volcanic: cinders
	26,  1,   17,  26,  26,  5,   6,   7,   8,   26,  10,  11,   // swamp: peat
	14,  25,  25,  13,  4,   23,  6,   7,   5,   13,  10,  11,   // savanna: dry grass, red earth
	27,  1,   25,  25,  27,  8,   6,   6,   8,   26,  10,  11,   // highland: heath, shingle
	0,   1,   2,   19,  4,   5,   6,   7,   8,   9,   10,  11,   // blossom: petals
	13,  13,  14,  24,  4,   23,  7,   7,   23,  13,  10,  11,   // badlands: red earth, cracked clay, layered cliffs
	0,   1,   17,  17,  26,  8,   6,   7,   8,   17,  10,  11);  // jungle: leaves and roots
const int PAVED[8] = int[8](11, 11, 21, 20, 22, 20, 22, 11);  // by who built the town: none, harbour, whitewash, thatch, northern, adobe, blackstone
// metres one texture covers (ground sets are ~2 m photos; rock faces look right much bigger). Every one goes a whole number
// of times into 64 m, the size of a ground chunk: so a chunk can count from its own corner. Counting from the middle of
// the sea went in 8 mm steps out at the far islands, and the ground there looked woven.
const float SPAN[29] = float[29](64.0 / 21.0, 64.0 / 28.0, 64.0 / 22.0, 64.0 / 25.0, 64.0 / 24.0, 64.0 / 13.0, 8.0, 64.0 / 6.0, 64.0 / 21.0, 64.0 / 24.0, 64.0 / 13.0, 64.0 / 26.0,
	4.0, 64.0 / 22.0, 64.0 / 24.0, 8.0, 64.0 / 30.0, 64.0 / 27.0, 64.0 / 30.0, 64.0 / 26.0, 64.0 / 24.0, 64.0 / 22.0, 64.0 / 25.0, 64.0 / 9.0, 4.0, 64.0 / 24.0, 64.0 / 18.0, 64.0 / 34.0, 64.0 / 30.0);

// how bright each one lies next to the others (one place to tune it, instead of baking the pictures again)
const float LIFT[29] = float[29](1.0, 0.40, 0.40, 1.15, 0.72, 0.95, 0.90, 1.1, 0.75, 1.0, 1.0, 0.95,
	1.0, 0.75, 0.80, 0.95, 0.80, 0.85, 0.85, 0.60, 0.85, 0.75, 0.58, 0.80, 0.75, 0.42, 0.90, 0.80, 0.9);  // (a green field reflects about a tenth of the light, dry soil a sixth, sand a quarter)
// how much each photo lets the island's colour take it over (1 = turf, 0 = keeps its own)
const float TAKES[29] = float[29](0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,  0.0, 0.30, 0.45, 0.0, 0.10, 0.25, 0.10, 0.12, 0.0, 0.0, 0.0, 0.0, 0.30, 1.0, 0.0, 0.0, 0.1);
const float SOIL_TINT = 0.6;  // how much the biome's colour takes over the grassland photos (grass.gdshader works with the same number)
const float BLADE = 1.12;     // how much brighter a field of blades is than its soil: far off, where no blades are drawn, the ground takes it over

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));  // (4x smoothing reads past a triangle's edge: below 0 = a broken pixel, a white ball in the glow)
#endif
}

varying vec3 wpos;
varying vec2 lpos;  // the same place, counted from the corner of its 64 m square
varying vec3 wnor;
varying flat int land;   // which row of LAND (terrain_view: UV2.y)
varying flat int folk;   // who built the towns here (PAVED)
varying float broad_ny;  // (2026-12-16) how level the ground is over ±8 m (terrain_view._grid_arrays UV2.x; 0 = not given)

varying vec3 eye_way;  // from the eye to here (world directions, counted from the eye: no far-out rounding)
varying flat vec3 deep_pave;  // for the depth near you: photo, metres it covers, how deep (looked up here: in the pixels a lookup by a changing number is slow)
varying flat vec3 deep_sand;
varying flat vec3 deep_grit;
varying flat vec3 deep_rock;
varying flat vec3 deep_mud;
vec3 deep_of(int photo, float d) {
	return vec3(float(photo), SPAN[photo], d);
}
void vertex() {
	eye_way = mat3(INV_VIEW_MATRIX) * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lpos = VERTEX.xz + mod(MODEL_MATRIX[3].xz, 64.0);
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	broad_ny = UV2.x;
	int kind = int(UV2.y + 0.5);
	land = clamp(kind % 16, 0, 12);
	folk = clamp(kind / 16, 0, 7);
	deep_pave = deep_of(PAVED[folk], 0.075);
	deep_sand = deep_of(LAND[land * 12 + SAND], 0.05);
	deep_grit = deep_of(LAND[land * 12 + GRAVEL], 0.08);
	deep_rock = deep_of(LAND[land * 12 + ROCK], 0.10);
	deep_mud = deep_of(LAND[land * 12 + MUD], 0.06);
}

struct Mat {
	vec4 alb;   // rgb colour, a height
	vec4 nrao;  // world normal in xyz (after decode), w unused
	float rough;
	float ao;
};

// One material at this spot: flat ground reads it once from above, steep ground from three sides.
Mat sample_layer(int layer, vec3 p, vec3 n, float detail) {
	Mat m;
	float s = 1.0 / SPAN[layer];
	if (detail < 0.01) {  // far off: the colour only (no relief, roughness or shade maps: they can't be seen)
		m.nrao = vec4(n, 0.0);
		m.rough = 0.85;
		m.ao = 1.0;
		if (n.y > 0.8) {
			m.alb = texture(albedo_tex, vec3(p.xz * s, float(layer)));
		} else {
			vec3 b = pow(abs(n), vec3(6.0));
			b /= b.x + b.y + b.z;
			m.alb = texture(albedo_tex, vec3(vec2(p.z, -p.y) * s, float(layer))) * b.x + texture(albedo_tex, vec3(p.xz * s, float(layer))) * b.y + texture(albedo_tex, vec3(vec2(p.x, -p.y) * s, float(layer))) * b.z;
		}
		return m;
	}
	if (n.y > 0.8) {
		vec2 uv = p.xz * s;
		m.alb = texture(albedo_tex, vec3(uv, float(layer)));
		vec4 t = texture(nrao_tex, vec3(uv, float(layer)));
		vec2 tn = (t.rg * 2.0 - 1.0) * detail * 1.45;
		m.nrao = vec4(normalize(vec3(tn.x + n.x, n.y, -tn.y + n.z)), 0.0);
		m.rough = t.b;
		m.ao = t.a;
	} else {
		vec3 b = pow(abs(n), vec3(6.0));
		b /= b.x + b.y + b.z;
		vec2 ux = vec2(p.z, -p.y) * s;
		vec2 uy = p.xz * s;
		vec2 uz = vec2(p.x, -p.y) * s;
		vec4 ax = texture(albedo_tex, vec3(ux, float(layer)));
		vec4 ay = texture(albedo_tex, vec3(uy, float(layer)));
		vec4 az = texture(albedo_tex, vec3(uz, float(layer)));
		vec4 tx = texture(nrao_tex, vec3(ux, float(layer)));
		vec4 ty = texture(nrao_tex, vec3(uy, float(layer)));
		vec4 tz = texture(nrao_tex, vec3(uz, float(layer)));
		m.alb = ax * b.x + ay * b.y + az * b.z;
		vec2 nx = (tx.rg * 2.0 - 1.0) * detail;
		vec2 ny = (ty.rg * 2.0 - 1.0) * detail;
		vec2 nz = (tz.rg * 2.0 - 1.0) * detail;
		vec3 wx = vec3(n.x, n.y + nx.y, n.z + nx.x);
		vec3 wy = vec3(ny.x + n.x, n.y, -ny.y + n.z);
		vec3 wz = vec3(n.x + nz.x, n.y + nz.y, n.z);
		m.nrao = vec4(normalize(wx * b.x + wy * b.y + wz * b.z), 0.0);
		m.rough = tx.b * b.x + ty.b * b.y + tz.b * b.z;
		m.ao = tx.a * b.x + ty.a * b.y + tz.a * b.z;
	}
	return m;
}

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

float ring_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 rain_rings(vec2 p) {
	vec2 s = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p / 0.7 + float(layer) * vec2(0.37, 0.71);
		vec2 c = floor(q);
		float r0 = ring_hash(c + float(layer) * 13.1);
		vec2 centre = c + 0.25 + 0.5 * vec2(r0, ring_hash(c + 5.7));
		float life = fract(TIME * 1.3 + r0 * 7.0);
		vec2 d = q - centre;
		float dist = length(d);
		float wave = sin((dist - life * 0.55) * 40.0) * smoothstep(0.12, 0.0, abs(dist - life * 0.55)) * (1.0 - life);
		s += d / max(dist, 0.001) * wave * step(ring_hash(c + 2.3), rain * 0.9);
	}
	return s;
}

void fragment() {
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	if (near_cut > 0.0 && distance(wpos.xz, CAMERA_POSITION_WORLD.xz) < near_cut) {
		discard;
	}
	vec3 n = normalize(wnor);
	// rock or grass by the broad slope far off: the near ground's fine bumps made a rectangle of rock where it met the smoother far tiles
	float ny = broad_ny > 0.01 ? mix(n.y, broad_ny, smoothstep(40.0, 160.0, distance(wpos, CAMERA_POSITION_WORLD))) : n.y;
	float wide = texture(noise_tex, wpos.xz * 0.0031).r;          // ~300 m: whole meadows lighter or darker
	float patch = texture(noise_tex, wpos.xz * 0.017 + vec2(0.37, 0.11)).r;  // ~60 m
	float mid = texture(noise_tex, wpos.xz * 0.045 + vec2(0.71, 0.4)).r;     // ~20 m
	float fine = texture(noise_tex, wpos.xz * 0.11).r;              // a few metres

	// --- how much of each material wants this spot
	float z = UV.x;
	float ws = clamp(1.0 - z, 0.0, 1.0);
	float wg = clamp(1.0 - abs(z - 1.0), 0.0, 1.0);
	float wr = clamp(z - 1.0, 0.0, 1.0);
	vec3 biome = vcol(COLOR.rgb) * 1.35;
	float blum = lum(biome);
	float snow = smoothstep(0.62, 0.8, blum) * wr * smoothstep(0.5, 0.78, ny + (fine - 0.5) * 0.3 + (mid - 0.5) * 0.15);  // white tops = snow, but only where it can lie (steep rock shows through)
	float volcanic = smoothstep(0.06, 0.035, blum) * wr;  // near-black rock colour = lava stone. (2026-12-16) the SAME line as the rocks' (Flora.stones: sRGB luminance < 0.2 = linear x1.35 ~0.045): at 0.12 a grey-rock mountain drew black lava under grey boulders
	float lush = clamp((biome.g - max(biome.r, biome.b)) * 6.0 + 0.3, 0.0, 1.0);  // green biomes grow moss
	float steep = 1.0 - smoothstep(0.62, 0.86, ny + (fine - 0.5) * 0.14);
	float sheer = 1.0 - smoothstep(0.3, 0.55, ny + (mid - 0.5) * 0.2);

	float w[13];
	for (int i = 0; i < 13; i++) { w[i] = 0.0; }
	w[SAND] = ws * (1.0 - steep);
	float g = wg * (1.0 - steep);
	float earth = smoothstep(0.60, 0.80, patch + (fine - 0.5) * 0.42);  // (grass_view._earth: the same)
	w[GRASS] = g * (1.0 - earth) * mix(1.0, 0.45, smoothstep(0.4, 0.7, mid));
	w[MEADOW] = g * (1.0 - earth) * mix(0.05, 0.35, smoothstep(0.3, 0.8, mid));  // (softer: big light and dark patches read as camouflage)
	w[FOREST] = g * earth * (1.0 - 0.6 * smoothstep(0.55, 0.8, mid));
	w[GRAVEL] = g * earth * smoothstep(0.55, 0.8, mid) * 0.45 + ws * steep * 0.6;
	// flat ground above the rock line is an alpine meadow, not bare rock (2026-12-14: grassless valleys on mountain islands)
	float alpine = wr * smoothstep(0.84, 0.95, ny) * (1.0 - smoothstep(0.62, 0.8, blum));
	g += alpine * 0.9;
	w[GRASS] += alpine * 0.35;
	w[MEADOW] += alpine * 0.5;
	float rocky = (wr - alpine * 0.9) + steep * (1.0 - ws * 0.4);
	w[ROCK] = rocky * (1.0 - sheer) * (1.0 - volcanic) * (1.0 - snow);
	w[CLIFF] = rocky * sheer * (1.0 - volcanic) * (1.0 - snow) * (1.0 - smoothstep(0.45, 0.6, wide));
	w[STRATA] = rocky * sheer * (1.0 - volcanic) * (1.0 - snow) * smoothstep(0.45, 0.6, wide);
	w[DARK] = rocky * volcanic;
	w[MOSS] = rocky * lush * smoothstep(0.55, 0.8, n.y) * smoothstep(0.5, 0.7, fine + patch * 0.3) * 0.8;
	w[MUD] = g * smoothstep(0.7, 0.85, patch) * smoothstep(0.6, 0.8, wide) * 0.6;
	// snow lies about on the low ground of a snowy island: drifts, thin at their edges (grass_view._snowed: the same)
	float lies = 0.0;
	if (land == 4 && wpos.y > 1.6) {
		lies = smoothstep(0.44, 0.56, texture(noise_tex, wpos.xz * 0.023 + vec2(0.61, 0.23)).r * 0.72 + fine * 0.28) * smoothstep(0.55, 0.8, ny) * smoothstep(1.6, 3.0, wpos.y + (fine - 0.5) * 2.0);
	}
	lies = max(lies, snow);
	for (int i = 0; i < 12; i++) { w[i] *= 1.0 - lies * 0.92; }
	w[SNOW] = lies * 1.1;
	// streets: worn earth with patches of cobbles
	float road = 0.0;
	float joints = 0.0;  // under the real stones near you (dressing_view.gd): earth and shade between them
	if (UV.y < 3.5) {
		float jit = (texture(noise_tex, wpos.xz * 0.33).r - 0.5) * 1.5 + (fine - 0.5) * 0.7 + (patch - 0.5) * 0.8;
		road = 1.0 - smoothstep(-0.3, 0.5, UV.y + jit);
		float worn = (1.0 - smoothstep(0.0, 2.4, UV.y + jit * 1.6)) * 0.5;
		// most of a street is paved; feet and carts have worn it to earth in places, more in some towns than in others
		float laid = mix(0.30, 0.56, smoothstep(0.35, 0.65, wide));
		float cobble = smoothstep(laid - 0.07, laid + 0.07, texture(noise_tex, wpos.xz * 0.037 + vec2(0.7, 0.2)).r + (fine - 0.5) * 0.22);
		cobble *= 1.0 - smoothstep(-0.9, 0.1, UV.y + jit * 0.8);  // earth along the edges
		for (int i = 0; i < 13; i++) { w[i] *= 1.0 - max(road, worn) * (i == SNOW ? 0.8 : 1.0); }
		w[MUD] += worn + road * (1.0 - cobble) * 0.75;
		w[GRAVEL] += road * (1.0 - cobble) * 0.35 * smoothstep(0.35, 0.65, mid);
		w[PAVING] += road * cobble * 1.05;
		joints = road * smoothstep(0.4, 0.6, cobble) * (1.0 - smoothstep(stones_to - 9.0, stones_to - 1.0, dist));
	}

	// --- height blend: the material whose stones/tufts stand highest wins near a border
	float detail = 1.0 - smoothstep(35.0, 150.0, dist);  // relief only where it can be seen (beyond: colour only, much cheaper)
	float far_mix = smoothstep(25.0, 140.0, dist);        // far off, a 4x larger copy hides the repeat
	float best = 0.0;
	float hgt[13];
	int pic[13];
	for (int i = 0; i < 13; i++) {
		hgt[i] = 0.0;
		pic[i] = i == SNOW ? 12 : (i == PAVING ? PAVED[folk] : LAND[land * 12 + i]);
		if (w[i] > 0.02) {
			float s = 1.0 / SPAN[pic[i]];
			hgt[i] = texture(albedo_tex, vec3(lpos * s, float(pic[i]))).a;
			best = max(best, w[i] + hgt[i] * 0.6);
		}
	}
	float field = clamp(g, 0.0, 1.0) * (1.0 - road);
	float soft = mix(0.18, 0.44, field);  // stones and sand meet along their own edges, one soil fades into the next
	vec3 alb = vec3(0.0);
	vec3 nor = vec3(0.0);
	float rough = 0.0;
	float ao = 0.0;
	float total = 0.0;
	float soil = 0.0;  // how much of this spot is grassland (sand and stone beside it keep their own colours)
	float beach = 0.0;
	// near you the ground has real depth: the look goes on down into it until it meets a stone, and every stone throws its little
	// shadow (2026-12-30: "so flat"). Once a pixel, for the ground that lies on top: once a layer cost 2.7 ms.
	vec2 lp = lpos;
	float shade = 1.0;
	float close = 1.0 - smoothstep(4.5, 10.0, length(eye_way));
	if (close > 0.02 && n.y > 0.8) {
		// (whichever of these five lies on top; only turf is left out, the blades hide it)
		vec4 top = vec4(deep_pave, w[PAVING]);
		top = w[SAND] > top.w ? vec4(deep_sand, w[SAND]) : top;
		top = w[GRAVEL] > top.w ? vec4(deep_grit, w[GRAVEL]) : top;
		top = w[ROCK] > top.w ? vec4(deep_rock, w[ROCK]) : top;
		top = w[MUD] > top.w ? vec4(deep_mud, w[MUD]) : top;
		close *= smoothstep(0.2, 0.45, top.w);
		float s = 1.0 / top.y;
		float layer = top.x;
		vec2 uv = lpos * s;
		vec3 v = normalize(eye_way);
		vec2 run = v.xz / max(-v.y, 0.28) * top.z * s * close / 5.0;
		float level = 1.0;
		float h = 0.0;
		for (int i = 0; i < 5; i++) {
			h = textureLod(albedo_tex, vec3(uv, layer), 1.0).a;
			if (h >= level) {
				break;
			}
			level -= 0.2;
			uv += run;
		}
		lp = uv / s;
		float over = textureLod(albedo_tex, vec3(uv + normalize(sun_dir.xz + vec2(1e-4)) * 0.011, layer), 1.0).a - h;
		shade = 1.0 - clamp(over * 2.6, 0.0, 0.6) * close * smoothstep(0.02, 0.2, sun_dir.y) * smoothstep(1.0, 0.45, sun_dir.y);
	}
	for (int i = 0; i < 13; i++) {
		if (w[i] <= 0.02) continue;
		float k = max(w[i] + hgt[i] * 0.6 - best + soft, 0.0);
		if (k <= 0.0) continue;
		Mat m = sample_layer(pic[i], vec3(lp.x, wpos.y, lp.y), n, detail);
		if (far_mix > 0.01) {
			vec3 fa = texture(albedo_tex, vec3((wpos.xz * 0.25 + vec2(13.1, 7.7)) / SPAN[pic[i]], float(pic[i]))).rgb;  // (one look-up: only the colour, from above)
			m.alb.rgb = mix(m.alb.rgb, fa, far_mix * 0.8);  // far off the larger copy takes over (the fine weave read as cloth)
		}
		alb += m.alb.rgb * LIFT[pic[i]] * k;
		nor += m.nrao.xyz * k;
		rough += m.rough * k;
		ao += m.ao * k;
		total += k;
		if (i == GRASS || i == MEADOW || i == FOREST) soil += k * TAKES[pic[i]];
		if (i == SAND && pic[i] != 27) beach += k;
	}
	alb /= max(total, 1e-4);
	field = soil / max(total, 1e-4) * (1.0 - road);
	nor = normalize(nor + n * 0.001);
	rough = mix(0.72, 1.0, rough / max(total, 1e-4));  // (dry soil and stone are matte: the photo maps only vary it)
	ao /= max(total, 1e-4);

	// --- the biome's hue on top of the photo (dry savanna grass, red badlands rock), brightness kept from the photo
	// (bare rock low down takes little of the colour given there: that is the grass's, and it drew a green line across cliffs)
	float tint = mix(mix(mix(0.07, 0.3, wr), 0.42, beach / max(total, 1e-4)), SOIL_TINT, field) * (1.0 - road) * (1.0 - min(w[SNOW], 1.0));
	alb *= mix(1.0, clamp(blum * 3.6, 0.5, 2.2), field);  // dry lands are paler than green ones
	vec3 hue = biome / max(lum(biome), 0.02) * lum(alb);
	hue.b = min(hue.b, max(hue.r, hue.g));  // (2026-12-16) ground is never bluer than it is red or green: dividing a cool biome colour by its brightness made navy rock
	alb = mix(alb, hue, tint);
	alb = mix(alb, vec3(0.92, 0.94, 0.98) * (0.8 + 0.12 * fine + 0.1 * mid) * mix(0.9, 1.05, smoothstep(0.75, 0.95, n.y)), max(snow, w[SNOW] * 0.55));  // drifts: darker where it lies thin
	rough = mix(rough, 0.55, max(snow, w[SNOW] * 0.8));
	alb *= (0.86 + 0.28 * wide) * (0.93 + 0.14 * fine);
	alb *= mix(1.0, BLADE, field * (1.0 - earth) * smoothstep(30.0, 110.0, dist));
	// steep faces: rain-streaked, darker down the gullies (vertical streaks), lighter on the ribs
	float streak = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.035, wpos.y * 0.004)).r * 0.6 + texture(noise_tex, vec2((wpos.x - wpos.z) * 0.11, wpos.y * 0.012)).r * 0.4;
	alb *= mix(1.0, 0.8 + 0.32 * streak, steep * (1.0 - snow));

	// rain: darker and shinier
	alb *= mix(1.0, 0.86, wetness);  // (developer, 2026-12-31: the ground never mirrors. Rain only darkens it a little)
	float sheet = 0.0;
	// the surf: a sheet of water running up the beach and back, the sand soaking it up (surf.gdshaderinc)
	if (wpos.y < 2.6 && wpos.y > -0.6) {
		Surf s = surf_at(wpos, TIME);
		float porous = clamp(ws + w[GRAVEL] + w[SAND], 0.3, 1.0);  // sand drinks it, rock stays shinier
		alb *= mix(1.0, mix(0.72, 0.5, porous), s.damp);
		rough = mix(rough, 0.06, s.sheen);
		sheet = max(s.film, s.sheen * 0.4);
		vec2 rip = vec2(texture(noise_tex, wpos.xz * 0.9 + vec2(TIME * 0.31, TIME * 0.17)).r, texture(noise_tex, wpos.xz * 0.9 + vec2(-TIME * 0.21, TIME * 0.27) + 0.5).r) - 0.5;
		nor = normalize(mix(nor, normalize(vec3(rip.x * 0.35, 1.0, rip.y * 0.35)), s.film));
		alb = mix(alb, alb * vec3(0.78, 0.86, 0.88), s.film * smoothstep(0.02, 0.12, s.depth));  // (clear: only deeper water tints the sand)
		alb = mix(alb, vec3(0.9, 0.93, 0.94), s.foam);
		rough = mix(rough, 0.7, s.foam);
	} else if (wpos.y <= -0.6) {
		alb *= 0.58;
		rough = mix(rough, 0.3, 0.6);
	}
	// light focused by the moving sea surface on the floor (caustics), a metre or two down
	if (wpos.y < -0.55) {
		float d = -0.4 - wpos.y;
		vec2 cp = wpos.xz * 0.21;
		float c1 = texture(noise_tex, cp + vec2(TIME * 0.021, TIME * 0.013)).r;
		float c2 = texture(noise_tex, cp * 1.37 + vec2(-TIME * 0.017, TIME * 0.024) + vec2(0.31, 0.77)).r;
		float caust = pow(clamp(1.0 - abs(c1 - c2) * 5.0, 0.0, 1.0), 5.0);
		alb *= 1.0 + caust * 0.9 * smoothstep(0.15, 1.2, d) * exp(-d * 0.11);
	}
	ao *= shade;
	// bare ground in the light goes pale, as dry earth and stone do: whiter, not shinier (grass keeps its own green)
	float bare = (1.0 - field) * smoothstep(-0.6, 0.6, wpos.y) * (1.0 - snow);
	float white = dot(alb, vec3(0.3, 0.55, 0.15));
	alb = mix(alb, mix(alb, vec3(white), 0.30) * 1.32, bare);
	alb = mix(alb, alb * vec3(0.40, 0.34, 0.27), joints);
	ALBEDO = alb * cloud_shade(wpos.xz, dist) * mix(1.0, ao, 0.12);
	ROUGHNESS = mix(1.0, clamp(rough, 0.05, 1.0), sheet);
	SPECULAR = 0.35 * sheet;  // (only the sheet of sea water running over the sand)
	AO = mix(1.0, ao, 0.7);
	AO_LIGHT_AFFECT = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(nor, 0.0)).xyz);
}
