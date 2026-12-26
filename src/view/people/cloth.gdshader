shader_type spatial;
render_mode cull_disabled;
// Clothes (src/bridge/PersonBridge.cs). One surface for everything a person wears: the folds come from the garment's own
// picture (baked from the cloth simulation), the weave from a set of real fabrics, the colour from the dye per point.

uniform sampler2DArray folds : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray fabric : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float fabric_metres[16];
global uniform float wetness;
global uniform sampler2D air_noise : repeat_enable, filter_linear;
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);     // dirt, wet, worn, -
instance uniform vec4 blow : instance_index(6) = vec4(0.0, 0.0, 0.0, 0.0);      // the air on them (m/s, their own space) and the flutter clock (Motion.cs)

varying flat vec4 kind;  // fold picture, fabric, metres of picture, slot
varying vec2 sewn;       // metres to the edge of the cloth, to a seam (at most 0.05)
varying float high;
varying vec3 dye;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// What is woven or printed into it, m = metres on the cloth. x = how much of the second colour, y = raised (brocade).
vec2 pattern(int k, vec2 m, float px) {
	if (k == 1) {  // pinstripe
		return vec2(smoothstep(0.80, 0.80 + px * 90.0, abs(fract(m.x * 55.0) * 2.0 - 1.0)) * 0.7, 0.0);
	}
	if (k == 2) {  // broad stripes: a wide and a narrow one
		float s = fract(m.x * 16.0);
		return vec2(max(smoothstep(0.0, px * 32.0 + 0.02, 0.16 - abs(s - 0.3)), smoothstep(0.0, px * 32.0 + 0.02, 0.035 - abs(s - 0.75))), 0.0);
	}
	if (k == 3) {  // a woven check: each way half, both ways full
		vec2 c = smoothstep(vec2(0.0), vec2(px * 40.0 + 0.03), 0.17 - abs(fract(m * 21.0) - 0.5));
		return vec2((c.x + c.y) * 0.5, 0.0);
	}
	if (k == 4) {  // printed sprigs: a flower and two leaves, every other row shifted
		vec2 g = m * 22.0;
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 p = fract(g) - 0.5;
		float a = atan(p.y - 0.1, p.x);
		float flower = 1.0 - smoothstep(0.0, 0.05, length(p - vec2(0.0, 0.1)) - 0.11 - 0.05 * cos(a * 5.0));
		float leaf = 1.0 - smoothstep(0.0, 0.05, length((p - vec2(sign(p.x) * 0.1, -0.16)) * mat2(vec2(0.8, sign(p.x) * 0.6), vec2(-sign(p.x) * 0.6, 0.8)) * vec2(1.0, 2.4)) - 0.10);
		return vec2(max(flower, leaf * 0.7) * smoothstep(0.02, 0.004, px), 0.0);
	}
	if (k == 5) {  // damask: ogees with a palmette inside, raised in the weave
		vec2 g = m * vec2(11.0, 7.0);
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 p = fract(g) - 0.5;
		float r = abs(p.x) * 2.0 + pow(abs(p.y) * 1.9, 1.7);
		float frame = 1.0 - smoothstep(0.03, 0.09, abs(r - 0.86));
		float a = atan(p.x, p.y + 0.18);
		float palm = 1.0 - smoothstep(0.0, 0.05, length(p + vec2(0.0, 0.18)) - 0.30 * pow(abs(cos(a * 3.0)), 0.6) * smoothstep(2.4, 0.4, abs(a)));
		float all = max(frame, palm) * smoothstep(0.02, 0.005, px);
		return vec2(all * 0.75, all);
	}
	if (k == 6) {  // spots
		vec2 g = m * 38.0;
		g.x += 0.5 * mod(floor(g.y), 2.0);
		return vec2((1.0 - smoothstep(0.16, 0.24, length(fract(g) - 0.5))) * smoothstep(0.02, 0.006, px), 0.0);
	}
	return vec2(smoothstep(0.25, 0.75, vnoise(m * vec2(380.0, 14.0))) * 0.25 + smoothstep(0.25, 0.75, vnoise(m * vec2(14.0, 380.0))) * 0.25, 0.0);  // 7: a tweed of two yarns
}

