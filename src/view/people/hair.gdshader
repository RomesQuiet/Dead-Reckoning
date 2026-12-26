shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Hair and beards (src/bridge/PersonBridge.cs; tools/people/bake_hair.py, bake_beards.py): strips that wear pictures of
// locks (R a hair's own shade, G how deep it lies in the lock, B root to tip, A cover). Which picture = the whole part of
// UV.x. Light runs along a hair, not across a surface: two soft gleams that slide along the locks as the head or the sun
// moves, the second one in the hair's own colour (Marschner, the cheap way), and light comes through from behind.
// It stirs in the air on the person (blow, Motion.cs) by its tips. Lashes and brows are fringe.gdshader.

uniform sampler2DArray strands : filter_linear_mipmap_anisotropic, repeat_disable;
global uniform sampler2D air_noise : repeat_enable, filter_linear;
global uniform float wetness;
instance uniform vec4 hair_tone : source_color, instance_index(2) = vec4(0.12, 0.08, 0.05, 1.0);  // a = grey (0..1)
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);
instance uniform vec4 blow : instance_index(6) = vec4(0.0, 0.0, 0.0, 0.0);

varying flat float what;
varying flat float lane;
varying vec3 along;   // which way the hairs run (view space)
varying vec3 own;     // shade of this hair, depth in the lock, wet
varying vec3 dye;

void vertex() {
	what = floor(UV.x);
	lane = floor(fract(UV.x) * 8.0);
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	tip = UV.y;
	float speed = length(blow.xyz);
	if (speed > 0.3) {
		vec3 dir = blow.xyz / speed;
		float hard = clamp(speed / 12.0, 0.0, 1.2);
		float r = textureLod(air_noise, vec2((dot(VERTEX, dir) * 14.0 - blow.w) / 16.0, VERTEX.y * 1.7 + lane * 0.13), 0.0).b * 2.0 - 1.0;
		float q = textureLod(air_noise, vec2(blow.w / 16.0 + lane * 0.21, VERTEX.x * 3.0), 0.0).a * 2.0 - 1.0;
		VERTEX += (dir * (0.35 + 0.65 * r) + NORMAL * q * 0.5) * hard * tip * tip * 0.010;
	}
}

void fragment() {
	vec4 t = texture(strands, vec3(fract(UV.x), UV.y, what));
	float d = length(VERTEX);
	float cover = t.a * (1.0 + clamp((d - 2.5) * 0.07, 0.0, 1.4));  // (far away thin hairs would drop out of the picture: they count for more)
	float cut = 0.40;
	if (cover < cut) { discard; }
	vec3 base = max(hair_tone.rgb, vec3(0.020, 0.016, 0.014));
	float wet = clamp(max(marks.y, wetness * 0.7), 0.0, 1.0);
	float grey = smoothstep(0.0, 0.5, hair_tone.a * 1.5 - t.r * 0.95) * step(0.02, hair_tone.a);
	vec3 c = mix(base, vec3(0.36, 0.345, 0.32), grey);
	float tip = t.b;
	c *= mix(0.62, 1.42, t.r);                              // no two hairs alike
	c = mix(c, c * vec3(1.18, 1.10, 1.0), tip * 0.5);        // the ends are bleached by sun and salt
	c *= mix(1.0, 0.5, wet);
	float deep = mix(0.30, 1.0, t.g) * mix(0.55, 1.0, smoothstep(0.0, 0.35, tip));  // dark between the locks and at the roots
	ALBEDO = c * deep;
	dye = c;
	own = vec3(t.r, deep, wet);
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = n;
	along = normalize(BINORMAL);
	ROUGHNESS = mix(0.62, 0.30, wet);
	SPECULAR = 0.25;
	AO = deep;
	AO_LIGHT_AFFECT = 0.0;
}

float gleam(vec3 t, vec3 h, float sharp) {
	float th = dot(t, h);
	return smoothstep(-1.0, 0.0, th) * pow(max(1.0 - th * th, 0.0), sharp);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float soft = clamp(nl * 0.72 + 0.28, 0.0, 1.0);
	float tl = dot(along, LIGHT);
	float kaj = sqrt(max(1.0 - tl * tl, 0.0));
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * 0.45 * own.y;     // the sun behind a head of hair
	vec3 lit = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += lit * (soft * mix(0.55, 1.0, kaj) + through) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float shift = (own.x - 0.5) * 0.22;
	float a = gleam(normalize(along + NORMAL * (0.10 + shift)), h, mix(70.0, 160.0, own.z));
	float b = gleam(normalize(along - NORMAL * (0.14 - shift)), h, mix(16.0, 40.0, own.z));
	float seen = clamp(nl * 1.6 + 0.25, 0.0, 1.0) * own.y;
	SPECULAR_LIGHT += lit * seen * (a * vec3(0.012) * (1.0 + own.z * 3.0) + b * (dye * 0.30 + 0.003));
}
