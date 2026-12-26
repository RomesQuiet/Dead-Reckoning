shader_type spatial;
render_mode cull_disabled;
// Birds on the wing, all of it here: nothing is worked out on the processor (birds_view.gd). INSTANCE_CUSTOM: r = where on its
// round, g = how wide, b = how high, a = how fast (0..1 each). COLOR.a of the vertex: how far out on the wing (0 = body).
uniform vec4 look = vec4(20.0, 14.0, 5.0, 7.0);  // round (m), height (m), beat (per s), speed (m/s)
uniform float glide = 0.5;  // share of the time it does not beat its wings
instance uniform float here = 0.0;  // 0..1: the flock comes and goes
varying vec3 tone;

void vertex() {
	float wide = look.x * (0.45 + 0.9 * INSTANCE_CUSTOM.g);
	float speed = look.w * (0.8 + 0.4 * INSTANCE_CUSTOM.a) / wide;
	float t = TIME * speed + INSTANCE_CUSTOM.r * 6.283;
	float turn = INSTANCE_CUSTOM.g > 0.5 ? 1.0 : -1.0;
	t *= turn;
	float wob = sin(t * 2.3 + INSTANCE_CUSTOM.b * 20.0);
	vec3 at = vec3(cos(t) * wide + wob * wide * 0.18, look.y * (0.6 + 0.8 * INSTANCE_CUSTOM.b) + sin(t * 1.7 + INSTANCE_CUSTOM.r * 9.0) * look.y * 0.12, sin(t) * wide * 0.8);
	float yaw = atan(-sin(t) * turn, cos(t) * 0.8 * turn);  // the way it flies
	float beat = TIME * look.z * (0.85 + 0.3 * INSTANCE_CUSTOM.a) + INSTANCE_CUSTOM.r * 40.0;
	float rests = smoothstep(glide - 0.1, glide + 0.1, 0.5 + 0.5 * sin(TIME * 0.5 + INSTANCE_CUSTOM.b * 31.0));
	float flap = sin(beat * 6.283) * 0.75 * rests + 0.16;
	vec3 v = VERTEX;
	float out_ = abs(v.x);
	v.y += flap * out_ * (0.55 + 0.6 * COLOR.a);
	v.x *= 1.0 - abs(flap) * 0.22 * COLOR.a;
	float bank = -turn * 0.35;
	v.xy = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * v.xy;
	mat3 r = mat3(vec3(cos(yaw), 0.0, -sin(yaw)), vec3(0.0, 1.0, 0.0), vec3(sin(yaw), 0.0, cos(yaw)));
	VERTEX = r * v * here + at;
	NORMAL = normalize(r * vec3(-flap * sign(v.x) * COLOR.a, 1.0, 0.0));
	tone = COLOR.rgb;
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = tone;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = tone * 0.25;
}
