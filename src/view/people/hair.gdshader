shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
// Hair and beards (src/bridge/PersonBridge.cs). Long hair: strands cut out of a picture that holds only their shape (R
// strands, G locks, B root to tip, A cover). Close-cropped beards: layers of fur over the skin (UV.x = centimetres + 64 x
// the layer, COLOR.a = how long it grows there), each pixel asking whether a hair stands there. The colour is the
// person's. Lashes and brows are fringe.gdshader.

uniform sampler2DArray strands : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float layers = 10.0;
global uniform float wetness;
instance uniform vec4 hair_tone : source_color, instance_index(2) = vec4(0.12, 0.08, 0.05, 1.0);  // a = grey (0..1)
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);

varying flat float what;
varying float long_here;

void vertex() {
	what = floor(CUSTOM0.x * 255.0 + 0.5);
	long_here = COLOR.a;
}

vec3 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;  // both sides of a lock are lit as the outside of the head is
	vec3 c = max(hair_tone.rgb, vec3(0.026, 0.021, 0.018));  // (the blackest hair still shows its shape in the sun)
	float wet = clamp(max(marks.y, wetness * 0.7), 0.0, 1.0);
	float strand;
	float bright;
	float cover;
	float open;
	if (UV.x > 32.0) {
		float layer = floor(UV.x / 64.0);
		float f = layer / layers;
		vec2 cm = vec2(UV.x - layer * 64.0, UV.y);
		vec2 foot = fwidth(UV * vec2(1.0, 1.0));
		float px = max(max(foot.x, foot.y), 1e-5);
		if (px > 8.0) { px = 0.05; }  // (the seam between two layers)
		float cell = max(0.052, px * 1.7);  // a hair is never finer than the screen can draw
		cover = 0.0;
		strand = 0.5;
		for (int g = 0; g < 2; g++) {
			vec2 q = cm / cell + vec2(0.5, 0.31) * float(g);
			vec2 id = floor(q);
			vec3 h = dice(id + float(g) * 71.7);
			float len = long_here * (0.52 + 0.58 * h.z);
			vec2 at = (h.xy - 0.5) * 0.62 + (h.yz - 0.5) * f * 0.7;
			float thick = 0.42 * (1.0 - 0.62 * f / max(len, 0.05));
			if (len > f && length(fract(q) - 0.5 - at) < thick) {
				cover = 1.0;
				strand = h.x;
			}
		}
		open = clamp(0.25 + 0.95 * f / max(long_here, 0.1), 0.0, 1.0);
		bright = (0.55 + 0.75 * strand) * (0.45 + 0.75 * open);
	} else {
		vec4 t = texture(strands, vec3(UV, what));
		strand = fract(sin(floor(UV.x * 56.0) * 12.9898 + what * 3.1) * 43758.5453);
		bright = (0.34 + 1.10 * t.r) * (0.60 + 0.85 * t.g);
		open = t.g;
		cover = t.a * (1.0 + clamp((length(VERTEX) - 2.0) * 0.06, 0.0, 0.9));  // far away thin locks would vanish: they thicken
	}
	c = mix(c, vec3(0.40, 0.385, 0.36), smoothstep(0.0, 0.55, hair_tone.a * 1.5 - strand * 0.9) * step(0.02, hair_tone.a));  // it goes grey a hair at a time
	ALBEDO = c * bright * mix(1.0, 0.55, wet);
	ALPHA = cover;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = mix(0.56, 0.28, wet);
	SPECULAR = 0.34;
	ANISOTROPY = 0.6;
	ANISOTROPY_FLOW = vec2(0.0, 1.0);
	BACKLIGHT = hair_tone.rgb * 0.30;
	AO = 0.45 + 0.55 * open;
	AO_LIGHT_AFFECT = 0.3;
}