bool hide_(int cloth) { return cloth == 4 || cloth == 5; }

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	kind = CUSTOM0 * 255.0;
	high = VERTEX.y;
	dye = lin(COLOR.rgb);
	sewn = UV2;
	// what hangs loose (COLOR.a, worked out where it was cut: People.cs Layered) gives to the air on them: pressed to the
	// body on the side the wind comes from, filled on the other, fluttering only where it slides past, and only as hard as
	// it blows. Nothing moves in still air, and what lies under another layer never moves at all.
	float loose = COLOR.a;
	float speed = length(blow.xyz);
	if (loose > 0.01 && speed > 0.05) {
		vec3 dir = blow.xyz / speed;
		float hard = clamp(speed / 12.0, 0.0, 1.3);
		float push = dot(NORMAL, dir);
		float past = 1.0 - push * push;
		float along = dot(VERTEX, dir), up = VERTEX.y;
		float r1 = textureLod(air_noise, vec2((along * 11.0 - blow.w) / 16.0, up * 0.33 + dot(VERTEX, cross(dir, vec3(0.0, 1.0, 0.0))) * 0.5), 0.0).b * 2.0 - 1.0;
		float r2 = textureLod(air_noise, vec2((along * 26.0 - blow.w * 2.0) / 16.0, up * 0.9 + 0.3), 0.0).g * 2.0 - 1.0;
		float fill = push > 0.0 ? push * 0.045 : push * 0.016;
		VERTEX += NORMAL * loose * (fill * smoothstep(0.0, 0.7, hard) + (r1 * 0.020 + r2 * 0.007) * hard * (0.25 + past));
	}
}

