// The look of props and buildings: shared by prop.gdshader (one material, one piece) and prop_many.gdshader (a floor of a
// house in one piece, 2026-12-28). Change it here and both change.

global uniform float wetness;
#include "res://src/view/climate.gdshaderinc"

varying vec3 wp;  // where in the world, for slow patches and streaks (it starts again every 512 m: small numbers stay exact)
varying vec3 rp;  // the same turn, measured from the piece's own middle (from the middle of the sea it goes in 8 mm steps far out)
varying float foot;  // metres above the ground its house stands on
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
#ifdef MANY
	// what this piece is made of (far_house.gd _kind), and where its own middle was before the pieces were joined
	int k = clamp(int(COLOR.a * 255.0 + 0.5), 0, 127) * 3;
	made_a = kinds[k];
	made_b = kinds[k + 1];
	uv_unit = kinds[k + 2].xy;
	tint = vec4(mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045))), 1.0);
	vec3 at = VERTEX - CUSTOM0.xyz;
	foot = VERTEX.y;
	vec3 middle = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	VERTEX = VERTEX * 1.0;  // (its own points in the depth pass too: see far_house.gdshader)
#else
	vec3 at = VERTEX;
	foot = VERTEX.y * length(turn[1]);
	vec3 middle = MODEL_MATRIX[3].xyz;
#endif
	rp = turn * at;
	wp = rp + vec3(mod(middle.x, 512.0), middle.y, mod(middle.z, 512.0));
	own = at * vec3(length(turn[0]), length(turn[1]), length(turn[2]));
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
		// near you a wall has real depth: joints between stones and boards lie further in (2026-12-30)
		float close = 1.0 - smoothstep(5.0, 12.0, length(VERTEX));
		if (close > 0.02 && uv_unit.x <= 0.0) {
			vec3 look = mat3(INV_VIEW_MATRIX) * normalize(VERTEX);
			vec2 run = vec2(dot(look, T), -dot(look, B)) / max(-dot(look, g), 0.3) * 0.04 * close / 6.0 / span;
			float level = 1.0;
			for (int i = 0; i < 6; i++) {
				if (textureLod(albedo_tex, vec3(uv, layer), 1.0).a >= level) {
					break;
				}
				level -= 0.1667;
				uv += run;
			}
		}
		vec4 a = texture(albedo_tex, vec3(uv, layer));
		vec4 t = texture(nrao_tex, vec3(uv, layer));
		vec3 pic = a.rgb;
		c = mix(pic, pic * tint.rgb * 1.65, tint_amount);
		vec2 tn = t.rg * 2.0 - 1.0;
		nor = normalize(n + T * tn.x * 1.75 + B * tn.y * 1.75);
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
	if (gloss < 0.5 && layer != 17.0) {  // (not the floors in the rooms; and snow lies on roofs and on what is stone: wood may be a stair indoors)
		float open = step(2.5, layer) * step(layer, 3.5) + step(12.5, layer) * step(layer, 15.5) + step(19.5, layer) * step(layer, 22.5);
		c = weathered(c, n, foot, macro, vnoise(wp.xz * 2.7 + wp.y * 1.9), roofing > 0.5 ? 1.0 : 0.0, open, rough);
	}
	float wet = wetness * (0.55 + 0.45 * smoothstep(0.2, 1.0, n.y));
	c = mix(c, c * vec3(0.58, 0.62, 0.68), wet * 0.7);
	ALBEDO = c * mix(1.0, ao, 0.32);
	NORMAL = normalize((VIEW_MATRIX * vec4(nor, 0.0)).xyz);
	METALLIC = metal;
	ROUGHNESS = mix(mix(mix(rough, 0.42, metal), 0.2, wet), 0.04, gloss);
	SPECULAR = mix(0.4, 0.9, gloss);
	AO = ao;
	AO_LIGHT_AFFECT = 0.7;
}
