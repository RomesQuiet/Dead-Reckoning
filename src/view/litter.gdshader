shader_type spatial;
render_mode cull_disabled;
// The small things on the ground (src/view/litter_maker.gd): coloured point by point. COLOR.a: how much the wind moves that point.
// Far off they sink into the ground instead of popping away.
#include "res://src/view/air.gdshaderinc"
#include "res://src/view/clouds.gdshaderinc"
global uniform float wetness;
uniform float gone = 34.0;  // metres
varying flat float sunned;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(at.xz, CAMERA_POSITION_WORLD.xz);
	vec2 dir = wind * gust_at(at.xz);
	VERTEX.xz += (dir * 0.16 + 0.03 * vec2(tremble(at.xz * 0.13, 1.6), tremble(at.zx * 0.17 + 0.4, 1.4)) * (0.3 + length(dir))) * COLOR.a;
	VERTEX.y -= smoothstep(gone - 7.0, gone, d) * 0.7;
	sunned = cloud_shade(at.xz, d);
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * mix(1.0, 0.62, wetness * 0.7) * sunned;
	ROUGHNESS = mix(0.86, 0.3, wetness * 0.7);
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.35 * step(0.01, COLOR.a);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
