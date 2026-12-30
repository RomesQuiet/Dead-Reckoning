// A ship's timber, iron, rope, gilding and glass (csharp/Sim/Shipwright.cs). COLOR.rgb = the paint, COLOR.a = what it is made
// of; UV = metres along and across the plank it is on, so planks run with her sheer and close in towards the bow as real
// ones do; UV2.x = how wide a plank is. Seams, butts, treenails, chipped paint, weed and salt at the waterline are drawn
// here. Vertex colours are sRGB.

global uniform float wetness;                        // rain (sky.gd)
global uniform vec4 sun_dir;                         // to the sun + how bright
instance uniform float deck_wet : instance_index(0) = 0.0;               // a sea came over the rail (water_life.gd): soaked, drying off
instance uniform float worn : instance_index(1) = 0.35;                  // 0 fresh from the yard .. 1 a neglected hulk

#ifdef BUILDING
instance uniform float built : instance_index(2) = 99.0;  // on the stocks (shipyard.gd): planked up to this height, in her own metres
#endif

varying float wy;
varying vec3 lp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	lp = VERTEX;
	VERTEX = VERTEX * 1.0;  // (as in far_house.gdshader: its own depth pass, or a far hull can lose against itself on Low)
}

// The grain of a board: long lines that wander round knots. x along, y across, in metres.
float grain(vec2 p, float seed) {
	float knot = vnoise(vec2(p.x * 0.9, p.y * 5.0) + seed * 17.0);
	float line = vnoise(vec2(p.x * 2.2 + seed * 9.0, p.y * 95.0 + knot * 7.0));
	float fine = vnoise(vec2(p.x * 9.0, p.y * 420.0) + seed * 31.0);
	return line * 0.62 + fine * 0.38;
}

