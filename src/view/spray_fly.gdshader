shader_type particles;
// How spray flies (src/view/spray.gd): drops fall and are held back by the air, mist hangs in it and goes with the wind.
// CUSTOM: x = age (0..1), y = how long it lives (s), z = its own dice, w = 0 a drop .. 1 mist.
render_mode disable_force, keep_data;

global uniform vec2 wind;  // blows to; 1 = 12 m/s
uniform float sea = -0.4;

void start() {
	ACTIVE = false;  // (nothing by itself: only what spray.gd throws)
}

void process() {
	CUSTOM.x += DELTA / max(CUSTOM.y, 0.05);
	if (CUSTOM.x >= 1.0) {
		ACTIVE = false;
	}
	float m = CUSTOM.w;
	vec3 air = vec3(wind.x, 0.0, wind.y) * 12.0 * (0.55 + 0.45 * m);
	VELOCITY += (air - VELOCITY) * (1.0 - exp(-DELTA * mix(0.55, 2.6, m)));
	VELOCITY.y -= 9.81 * mix(1.0, 0.10, m) * DELTA;
	TRANSFORM[3].xyz += VELOCITY * DELTA;
	float grow = 1.0 + DELTA * mix(0.8, 1.5, m);
	TRANSFORM[0].xyz *= grow;
	TRANSFORM[1].xyz *= grow;
	TRANSFORM[2].xyz *= grow;
	if (TRANSFORM[3].y < sea - 1.6 && VELOCITY.y < 0.0) {
		ACTIVE = false;
	}
}
