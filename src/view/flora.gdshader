shader_type spatial;
// Plants and trees without their own model (src/view/flora_view.gd): vertex-coloured, and swaying in the world's wind
// (global `wind`, the same the sails and flags get): the higher a vertex, the more it moves; gusts roll through; each
// plant has its own phase from where it stands.
render_mode diffuse_toon, specular_disabled;

global uniform vec2 wind;

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float force = clamp(length(wind), 0.0, 1.0);
	vec2 dir = force > 0.001 ? wind / force : vec2(1.0, 0.0);
	float bend = clamp(VERTEX.y * 0.12, 0.0, 1.5);
	bend *= bend;
	float phase = root.x * 0.21 + root.z * 0.17;
	float gust = 0.6 + 0.4 * sin(TIME * 0.8 - dot(root.xz, dir) * 0.08);
	float sway = (0.04 + 0.1 * force) * gust * sin(TIME * (1.1 + force) + phase) + 0.05 * force * gust;
	float flutter = 0.015 * sin(TIME * 5.0 + phase * 3.0 + VERTEX.y * 2.0) * (0.3 + force);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.xz += dir * (sway + flutter) * bend;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec3 c = vcol(COLOR.rgb);
	ALBEDO = c * (0.88 + 0.12 * smoothstep(0.0, 1.0, UV.y));
}