void fragment() {
	int fold = int(kind.x + 0.5), cloth = int(kind.y + 0.5);
	int part = int(kind.w + 0.5);
	int figure = part >> 3;
	float metres = kind.z / 60.0;
	vec3 f = texture(folds, vec3(UV, float(fold))).rgb;
	vec2 n = f.xy * 2.0 - 1.0;
	float open = f.b;
	vec3 a = dye;
	float rough = 0.9, spec = 0.35, metal = 0.0, fuzz = 0.0;
	float near = clamp(1.0 - length(VERTEX) / 14.0, 0.0, 1.0);
	if (cloth < 16) {
		vec2 q = UV * metres / fabric_metres[cloth];
		vec4 w = texture(fabric, vec3(q, float(cloth)));
		n += vec2(w.x * 2.0 - 1.0, 1.0 - w.y * 2.0) * mix(0.2, 1.25, near);
		a *= mix(1.0, w.z * 1.7 + 0.12, 0.85);
		vec2 m = UV * metres;
		// how it is made: every edge is folded over and sewn down, every two panels meet in a seam, and both have worn
		if (near > 0.0 && sewn.x < 0.049) {
			float e = sewn.x, wide = hide_(cloth) ? 0.006 : 0.011;
			float stitch = smoothstep(0.0016, 0.0006, abs(e - wide + 0.002)) * step(0.35, fract((m.x + m.y) * 210.0)) * near;
			a *= 1.0 - 0.38 * smoothstep(0.0022, 0.0, abs(e - wide)) * near;               // the step where the fold ends
			a *= 1.0 + 0.10 * smoothstep(wide, 0.0, e);
			a = mix(a, dye * 1.5 + 0.035, stitch * 0.75);
			n.y += (e < wide ? 0.0 : -0.5) * smoothstep(0.004, 0.0, abs(e - wide)) * near;
		}
		if (near > 0.0 && sewn.y < 0.049) {
			float s = sewn.y;
			float pucker = (vnoise(vec2((m.x + m.y) * 160.0, 3.0)) - 0.5) * smoothstep(0.016, 0.0, s);
			a *= 1.0 - (0.55 * smoothstep(0.0018, 0.0003, s) + 0.10 * smoothstep(0.012, 0.0, s) + 0.22 * pucker) * near;
			n += vec2(pucker, pucker * 0.6) * 0.7 * near;
			float top = smoothstep(0.0014, 0.0005, abs(s - 0.0045)) * step(0.35, fract((m.x + m.y) * 210.0)) * near;
			a = mix(a, dye * 1.45 + 0.03, top * 0.6);
		}
		// poor and rough people's clothes are mended: patches of another cloth, sewn round
		if (marks.x > 0.32 && !hide_(cloth) && cloth != 8) {
			vec2 q = m * vec2(5.2, 4.6) + dye.rg * 37.0 + float(fold) * 1.7 + (vec2(vnoise(m * 30.0), vnoise(m * 30.0 + 7.0)) - 0.5) * 0.10;
			vec2 id = floor(q), in_ = abs(fract(q) - 0.5);
			float have = hash(id + 3.1);
			vec2 half_ = vec2(0.20, 0.22) + 0.12 * vec2(hash(id + 9.0), hash(id + 5.0));
			float inside = min(half_.x - in_.x, half_.y - in_.y);
			if (have > 1.0 - 0.13 * smoothstep(0.3, 0.8, marks.x) && inside > 0.0 && sewn.x > 0.03) {
				vec3 other = mix(a * vec3(0.72, 0.70, 0.68), vec3(dot(a, vec3(0.33))) * vec3(1.35, 1.2, 0.98), hash(id + 1.7));
				a = mix(a, other, 0.85);
				a *= 1.0 - 0.45 * smoothstep(0.012, 0.0, inside) * near;
				float sew = smoothstep(0.012, 0.004, abs(inside - 0.024)) * step(0.5, fract((m.x + m.y) * 120.0)) * near;
				a = mix(a, vec3(0.55, 0.50, 0.42), sew * 0.7);
			}
		}
		// soft creases, longest up and down, as worn cloth falls; hides crease finer
		vec2 e = vec2(0.004, 0.0);
		vec2 cr = m * vec2(23.0, 9.0) + float(fold) * 3.7;
		float c0 = vnoise(cr) + 0.5 * vnoise(cr * 2.3 + 5.0);
		float cx = vnoise(cr + e.xy * 60.0) + 0.5 * vnoise((cr + e.xy * 60.0) * 2.3 + 5.0);
		float cy = vnoise(cr + e.yx * 60.0) + 0.5 * vnoise((cr + e.yx * 60.0) * 2.3 + 5.0);
		n += vec2(c0 - cx, c0 - cy) * 0.75 * (0.35 + 0.65 * near);
		a *= 0.90 + 0.13 * c0;  // (dye never takes quite evenly)
		if (figure > 0) {
			float px = length(fwidth(m)) * 0.7;
			vec2 fig = pattern(figure, m, px);
			vec3 second = figure == 5 ? dye * 1.55 + 0.03 : dot(dye, vec3(0.33)) > 0.22 ? dye * vec3(0.36, 0.30, 0.27) : mix(dye, vec3(0.62, 0.54, 0.40), 0.78);
			a = mix(a, second * mix(1.0, w.z * 1.7 + 0.12, 0.6), fig.x);
			open = mix(open, min(open + 0.1, 1.0), fig.y);
		}
		rough = mix(0.72, 1.0, w.a);
		if (figure == 5 || cloth == 8) { rough *= 0.72; spec = 0.45; }  // silk in it
		bool hide = cloth == 4 || cloth == 5;
		if (hide) { rough = clamp(w.a * 0.95, 0.34, 0.9); spec = 0.5; }
		fuzz = cloth == 1 || cloth == 6 || cloth == 7 ? 0.45 : (hide ? 0.0 : 0.15);
	} else if (cloth == 200) {  // brass, iron
		metal = 1.0; rough = 0.34 + marks.x * 0.25; spec = 0.5;
	} else {
		rough = 0.45;
	}
	// wear: rubbed light on the ridges, dark in the creases, mud toward the feet
	float ridge = clamp((open - 0.72) * 3.0, 0.0, 1.0);
	a = mix(a, a * 1.22 + 0.015, ridge * marks.z * 0.5 * (1.0 - metal));
	a *= mix(0.62, 1.0, smoothstep(0.15, 0.85, open));
	float mud = marks.x * (smoothstep(0.55, 0.0, high) * 0.75 + (1.0 - open) * 0.35 + 0.08);
	a = mix(a, vec3(0.105, 0.075, 0.05), clamp(mud, 0.0, 0.75) * (1.0 - metal * 0.6));
	float wet = clamp(max(marks.y, wetness * 0.8), 0.0, 1.0) * (1.0 - metal);
	a *= mix(1.0, 0.58, wet);
	rough = mix(rough, 0.42, wet * 0.8);
	if (!FRONT_FACING) {
		a *= 0.72;  // the lining
		open = max(open, 0.75);
		n *= -1.0;
	}
	NORMAL_MAP = vec3(clamp(n, vec2(-0.95), vec2(0.95)) * 0.5 + 0.5, 1.0);
	// wool and velvet catch a little light at the edge, tinted by their own dye
	a += dye * fuzz * 0.35 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * (1.0 - wet);
	ALBEDO = a;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	AO = mix(0.35, 1.0, open);
	AO_LIGHT_AFFECT = 0.25;
}
