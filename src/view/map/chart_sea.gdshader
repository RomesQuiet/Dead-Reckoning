shader_type canvas_item;
// The chart's open sea: blue ink on old paper, mottled and grained, with the rhumb lines a sea chart has, drawn in
// world metres so they move with the map. Beyond the storm wall the sea goes black.

uniform vec2 size = vec2(1000.0);  // the chart in pixels
uniform vec2 center = vec2(0.0);   // world x/z in its middle
uniform float mpp = 100.0;         // metres per pixel
uniform float wall = 100500.0;

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	vec2 pix = (UV - 0.5) * size;
	vec2 world = center + pix * mpp;
	vec3 c = vec3(0.155, 0.31, 0.40);
	c *= 0.93 + 0.1 * grain(world / 9000.0) + 0.05 * grain(world / 2300.0);
	c += (grain(pix * 0.6) - 0.5) * 0.035;  // the paper's tooth (stays with the screen)
	// Rhumb lines: 16 bearings out of five roses.
	float line = 0.0;
	for (int i = 0; i < 5; i++) {
		vec2 rose = i == 0 ? vec2(0.0) : vec2(i == 1 || i == 2 ? -1.0 : 1.0, i == 1 || i == 3 ? -1.0 : 1.0) * 45000.0;
		vec2 d = world - rose;
		float a = atan(d.y, d.x);
		float step_a = TAU / 16.0;
		float off = abs(fract(a / step_a + 0.5) - 0.5) * step_a * length(d) / mpp;
		line = max(line, (1.0 - smoothstep(0.3, 1.1, off)) * (1.0 - smoothstep(30000.0, 75000.0, length(d))));
	}
	c = mix(c, vec3(0.86, 0.76, 0.52), line * 0.16);
	float out_r = length(world) - wall;
	c = mix(c, vec3(0.05, 0.06, 0.09), smoothstep(-600.0, 900.0, out_r));
	c *= 1.0 - 0.28 * pow(length(UV - 0.5) * 1.35, 3.0);  // the lamp's light falls off toward the corners
	COLOR = vec4(c, 1.0);
}
