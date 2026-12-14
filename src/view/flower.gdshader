shader_type spatial;
render_mode cull_disabled;

// Vertex colours: Compatibility hands them over as they look; Forward+ wants them converted from sRGB.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(c, vec3(2.2));
#endif
}
// Wild flowers (src/view/grass_view.gd; the grass has its own grass.gdshader since 2026-12-14): the instance colour, darker at the root, swaying in the wind,
// shrinking away at the far edge. UV.y: 0 root, 1 tip. UV.x 1: a flower's green stem.
uniform float fade_end = 56.0;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = 1.0 - smoothstep(fade_end * 0.7, fade_end, distance(w.xz, CAMERA_POSITION_WORLD.xz));
	VERTEX.y *= far;
	float gust = sin(TIME * 1.7 + w.x * 0.35 + w.z * 0.22) + 0.5 * sin(TIME * 3.1 + w.z * 0.9);
	VERTEX.xz += vec2(0.06, 0.035) * gust * UV.y * UV.y * far;
}

void fragment() {
	vec3 c = vcol(COLOR.rgb);
	if (UV.x > 0.5) {
		c = vec3(0.18, 0.36, 0.12);
	}
	ALBEDO = c * mix(0.7, 1.0, UV.y);
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; // lit like the ground under it, both sides
	ROUGHNESS = 1.0;
}