void fragment() {
#ifdef BUILDING
	if (lp.y > built + (hash(vec2(floor(lp.z / 3.1), 1.0)) - 0.5) * 0.35) {
		discard;
	}
#endif
	int made = int(floor(COLOR.a * 255.0 / 32.0));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float d = length(VERTEX);
	float near = clamp(1.0 - d / 45.0, 0.0, 1.0);
	float px = max(fwidth(UV.y), 1e-5);
	vec3 a = paint;
	float rough = 0.78, spec = 0.35, metal = 0.0, h = 0.0, ao = 1.0;
	vec3 glow = vec3(0.0);
	float dirt = vnoise(lp.zy * 0.7 + lp.x) * 0.6 + vnoise(lp.zy * 3.1 + lp.xx * 2.0) * 0.4;
	if (made <= 2) {
		float w = max(UV2.x, 0.05);
		float row = floor(UV.y / w), f = fract(UV.y / w);
		float edge = min(f, 1.0 - f) * w;                                       // metres to the seam
		float along = UV.x + hash(vec2(row, 3.0)) * 6.4;
		float board = floor(along / 6.4), butt = min(fract(along / 6.4), 1.0 - fract(along / 6.4)) * 6.4;
		float id = hash(vec2(row, board));
		float g = grain(UV, id);
		float line = 0.0030 + px * 0.45;
		float seam = (1.0 - smoothstep(line * 0.6, line * 1.5, edge)) * clamp(0.0045 / (px * 0.5 + 0.0015), 0.0, 1.0);
		float joint = (1.0 - smoothstep(line * 0.6, line * 1.5, butt)) * clamp(0.0045 / (px * 0.5 + 0.0015), 0.0, 1.0);
		vec3 bare = made == 1 ? vec3(0.36, 0.265, 0.17) : vec3(0.21, 0.125, 0.065);
		if (made == 0) {  // painted planks: the paint thins where it is rubbed, on the edges and where the weather gets at it
			float gone = smoothstep(0.86 - 0.40 * worn, 1.02 - 0.30 * worn, vnoise(vec2(UV.x * 1.3, UV.y * 7.0)) * 0.55 + g * 0.45 + (1.0 - smoothstep(0.0, 0.018, edge)) * 0.22);
			a = paint * (0.86 + 0.20 * id) * (0.84 + 0.26 * g);
			a = mix(a, bare * (0.55 + 0.6 * g), gone * near);
			rough = mix(0.58, 0.86, gone * 0.7 + 0.3 * dirt);
			seam *= 0.62;
		} else if (made == 1) {  // a deck, holystoned nearly white, pitch in the seams, feet have worn a way along the middle
			a = paint * (0.72 + 0.30 * id) * (0.72 + 0.42 * g);
			a *= mix(1.0, 0.80, dirt * worn);
			rough = 0.88;
			seam = min(seam * 1.15, 1.0);
		} else {  // bare or oiled timber: spars, posts, rails
			a = paint * (0.70 + 0.48 * grain(UV, 0.3)) * (0.90 + 0.18 * dirt);
			rough = 0.62;
			seam = w > 0.55 ? 0.0 : seam * 0.6;
			joint = 0.0;
		}
		float nails = 0.0;
		if (made <= 1 && near > 0.3 && w < 0.5) {  // two treenails through every plank at every frame
			vec2 n = vec2(abs(fract(UV.x / 0.62) - 0.5) * 0.62, (abs(f - 0.5) - 0.27) * w);
			nails = (1.0 - smoothstep(0.009, 0.013 + px, length(n))) * clamp(0.012 / px, 0.0, 1.0);
		}
		a *= 1.0 - 0.80 * seam - 0.60 * joint * (1.0 - seam) - 0.30 * nails;
		h = -(seam + joint * 0.7) * 0.0042 + (g - 0.5) * 0.0010 * near;
		ao = 1.0 - 0.6 * seam;
	} else if (made == 3) {  // rope: three strands laid up right-handed
		float r = fract(UV.x * 26.0 + UV.y * 40.0);
		float lay = abs(r - 0.5) * 2.0;
		float k = clamp(0.03 / px, 0.0, 1.0);
		a = paint * mix(0.85, 0.62 + 0.62 * lay, k) * (0.85 + 0.3 * dirt);
		h = lay * 0.003 * k;
		rough = 0.92;
		spec = 0.15;
	} else if (made == 4) {  // iron
		float rust = smoothstep(0.55, 0.85, vnoise(lp.zy * 9.0 + lp.xx * 7.0) * 0.6 + 0.4 * worn);
		a = mix(vec3(0.045, 0.045, 0.048), vec3(0.16, 0.065, 0.025), rust);
		metal = 0.75 * (1.0 - rust);
		rough = mix(0.46, 0.85, rust);
	} else if (made == 5) {  // gilding, rubbed to the red ground on its high places
		float rub = smoothstep(0.60, 0.92, vnoise(lp.zy * 11.0 + lp.xx * 5.0) * 0.7 + 0.35 * worn);
		a = mix(paint * 1.25, vec3(0.16, 0.05, 0.02), rub * 0.75);
		metal = 0.9 * (1.0 - rub);
		rough = mix(0.30, 0.7, rub);
	} else if (made == 6) {  // panes, a lamp behind them after dark
		float night = 1.0 - smoothstep(0.10, 0.45, sun_dir.w * smoothstep(-0.05, 0.15, sun_dir.y));
		a = vec3(0.030, 0.042, 0.046);
		rough = 0.07;
		spec = 0.7;
		glow = vec3(1.0, 0.58, 0.22) * (0.05 + 1.9 * night) * (0.65 + 0.5 * vnoise(lp.zy * 2.0 + lp.xx * 3.0));
	} else {  // copper below the water, in plates, green where it dries
		vec2 pl = vec2(UV.x / 1.2 + 0.5 * mod(floor(UV.y / 0.42), 2.0), UV.y / 0.42);
		vec2 e = min(fract(pl), 1.0 - fract(pl)) * vec2(1.2, 0.42);
		float s = 1.0 - smoothstep(0.004, 0.010 + px, min(e.x, e.y));
		float green = smoothstep(-0.9, -0.25, wy) * smoothstep(0.35, 0.75, dirt);
		a = mix(vec3(0.42, 0.17, 0.075) * (0.7 + 0.6 * hash(floor(pl))), vec3(0.10, 0.26, 0.20), green * 0.8) * (1.0 - 0.5 * s);
		metal = 0.8 * (1.0 - green);
		rough = 0.42 + 0.3 * green;
	}
	if (made == 0 || made == 7) {  // the sea on her side: weed below, a salt line, tears running from the scuppers and the iron
		float line = wy + 0.35 + (vnoise(vec2(lp.z * 0.8, 1.0)) - 0.5) * 0.22;
		float weed = smoothstep(0.10, -0.25, line) * smoothstep(0.30, 0.75, vnoise(lp.zy * vec2(2.2, 5.0)) + 0.25 * worn);
		a = mix(a, vec3(0.030, 0.045, 0.018), weed * 0.75 * (made == 7 ? 0.4 : 1.0));
		float wet = 1.0 - smoothstep(-0.05, 0.42, line);
		a *= 1.0 - 0.45 * wet;
		rough = mix(rough, 0.26, wet * 0.85);
		float salt = smoothstep(0.30, 0.55, line) * (1.0 - smoothstep(0.55, 1.25, line)) * vnoise(vec2(lp.z * 3.0, lp.y * 9.0));
		a = mix(a, vec3(0.42, 0.42, 0.40), salt * 0.16);
		float tears = smoothstep(0.62, 0.95, vnoise(vec2(lp.z * 3.4, lp.y * 0.22))) * smoothstep(0.2, 0.9, line);
		a *= 1.0 - (0.10 + 0.32 * worn) * tears;
	}
	vec3 up = (vec4(0.0, 1.0, 0.0, 0.0) * INV_VIEW_MATRIX).xyz;
	vec3 n = NORMAL;
	float flat_ = smoothstep(0.45, 0.9, dot(n, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)));
	float soaked = max(wetness, deck_wet) * mix(0.35, 1.0, flat_);
	if (made != 6) {
		a *= 1.0 - 0.42 * soaked * (1.0 - metal);
		rough = mix(rough, 0.18, soaked * 0.8);
	}
	// the height of seams, nails and lay of rope bends the light (Mikkelsen's way, from the screen's own slopes)
	if (h != 0.0 || made == 3) {
		vec3 sx = dFdx(VERTEX), sy = dFdy(VERTEX);
		vec3 r1 = cross(sy, n), r2 = cross(n, sx);
		float det = dot(sx, r1);
		vec3 g3 = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * n - g3 * 1.6 * near);
	}
	ALBEDO = a;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	AO = ao;
	AO_LIGHT_AFFECT = 0.7;
	EMISSION = glow;
}
