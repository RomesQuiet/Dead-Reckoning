shader_type spatial;
// Cloth in the wind (src/view/cloth.gd): 0 sails, 1 flags, 2 hanging cloth.
render_mode cull_disabled;

uniform int mode = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D image : source_color;
uniform bool textured = false;
uniform float width = 2.0;  // a flag's length
uniform vec4 stripe : source_color = vec4(0.0);  // a banner's middle band (alpha 0 = none)
uniform vec2 wind = vec2(0.5, 0.0);  // blows-to, length 0..1
uniform sampler2D weave : source_color, filter_linear_mipmap, repeat_enable;  // sail canvas (UV2 in metres; UV2.x < 0 = a spar or rope on the same mesh)
uniform bool woven = false;
instance uniform float thin = 0.0;  // your own ship's sails (boat.gd): you see through them round the middle of the screen
// Vertex colours: Compatibility hands them over as they look; Forward+ wants them converted from sRGB.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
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
	vec3 here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float force = clamp(length(wind), 0.0, 1.0);
	vec2 dir = force > 0.001 ? wind / force : vec2(1.0, 0.0);
	float phase = here.x * 0.13 + here.z * 0.17;
	float gust = 0.8 + 0.2 * sin(TIME * 0.7 + phase) + 0.12 * sin(TIME * 1.9 + phase * 2.3);
	if (mode == 0) {  // canvas: the wind PRESSES it (belly goes with the side the wind hits), a gust runs through it, and it luffs when edge-on
		vec3 nrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
		vec3 wd = vec3(dir.x, 0.0, dir.y);
		float push = dot(nrm, wd);                        // +1 wind straight into the face, 0 edge-on
		float amp = max(UV.y, 0.05);                      // how much belly this sail can take (its size)
		float full = sign(push) * (0.3 + 0.7 * abs(push)) * force * 0.9;
		float along = dot(here.xz, dir);
		float gustwave = sin(TIME * 1.6 - along * 0.35 + here.y * 0.2) * 0.35 * force;  // gusts travelling down the wind
		float luff = (1.0 - abs(push)) * (0.25 + 0.75 * (1.0 - force));                 // edge-on or slack: it flaps
		float flap = sin(TIME * 8.0 + here.y * 1.9 + here.x * 1.3 + here.z * 1.5) * luff;
		VERTEX += NORMAL * UV.x * amp * (full * (1.0 + gustwave) * 0.55 + flap * 0.18) * gust;
	} else if (mode == 1) {  // a flag: laid out from the hoist along the wind, rippling, drooping in a calm
		mat3 turn = mat3(MODEL_MATRIX);
		float out_by = (1.0 - UV.x) * width;
		vec3 hoist = turn * vec3(width * 0.5, VERTEX.y, 0.0);  // (from the flag's own middle)
		vec3 along = vec3(dir.x, 0.0, dir.y);
		vec3 side = vec3(-dir.y, 0.0, dir.x);
		float lift = 0.35 + 0.65 * smoothstep(0.05, 0.55, force);
		float wave = sin(out_by / width * 8.0 - TIME * (4.0 + 7.0 * force) + phase);
		vec3 world = hoist + along * out_by * lift * 0.97 + side * wave * (1.0 - UV.x) * width * 0.11
				- vec3(0.0, out_by * (1.0 - lift) * 1.2 - wave * (1.0 - UV.x) * width * 0.03, 0.0);
		VERTEX = inverse(turn) * world;
		NORMAL = normalize(inverse(turn) * (side - along * cos(out_by / width * 8.0 - TIME * (4.0 + 7.0 * force) + phase) * 0.6));
	} else {  // hanging: the lower, the freer
		float free_by = UV.y * UV.y;
		float flap = sin(TIME * (2.5 + 4.0 * force) + UV.y * 5.0 + UV.x * 2.0 + phase);
		VERTEX += NORMAL * free_by * flap * (0.03 + 0.13 * force) * gust;
		VERTEX.x += free_by * sin(TIME * 2.1 + phase + UV.y * 3.0) * 0.05 * force;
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
	if (textured) {
		c *= texture(image, UV);
	} else if (mode == 0) {
		c *= vec4(vcol(COLOR.rgb), 1.0);
		if (woven && UV2.x > -0.5) {
			vec3 w = texture(weave, UV2).rgb;
			float stain = vnoise(UV2 * 0.45) * 0.5 + vnoise(UV2 * 2.1) * 0.3 + vnoise(UV2 * 9.0) * 0.2;  // sun-bleached and salt-stained
			c.rgb *= w * (0.78 + 0.42 * stain);
			if (COLOR.a < 0.9) {  // a patched, ragged sail (pirates): sewn patches of other cloth, and holes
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
			EMISSION = c.rgb * 0.12;  // canvas lets light through: shade is never black
		}
	}
	if (mode == 2) {
		if (stripe.a > 0.5 && abs(UV.x - 0.5) < 0.17 && UV.y < 0.72) {
			c.rgb = stripe.rgb;
		}
		c.rgb *= 0.82 + 0.18 * cos(UV.x * 18.85);  // the folds catch the light
	}
	ALBEDO = c.rgb;
}
