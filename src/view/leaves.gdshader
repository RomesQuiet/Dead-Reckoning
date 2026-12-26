shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Leaves, needles, fronds, grass clumps (src/view/tree_maker.gd, art pass 2026-12-14): photo cut-outs (alpha scissor),
// tinted per plant kind, lit through from behind (sunlight through leaves), shaded with the crown's round normal (a
// tree reads as one soft mass, not a pile of cards), moved by the wind (wind.gdshaderinc). Instance custom data:
// r = colour variation, g = autumn/dryness, b = snow on top.

#include "res://src/view/wind.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dry_tint : source_color = vec3(0.85, 0.55, 0.2);
uniform float height_scale = 10.0;
uniform float translucency = 0.35;  // (2026-12-16: 0.6 lit the shade side as bright as the sun side: flat blobs)
global uniform float wetness;

varying vec3 crown_n;
varying vec4 inst;
varying float up_face;

varying flat float sunned;  // (clouds)

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	sunned = cloud_shade(root.xz, distance(root, CAMERA_POSITION_WORLD));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * wind_offset(root, VERTEX, COLOR, height_scale);  // (only the push goes through the world: whole places there go in 8 mm steps far out)
	crown_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	up_face = crown_n.y;
	inst = INSTANCE_CUSTOM;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	// far off, thin branches would fade out of the smaller pictures: let more of them count
	float solid = t.a * (1.0 + clamp(length(VERTEX) * 0.012, 0.0, 0.9));
	if (solid < 0.42) {
		discard;
	}
	vec3 c = t.rgb * tint * (0.85 + 0.3 * inst.r);
	c = mix(c, t.rgb * dry_tint * 1.3 * dot(t.rgb, vec3(0.4)) / max(dot(t.rgb, vec3(0.333)), 0.01), clamp(inst.g, 0.0, 1.0));
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 0.84) * 0.9;
	// deeper inside the crown = darker (less sky reaches it)
	c *= mix(0.40, 1.0, smoothstep(-0.7, 0.7, up_face));
	// (no snow on the needles: as cards it read as white halos; snowy pines keep their snowy ground)
	c *= mix(1.0, 0.7, wetness);
	ALBEDO = c * sunned;
	vec3 n = normalize((VIEW_MATRIX * vec4(crown_n, 0.0)).xyz);
	NORMAL = FRONT_FACING ? n : n;  // (both sides share the crown's normal: a card seen from behind isn't black)
	BACKLIGHT = c * sunned * translucency;
	ROUGHNESS = mix(0.65, 0.3, wetness);
	SPECULAR = 0.3 * smoothstep(0.05, 0.6, dot(n, VIEW));  // (seen from below the crown's direction points away from you, and every leaf mirrored the sky: blue woods)
}
