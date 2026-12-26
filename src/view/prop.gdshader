shader_type spatial;
render_mode depth_draw_opaque;
// Props and buildings (island_builder.gd `_material`; remade in the art pass, 2026-12-14): real CC0 PBR materials
// (surface_* arrays, layer order = tools/art_bake.gd SURFACE), mapped by each face's own direction in the world, so
// bricks lie level on a wall at any angle, roof tiles run along the slope with their rows level, floors read from above.
// Relief and roughness from the maps; grime at the foot of walls, streaks down them, weather on the tops, wet in rain.
// layer < 0 = a plain painted colour with a little grain.

global uniform float wetness;
uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float layer = -1.0;
uniform float span = 2.0;  // metres one picture covers
uniform float squash = 1.0;  // the picture covers span / squash metres up: a wide photo baked square (bricks: 2)
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 1.0;  // 1 = multiply by tint; lower keeps more of the picture's own colour
uniform float roofing = 0.0;      // 1 = slopes use the roof mapping (rows level, down the slope)
uniform float lying = 0.0;        // 1 = a beam or plank lying down: the grain runs along it
uniform vec2 uv_unit = vec2(0.0); // not 0 = the mesh counts in tiles, and one of them covers this much of the picture (roofs)
uniform float gloss = 0.0;        // 1 = window glass: smooth, mirrors the sky
uniform float metal = 0.0;        // iron: door straps, hinges, handles

varying vec3 wp;  // where in the world, for slow patches and streaks (it starts again every 512 m: small numbers stay exact)
varying vec3 rp;  // the same turn, measured from the piece's own middle (from the middle of the sea it goes in 8 mm steps far out)
varying vec3 own;  // ... and in the piece's own axes: boards run along a house, not along the compass
varying vec3 wn;
varying flat vec3 fn;  // the face's direction, where the mesh gives it exactly
varying flat vec3 ax;
varying flat vec3 az;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	mat3 turn = mat3(MODEL_MATRIX);
	rp = turn * VERTEX;
	wp = rp + vec3(mod(MODEL_MATRIX[3].x, 512.0), MODEL_MATRIX[3].y, mod(MODEL_MATRIX[3].z, 512.0));
	own = VERTEX * vec3(length(turn[0]), length(turn[1]), length(turn[2]));
	wn = normalize(turn * NORMAL);
	fn = wn;
	ax = normalize(turn[0]);
	az = normalize(turn[2]);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 c = tint.rgb;
	vec3 nor = n;
	float rough = 0.85;
	float ao = 1.0;
	float macro = vnoise(wp.xz * 0.11 + wp.y * 0.07) * 0.6 + vnoise(wp.xz * 0.9 + wp.y * 0.5) * 0.4;
	if (layer >= 0.0) {
		// the face itself decides how the picture lies on it, not its smoothed corners (those bent the grain of the wood)
		vec3 face = mat3(INV_VIEW_MATRIX) * cross(dFdy(VERTEX), dFdx(VERTEX));
		vec3 g = length(face) > 1e-12 ? normalize(face) : n;
		g *= sign(dot(g, n) + 1e-5);
		g = normalize(mix(g, n, smoothstep(50.0, 90.0, length(VERTEX))));
		if (dot(g, normalize(fn)) > 0.999) {
			g = normalize(fn);
		}
		// a frame lying in this face: T across, B up the face (or up the slope)
		vec3 T;
		vec3 B;
		vec2 uv;
		bool slope = roofing > 0.5 && abs(g.y) > 0.15 && abs(g.y) < 0.97;
		if (!slope && abs(g.y) < 0.7) {  // a wall
			vec2 h = normalize(g.xz);
			T = normalize(vec3(-h.y, 0.0, h.x));
			B = vec3(0.0, 1.0, 0.0);
			uv = vec2(dot(rp, T), -wp.y);
		} else if (slope) {  // a slope: rows run level, v goes down the slope
			vec2 d = normalize(g.xz);
			T = normalize(vec3(-d.y, 0.0, d.x));
			B = normalize(cross(g, T));
			B *= sign(B.y + 1e-4);
			uv = vec2(dot(rp, T), dot(rp.xz, d) / max(abs(g.y), 0.25));
		} else {  // a floor or a flat top
			T = ax;
			B = -az;
			uv = own.xz;
		}
		if (uv_unit.x > 0.0) {
			uv = UV * uv_unit;
		} else {
			uv /= span;
			uv.y *= squash;
			if (lying > 0.5) {
				uv = uv.yx;
				vec3 swap = T;
				T = -B;
				B = -swap;
			}
		}
		vec4 a = texture(albedo_tex, vec3(uv, layer));
		vec4 t = texture(nrao_tex, vec3(uv, layer));
		vec3 pic = a.rgb;
		c = mix(pic, pic * tint.rgb * 1.65, tint_amount);
		vec2 tn = t.rg * 2.0 - 1.0;
		nor = normalize(n + T * tn.x * 1.2 + B * tn.y * 1.2);
		rough = mix(0.6, 1.0, t.b);
		ao = t.a;
		// a dirtier, older patch here and there (breaks the repeat), and a second look from further off
		vec3 far_pic = textureLod(albedo_tex, vec3(uv * 0.23 + 0.37, layer), 3.0).rgb;
		c *= mix(1.0, clamp(dot(far_pic, vec3(0.333)) / max(dot(textureLod(albedo_tex, vec3(uv, layer), 9.0).rgb, vec3(0.333)), 0.02), 0.75, 1.25), 0.45);
		c *= 0.88 + 0.24 * macro;
	} else {
		c *= 0.93 + 0.14 * vnoise(wp.xz * 3.0 + wp.y * 2.0);
		c *= 0.86 + 0.24 * macro;
	}
	// grime: streaks running down from the top, soft and uneven
	if (abs(n.y) < 0.5) {
		float along = dot(wp.xz, vec2(0.7, 0.7));
		float streak = vnoise(vec2(along * 1.3, wp.y * 0.08)) * 0.6 + vnoise(vec2(along * 5.1, wp.y * 0.22)) * 0.4;
		c *= mix(vec3(1.0), vec3(0.74, 0.72, 0.68), smoothstep(0.50, 0.90, streak) * 0.8);
	}
	float up = n.y * 0.5 + 0.5;
	c *= mix(0.8, 1.0, up);
	c = mix(c, c * vec3(1.06, 1.03, 0.96), smoothstep(0.7, 1.0, n.y) * 0.4);  // sun-bleached tops
	float wet = wetness * (0.55 + 0.45 * smoothstep(0.2, 1.0, n.y));
	c = mix(c, c * vec3(0.58, 0.62, 0.68), wet * 0.7);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(nor, 0.0)).xyz);
	METALLIC = metal;
	ROUGHNESS = mix(mix(mix(rough, 0.42, metal), 0.2, wet), 0.04, gloss);
	SPECULAR = mix(0.4, 0.9, gloss);
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
