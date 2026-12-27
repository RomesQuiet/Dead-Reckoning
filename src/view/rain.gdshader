shader_type spatial;
// The rain round the camera (src/view/sky.gd): every drop is one thin streak that falls through a box which goes with you. Nothing is
// moved by the script: where a drop is follows from its own dice and the clock (2026-12-28: it was 600 white sticks of 2 cm).
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform vec2 wind;  // blows to; 1 = 12 m/s
global uniform vec4 sea_sky;
global uniform vec4 sun_dir;
uniform float snow = 0.0;  // 1 = flakes, on the snowy islands
uniform float amount = 0.0;  // 0..1 how much of it falls
const vec3 BOX = vec3(26.0, 14.0, 26.0);

varying float seen;
varying float seen_snow;

void vertex() {
	vec4 d = INSTANCE_CUSTOM;  // the dice of this drop
	float fall = mix(mix(7.5, 9.5, d.w), mix(0.9, 1.6, d.w), snow);
	vec3 slant = vec3(wind.x * 5.0, -fall, wind.y * 5.0) / mix(fall, 3.2, snow);
	slant.y = -1.0;
	vec3 cam = CAMERA_POSITION_WORLD;
	float down = mod(d.y * BOX.y - mod(TIME, 1000.0) * fall - mod(cam.y, BOX.y), BOX.y) - BOX.y * 0.4;
	vec2 flat_ = mod(d.xz * BOX.xz - mod(cam.xz, BOX.xz) - slant.xz * down, BOX.xz) - BOX.xz * 0.5;
	vec3 at = vec3(flat_.x, down, flat_.y);
	at.xz += snow * vec2(sin(TIME * 0.9 + d.x * 40.0), cos(TIME * 0.7 + d.z * 40.0)) * 0.35;  // flakes wander
	float away = length(at);
	vec3 along = normalize(slant);
	vec3 side = normalize(cross(along, at) + vec3(0.0001, 0.0, 0.0));
	float px = 1.3 * away / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5);  // never thinner than a pixel: it pales instead
	float wide = mix(0.0065, 0.045, snow);
	seen_snow = snow;
	seen = min(wide / px, 1.0) * smoothstep(0.7, 2.2, away) * (1.0 - smoothstep(9.0, 13.0, length(flat_))) * step(d.w, amount) * mix(0.55 + 0.45 * sin(dot(cam.xz + at.xz, vec2(0.21, 0.13)) - TIME * 2.4), 1.0, max(snow, 0.35));  // it comes in sheets
	vec3 p = at + side * VERTEX.x * max(wide, px) + along * VERTEX.y * mix(mix(0.28, 0.42, d.x) * (0.8 + 0.5 * amount), max(wide, px), snow);
	POSITION = PROJECTION_MATRIX * (mat4(mat3(VIEW_MATRIX)) * vec4(p, 1.0));
	if (seen <= 0.001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	ALBEDO = sea_sky.rgb * 1.1 + vec3(sun_dir.w * 0.12) + vec3(0.20, 0.23, 0.28);
	ALBEDO = mix(ALBEDO, ALBEDO + vec3(0.25), seen_snow);
	ALPHA = seen * mix((1.0 - abs(UV.y * 2.0 - 1.0)) * 0.8, smoothstep(0.5, 0.2, length(UV - 0.5)) * 0.95, seen_snow);
}
