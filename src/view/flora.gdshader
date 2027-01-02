shader_type spatial;
// Plants and trees without their own model (src/view/flora_view.gd): vertex-coloured, and swaying in the world's wind
// (global `wind`, the same the sails and flags get): the higher a vertex, the more it moves; gusts roll through; each
// plant has its own phase from where it stands.
render_mode depth_draw_opaque;

#include "res://src/view/air.gdshaderinc"

vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.2));  // (4x smoothing reads past a triangle's edge: below 0 = a broken pixel, a white ball in the glow)
#endif
}

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float force = clamp(length(wind), 0.0, 1.0);
	vec2 dir = force > 0.001 ? wind / force : vec2(1.0, 0.0);
	float bend = clamp(VERTEX.y * 0.12, 0.0, 1.5);
	bend *= bend;
	vec2 seed = fract(root.xz * vec2(0.0137, 0.0191));
	float blow = force * force * gust_at(root.xz) + 0.1 * force;
	vec2 push = (dir * (0.16 * blow + 0.05 * force * tremble(seed, 0.5)) + vec2(-dir.y, dir.x) * 0.04 * force * tremble(seed + 0.4, 0.6)) * bend;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x, 0.0, push.y);
}

void fragment() {
	vec3 c = vcol(COLOR.rgb);
	ALBEDO = c * (0.88 + 0.12 * smoothstep(0.0, 1.0, UV.y));
}
