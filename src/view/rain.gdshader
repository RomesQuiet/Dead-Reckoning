shader_type spatial;
// The rain round the camera (src/view/sky.gd): every drop is one thin streak that falls through a box which goes with you. Nothing is
// moved by the script: where a drop is follows from its own dice and the clock (2026-12-28: it was 600 white sticks of 2 cm).
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform vec2 wind;  // blows to; 1 = 12 m/s
global uniform vec4 sea_sky;
global uniform vec4 sun_dir;
uniform float amount = 0.0;  // 0..1 how much of it falls
const vec3 BOX = vec3(26.0, 14.0, 26.0);

varying float seen;

void vertex() {
	vec4 d = INSTANCE_CUSTOM;  // the dice of this drop
	float fall = mix(7.5, 9.5, d.w);
	vec3 slant = vec3(wind.x * 5.0, -fall, wind.y * 5.0) / fall;
	vec3 cam = CAMERA_POSITION_WORLD;
	float down = mod(d.y * BOX.y - mod(TIME, 1000.0) * fall - mod(cam.y, BOX.y), BOX.y) - BOX.y * 0.4;
	vec2 flat_ = mod(d.xz * BOX.xz - mod(cam.xz, BOX.xz) - slant.xz * down, BOX.xz) - BOX.xz * 0.5;
	vec3 at = vec3(flat_.x, down, flat_.y);
	float away = length(at);
	vec3 along = normalize(slant);
	vec3 side = normalize(cross(along, at) + vec3(0.0001, 0.0, 0.0));
	float px = 1.3 * away / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5);  // never thinner than a pixel: it pales instead
	float wide = 0.006;
	seen = min(wide / px, 1.0) * smoothstep(0.7, 2.2, away) * (1.0 - smoothstep(9.0, 13.0, length(flat_))) * step(d.w, amount);
	vec3 p = at + side * VERTEX.x * max(wide, px) + along * VERTEX.y * mix(0.28, 0.42, d.x);
	POSITION = PROJECTION_MATRIX * (mat4(mat3(VIEW_MATRIX)) * vec4(p, 1.0));
	if (seen <= 0.001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	ALBEDO = sea_sky.rgb * 1.1 + vec3(sun_dir.w * 0.12) + vec3(0.20, 0.23, 0.28);
	ALPHA = seen * (1.0 - abs(UV.y * 2.0 - 1.0)) * 0.8;
}
