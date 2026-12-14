shader_type sky;
// The sky (art pass, 2026-12-14; replaces Godot's procedural sky and the box clouds): the colours of the hour from
// sky.gd (same names as before), a sun disc with a soft glow round it, haze at the horizon, and real-looking clouds:
// two layers of drifting noise on a dome, lit from the sun's side (bright edges, grey bellies), as many as the weather
// says (`cover`). The reflection/ambient pass skips the clouds (cheap: the light of the sky doesn't flicker).

uniform vec3 sky_top_color : source_color = vec3(0.25, 0.5, 0.85);
uniform vec3 sky_horizon_color : source_color = vec3(0.7, 0.85, 0.95);
uniform vec3 ground_horizon_color : source_color = vec3(0.7, 0.85, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.3, 0.35, 0.4);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform float cover = 0.35;  // 0 clear .. 1 overcast
uniform float night = 0.0;
uniform vec2 drift = vec2(0.004, 0.0015);  // how the clouds move (sky.gd, from the wind)
uniform float energy = 1.0;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += vn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col;
	if (d.y >= 0.0) {
		float t = pow(1.0 - d.y, 3.0);
		col = mix(sky_top_color, sky_horizon_color, t);
	} else {
		col = mix(ground_horizon_color, ground_bottom_color, clamp(-d.y * 4.0, 0.0, 1.0));
	}
	vec3 sun = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun), 0.0);
	vec3 sun_col = LIGHT0_COLOR * LIGHT0_ENERGY;
	// glow round the sun, stronger near the horizon (low sun = warm, wide)
	col += sun_col * (pow(sd, 8.0) * 0.25 + pow(sd, 64.0) * 0.4) * (1.0 - night * 0.8);
	if (!AT_CUBEMAP_PASS && d.y > 0.0) {
		col += sun_col * smoothstep(0.9995, 0.99975, sd) * 6.0 * (1.0 - night);  // the disc
		// clouds on a dome ~2 km up
		vec2 uv = d.xz / (d.y + 0.08) * 0.55 + TIME * drift;
		float base = fbm(uv * 1.3);
		float detail = fbm(uv * 4.1 + TIME * drift * 3.0);
		float shape = base * 0.75 + detail * 0.35;
		float th = 0.66 - cover * 0.4;  // fair weather: scattered heaps; overcast: a closed grey layer
		float dens = smoothstep(th - 0.08, th + 0.16, shape);
		dens *= smoothstep(0.0, 0.12, d.y);
		// light: thin edges glow, thick middles are grey underneath, the side toward the sun is brighter
		float thick = smoothstep(0.0, 1.0, dens);
		float lit = mix(1.0, 0.55, thick * cover) + pow(sd, 4.0) * 0.6 * (1.0 - thick * 0.5);
		vec3 c = cloud_color * lit;
		c += sun_col * pow(sd, 12.0) * (1.0 - thick) * 0.8;  // silver lining
		col = mix(col, c, dens * 0.95);
		// haze over the horizon
		col = mix(col, sky_horizon_color, pow(1.0 - d.y, 12.0) * 0.6);
	}
	COLOR = col * energy;
}
