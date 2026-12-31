shader_type canvas_item;
// Behind a game menu (2026-12-28): the world out of focus and in shadow, darker toward the corners, so the page is
// what you read. Before, it was a flat dark wash with every sharp edge of the town still showing round the frame.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 7.0;
	vec3 c = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			c += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * px, 3.0).rgb;
		}
	}
	c = c / 9.0 * vec3(0.36, 0.34, 0.32);
	float edge = smoothstep(0.3, 0.75, distance(UV, vec2(0.5)));
	COLOR = vec4(mix(c, vec3(0.016, 0.013, 0.010), edge * 0.85), 1.0);
}
