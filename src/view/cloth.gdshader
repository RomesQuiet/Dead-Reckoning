shader_type spatial;
// Cloth in the wind (src/view/cloth.gd): 0 sails, 1 flags, 2 hanging cloth.
render_mode cull_disabled;

uniform int mode = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D image : source_color;
uniform bool textured = false;
uniform float width = 2.0;  // a flag's length
uniform vec4 stripe : source_color = vec4(0.0);  // a banner's middle band (alpha 0 = none)
#include "res://src/view/air.gdshaderinc"
uniform sampler2D weave : source_color, filter_linear_mipmap, repeat_enable;  // sail canvas (UV2 in metres; UV2.x < 0 = a spar or rope on the same mesh)
uniform bool woven = false;
instance uniform vec4 sail_tone : instance_index(2) = vec4(0.9, 0.87, 0.78, 1.0);  // sails: their colour; a < 0.9 = patched
instance uniform vec4 sail_two : instance_index(3) = vec4(0.5, 0.2, 0.16, 0.0);   // a second colour; a: 0 plain, 1 stripes, 2 bands, 3 the flag painted on
global uniform float wetness;
instance uniform float thin : instance_index(4) = 0.0;  // your own ship's sails (boat.gd): you see through them round the middle of the screen
// Vertex colours: Compatibility hands them over as they look; Forward+ wants them converted from sRGB.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));  // (4x smoothing reads past a triangle's edge: below 0 = a broken pixel, a white ball in the glow)
#endif
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 here = MODEL_MATRIX[3].xyz + turn * VERTEX;
	float mean = clamp(length(wind), 0.0, 1.0);
	vec2 dir = mean > 0.001 ? wind / mean : vec2(1.0, 0.0);
	vec2 seed = fract(MODEL_MATRIX[3].xz * vec2(0.173, 0.211));
	if (mode == 0) {  // canvas: the wind PRESSES it into a belly on its lee side, a gust fills it harder, and it only shakes when it stands edge-on
		{
			float force = mean * mix(1.0, gust_at(here.xz), 0.55);
			vec3 nrm = normalize(turn * NORMAL);
			float push = dot(nrm, vec3(dir.x, 0.0, dir.y));   // +1 wind straight into the face, 0 edge-on
			float amp = max(UV.y, 0.05);                      // how much belly this sail can take (its size)
			float full = push / (abs(push) + 0.16) * 1.16 * (1.0 - exp(-force * 4.2));   // canvas doesn't stretch: it is soon as full as it goes
			float luff = smoothstep(0.42, 0.08, abs(push)) * force;                      // edge-on: it shakes, the free edge most
			float slack = (1.0 - smoothstep(0.05, 0.3, force)) * 0.10;                   // hardly a breath: it hangs and lifts
			float shake = ripple(dot(here.xz, dir) * 1.5 + here.y * 0.5, here.y * 0.07 + seed.x);
			float ease = tremble(seed + here.y * 0.02, 0.25);
			VERTEX += NORMAL * UV.x * amp * (full * 0.52 + shake * (0.30 * luff + 0.012 * force) + ease * slack);
		}
	} else if (mode == 1) {  // a flag: held at the hoist, it streams downwind; waves are born there and run out to the fly, growing; in a calm it hangs
		float from = (1.0 - UV.x) * width;                    // metres from the hoist
		float g = gust_at(MODEL_MATRIX[3].xz);
		float force = mean * g;
		vec3 along = vec3(dir.x, 0.0, dir.y);
		vec3 side = vec3(-dir.y, 0.0, dir.x);
		float up = 1.5708 * (1.0 - exp(-force * force * 13.0)) ;                         // how far it is lifted from hanging straight down
		up = min(up, 1.40 + 0.05 * tremble(seed, 0.4));
		float lag = UV.y * (1.0 - up / 1.5708);                                      // the lower corner hangs more
		float a = up * (1.0 - 0.35 * lag);
		float u = 1.0 - UV.x;
		float s = u * 7.5 + UV.y * 0.9;                                              // (the waves lean: the top is held up by the hoist's corner)
		float grow = u * (0.35 + 0.65 * u);
		float w1 = ripple(s, seed.x), w2 = ripple(s * 2.1 + 5.0, seed.x + 0.41);
		float loose = width * (0.17 * smoothstep(0.02, 0.35, force) + 0.10 * (1.0 - smoothstep(0.02, 0.30, force)) * sin(u * 9.0));
		vec3 out_ = along * sin(a) - vec3(0.0, cos(a), 0.0);
		vec3 hoist = turn * vec3(width * 0.5, VERTEX.y, 0.0);
		// what the waves take up in depth the flag loses in length
		vec3 world = hoist + out_ * from * (0.985 - 0.10 * abs(w1) * u) + side * (w1 * 0.8 + w2 * 0.25) * grow * loose + vec3(0.0, w2 * grow * width * 0.02, 0.0);
		float e = 0.25;
		float slope = (ripple(s + e, seed.x) - w1) / e * 7.5 / width * grow * loose * 0.8;
		VERTEX = inverse(turn) * world;
		NORMAL = normalize(inverse(turn) * (side - out_ * slope));
	} else {  // hanging from its top edge: it leans away from the wind like a pendulum, ripples run down it, and in a calm it is still
		float force = mean * gust_at(here.xz);
		vec3 nrm = normalize(turn * NORMAL);
		float push = dot(nrm.xz, dir) * force * force;
		float drop = max(-VERTEX.y, 0.0);
		float free_by = UV.y;
		float a = clamp(push * 1.15, -0.9, 0.9) * (0.5 + 0.5 * free_by);
		float run = ripple(UV.y * 5.0 + UV.x * 1.3, seed.x + UV.x * 0.09);
		VERTEX += NORMAL * (sin(a) * drop + run * free_by * min(drop, 1.6) * 0.10 * smoothstep(0.08, 0.7, force));
		VERTEX.y += (1.0 - cos(a)) * drop;
		VERTEX += NORMAL * sin(UV.x * 18.85) * 0.035 * UV.y;  // folds, deeper toward the hem
	}
}

