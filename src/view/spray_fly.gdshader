shader_type particles;
// How spray flies (src/view/spray.gd): drops fall and are held back by the air, mist hangs in it and goes with the wind.
// CUSTOM: x = age (0..1), y = how long it lives (s), z = its own dice, w = 0 a drop .. 1 mist.
render_mode disable_force, keep_data;

global uniform vec2 wind;  // blows to; 1 = 12 m/s
uniform float sea = -0.4;

void start() {
	// (nothing starts by itself: once spray.gd has thrown one, only what it throws exists)
}

void process() {
	float dt = min(DELTA, 0.067);  // (the game itself goes no faster than 4 steps a picture: in a hitch the drops ran on ahead of the ship)
	CUSTOM.x += dt / max(CUSTOM.y, 0.05);
	if (CUSTOM.x >= 1.0) {
		ACTIVE = false;
	}
	float m = CUSTOM.w;
	vec3 air = vec3(wind.x, 0.0, wind.y) * 12.0 * (0.55 + 0.45 * m);
	VELOCITY += (air - VELOCITY) * (1.0 - exp(-dt * mix(0.55, 2.6, m)));
	VELOCITY.y -= 9.81 * mix(1.0, 0.10, m) * dt;
	TRANSFORM[3].xyz += VELOCITY * dt;
	float size = length(TRANSFORM[0].xyz) * (1.0 + dt * mix(1.1, 0.8, m));
	TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
	TRANSFORM[1].xyz = VELOCITY / max(length(VELOCITY), 0.1) * size;  // (spray.gdshader reads the way it flies from here)
	TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
	if (TRANSFORM[3].y < sea - 1.6 && VELOCITY.y < 0.0) {
		ACTIVE = false;
	}
}
