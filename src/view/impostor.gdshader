shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Far trees (src/view/impostor.gd): a picture of the tree on two crossed cards, cut out by its alpha, lit by the real
// sun as a round crown (the normal points out from the middle of the card toward you), sunlight through the leaves.
// Instance custom: r = colour variation (as the real trees). Fades in by dithering near the start of its range.

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
global uniform float wetness;

varying float vary;

void vertex() {
	vary = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec4 t = texture(picture, UV);
	if (t.a < 0.5) {
		discard;
	}
	vec3 c = t.rgb * (0.88 + 0.24 * vary);
	ALBEDO = c * mix(1.0, 0.75, wetness);
	// a round crown: the normal leans out toward the card's sides and up toward its top
	vec3 n = normalize(vec3((UV.x - 0.5) * 1.4, 0.6 - UV.y * 0.6 + 0.3, 1.0));
	NORMAL = normalize(n);
	BACKLIGHT = c * 0.4;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
