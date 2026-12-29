// Hair and beards (src/bridge/PersonBridge.cs; tools/people/hair_cards.py, bake_hair.py, bake_beards.py): strips that wear
// pictures of locks (R a hair's own shade, G how deep it lies in the lock, B which way its side of the strand faces, A cover;
// UV.y root to tip). Which picture = the whole part of UV.x. COLOR.a = how open that spot of the whole head of hair is.
// Drawn twice near you: hair.gdshader the solid middle of every strand, hair_soft.gdshader (SOFT) its thin edge, which fades
// (a hair is thinner than a pixel: cut out hard, every lock was a ribbon, 2026-12-29).
// Light runs along a hair, not across a surface: a white gleam towards the root, a wider one in the hair's own colour towards
// the tip (Marschner, the cheap way), broken from strand to strand, and light comes through from behind.
// It stirs in the air on the person (blow, Motion.cs) by its tips. Lashes and brows are fringe.gdshader.

uniform sampler2DArray strands : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cut = 0.36;  // how much of a pixel hair must cover to be solid (0.55 where the soft edge is drawn too)
global uniform sampler2D air_noise : repeat_enable, filter_linear;
global uniform float wetness;
instance uniform vec4 hair_tone : source_color, instance_index(2) = vec4(0.12, 0.08, 0.05, 1.0);  // a = grey (0..1)
instance uniform vec4 marks : instance_index(1) = vec4(0.0, 0.0, 0.0, 0.0);
instance uniform vec4 blow : instance_index(6) = vec4(0.0, 0.0, 0.0, 0.0);

varying flat float what;
varying flat float lane;
varying vec3 along;   // which way the hairs run (view space)
varying vec3 own;     // shade of this hair, how open, wet
varying vec3 dye;

void vertex() {
	what = floor(UV.x);
	lane = floor(fract(UV.x) * 8.0);
	float tip = UV.y;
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
	t.a *= smoothstep(0.0, what == 2.0 ? 0.30 : 0.05, UV.y + 0.01);  // (a hair comes out of the skin thin)
	float d = length(VERTEX);
	float cover = t.a * (1.0 + clamp((d - 2.0) * 0.07, 0.0, 1.4));  // (far away thin hairs would drop out of the picture: they count for more)
#ifdef SOFT
	if (cover >= cut || cover < 0.03) { discard; }
	ALPHA = smoothstep(0.0, cut, cover) * 0.92;
#else
	if (cover < cut) { discard; }
#endif
	vec3 base = max(hair_tone.rgb, vec3(0.012, 0.009, 0.007));
	base = mix(base, vec3(dot(base, vec3(0.35, 0.45, 0.20))), 0.30);  // (light that has gone through many hairs has lost much of its orange)
	float wet = clamp(max(marks.y, wetness * 0.7), 0.0, 1.0);
	float grey = smoothstep(0.0, 0.5, hair_tone.a * 1.5 - t.r * 0.95) * step(0.02, hair_tone.a);
	vec3 c = mix(base, vec3(0.36, 0.345, 0.32), grey);
	float tip = UV.y;
	c *= mix(0.45, 1.55, t.r);                                // no two hairs alike
	c = mix(c * 0.72, c * vec3(1.22, 1.12, 1.0), smoothstep(0.0, 0.9, tip));  // dark roots, ends bleached by sun and salt
	c *= mix(1.0, 0.45, wet);
	float in_head = mix(0.30, 1.0, COLOR.a);                  // shadow the hair throws on itself
	float open = mix(0.50, 1.0, t.g) * in_head;
	ALBEDO = c * mix(0.55, 1.0, open);
	dye = c;
	own = vec3(t.r, open, wet);
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(n + normalize(TANGENT) * (t.b - 0.5) * 1.5);
	along = normalize(BINORMAL);
	ROUGHNESS = mix(0.60, 0.30, wet);
	SPECULAR = 0.16;
	AO = open;
	AO_LIGHT_AFFECT = 0.0;
}

float gleam(vec3 t, vec3 h, float sharp) {
	float th = dot(t, h);
	return smoothstep(-1.0, 0.0, th) * pow(max(1.0 - th * th, 0.0), sharp);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float soft = clamp(nl * 0.70 + 0.30, 0.0, 1.0);
	float tl = dot(along, LIGHT);
	float kaj = sqrt(max(1.0 - tl * tl, 0.0));
	float through = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * 0.55 * own.y;     // the sun behind a head of hair
	vec3 lit = LIGHT_COLOR * ATTENUATION;
	float open = mix(0.35, 1.0, own.y);
	DIFFUSE_LIGHT += lit * (soft * mix(0.45, 1.0, kaj) * open + through) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float shift = (own.x - 0.5) * 0.30;                       // (every strand catches the light a little higher or lower)
	float a = gleam(normalize(along + NORMAL * (0.09 + shift)), h, mix(110.0, 190.0, own.z));
	float b = gleam(normalize(along - NORMAL * (0.16 - shift)), h, mix(22.0, 44.0, own.z));
	float seen = clamp(nl * 1.5 + 0.20, 0.0, 1.0) * own.y * own.y;
	SPECULAR_LIGHT += lit * seen * (a * (vec3(0.012) + dye * 0.12) * (1.0 + own.z * 2.5) * mix(0.4, 1.6, own.x) + b * (dye * 0.62 + 0.002));
}