void fragment() {
	if (thin > 0.5 && mode == 0 && !IN_SHADOW_PASS) {
		vec2 q = (SCREEN_UV - vec2(0.5, 0.52)) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float hole = (1.0 - smoothstep(0.16, 0.46, length(q * vec2(0.72, 1.0)))) * (1.0 - smoothstep(9.0, 16.0, -VERTEX.z)) * 0.68;
		float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (grain < hole) {
			discard;
		}
	}
	vec4 c = tint;
	if (textured && mode != 0) {
		c *= texture(image, UV);
	} else if (mode == 0) {  // a sail. COLOR: where on it (across, down; 0..1) and how many rows of reefs; UV2: metres of cloth
		c = vec4(vcol(sail_tone.rgb), 1.0);
		float s = COLOR.r, down = COLOR.g;
		if (sail_two.a > 0.5) {
			float px = fwidth(s) + fwidth(down);
			float k = sail_two.a < 1.5 ? smoothstep(-px * 6.0, px * 6.0, sin(s * 6.2832 * 3.5)) : (sail_two.a < 2.5 ? smoothstep(-px * 5.0, px * 5.0, sin(down * 6.2832 * 2.5)) : 0.0);
			c.rgb = mix(c.rgb, vcol(sail_two.rgb), k * 0.94);
			if (sail_two.a > 2.5) {  // your flag, painted large in the middle
				vec2 q = (vec2(s, down) - vec2(0.5, 0.47)) / vec2(0.62, 0.52) + 0.5;
				if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
					vec4 em = texture(image, q);
					c.rgb = mix(c.rgb, em.rgb, em.a * 0.86 * smoothstep(0.0, 0.03, min(min(q.x, 1.0 - q.x), min(q.y, 1.0 - q.y))));
				}
			}
		}
		vec3 w = woven ? texture(weave, UV2).rgb : vec3(1.0);
		float stain = vnoise(UV2 * 0.45) * 0.5 + vnoise(UV2 * 2.1) * 0.3 + vnoise(UV2 * 9.0) * 0.2;  // sun-bleached and salt-stained
		c.rgb *= w * (0.80 + 0.36 * stain);
		c.rgb *= 1.0 - 0.16 * smoothstep(0.75, 1.0, down) * vnoise(UV2 * vec2(3.0, 0.6));       // spray and dirt at the foot
		float hem = min(min(s, 1.0 - s), min(down, 1.0 - down));
		c.rgb *= 1.0 - 0.14 * smoothstep(0.022, 0.016, hem) * step(0.012, hem);                  // the tabling: doubled cloth round the edge
		int rows = int(COLOR.b * 255.0 / 40.0 + 0.5);
		for (int i = 0; i < rows; i++) {  // reef bands, with their points hanging
			float d = down - (0.15 + 0.13 * float(i));
			float band = smoothstep(0.013, 0.010, abs(d));
			c.rgb *= 1.0 + 0.10 * band;
			float point = smoothstep(0.012, 0.007, abs(fract(UV2.x * 1.6) - 0.5) / 1.6) * step(0.0, d) * step(d, 0.075 + 0.02 * hash(vec2(floor(UV2.x * 1.6), float(i))));
			c.rgb *= 1.0 - 0.45 * point;
		}
		if (sail_tone.a < 0.9) {  // a patched, ragged sail (pirates): sewn patches of other cloth, and holes
			vec2 q = UV2 * vec2(0.8, 0.7) + (vec2(vnoise(UV2 * 3.0), vnoise(UV2 * 3.0 + 5.0)) - 0.5) * 0.12;  // hand-cut, wobbly edges
			vec2 cell = floor(q);
			vec2 in_cell = fract(q);
			float h = hash(cell);
			if (h > 0.86 && in_cell.x > 0.15 && in_cell.x < 0.85 && in_cell.y > 0.15 && in_cell.y < 0.85) {
				float edge = min(min(in_cell.x - 0.15, 0.85 - in_cell.x), min(in_cell.y - 0.15, 0.85 - in_cell.y));
				float stitch = step(edge, 0.035) * step(0.5, fract(UV2.x * 14.0 + UV2.y * 14.0));
				c.rgb = mix(c.rgb * mix(vec3(0.78, 0.7, 0.58), vec3(0.62, 0.66, 0.7), step(0.93, h)), c.rgb * 0.45, stitch);
			}
			if (vnoise(UV2 * 1.9 + 11.0) > 0.88) {
				discard;
			}
		}
		c.rgb *= 1.0 - 0.35 * wetness;
		BACKLIGHT = c.rgb * 0.55;  // the sun shines through canvas: a sail between you and it glows
		ROUGHNESS = 0.92;
		SPECULAR = 0.15;
	}
	if (mode == 2) {
		if (stripe.a > 0.5 && abs(UV.x - 0.5) < 0.17 && UV.y < 0.72) {
			c.rgb = stripe.rgb;
		}
		c.rgb *= 0.82 + 0.18 * cos(UV.x * 18.85);  // the folds catch the light
	}
	ALBEDO = c.rgb;
}
