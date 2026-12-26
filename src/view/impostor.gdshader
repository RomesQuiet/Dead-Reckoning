shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Far trees (src/view/impostor.gd): a picture of the tree on two crossed cards, cut out by its alpha, lit by the real
// sun as a round crown (the normal points out from the middle of the card toward you), sunlight through the leaves.
// Instance custom: r = colour variation (as the real trees), g = which picture of the stack. Fades in by dithering near the start of its range.

uniform sampler2DArray pictures : source_color, filter_linear_mipmap, repeat_disable;
global uniform float wetness;
#include "res://src/view/clouds.gdshaderinc"

varying float vary;
varying flat float which;

varying flat float sunned;  // (clouds)

void vertex() {
	sunned = cloud_shade(MODEL_MATRIX[3].xz, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	vary = INSTANCE_CUSTOM.r;
	which = INSTANCE_CUSTOM.g;
}

void fragment() {
	vec4 t = texture(pictures, vec3(UV, which), -1.3);  // (sharper than it should be: averaged, a crown turned into a smooth clay ball)
	if (t.a < 0.42) {
		discard;
	}
	vec2 q = floor(UV * vec2(46.0, 60.0) + vary * 91.0);  // clumps of leaves, lighter and darker
	float clump = fract(sin(dot(q, vec2(127.1, 311.7))) * 43758.5453) * 0.6 + fract(sin(dot(floor(q * 0.37), vec2(269.5, 183.3))) * 43758.5453) * 0.4;
	vec3 c = t.rgb * (0.72 + 0.56 * clump) * (0.80 + 0.22 * vary) * mix(0.62, 1.0, smoothstep(0.95, 0.35, UV.y));  // (the skirts of a wood lie in its own shade)
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 0.9) * 0.9;  // (real leaves mirror a little sky: a picture of them alone is too green)
	c *= sunned;
	ALBEDO = c * mix(1.0, 0.75, wetness);
	// a round crown: the normal leans out toward the card's sides and up toward its top
	vec3 n = normalize(vec3((UV.x - 0.5) * 1.4, 0.6 - UV.y * 0.6 + 0.3, 1.0));
	NORMAL = normalize(n);
	BACKLIGHT = c * 0.4;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
