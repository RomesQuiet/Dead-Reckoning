// What the land's weather does to everything that stands in it (2026-12-29, developer: "way more environmental diversity"): snow
// on the tops, moss in wet lands, red dust or ash in dry ones, and mud of the place itself splashed up the foot of every wall.
// world_gen._tell_climate sets it for the island you are at (things are only drawn near you, so one climate at a time is enough).
global uniform vec4 climate;       // x snow, y moss, z dust, w: 1 = you stand under the open sky
global uniform vec4 climate_soil;  // the colour of the ground here (linear), a: unused

// c: the colour so far. n: the face. foot: metres above the house's ground. a, b: a broad and a fine noise 0..1. roof: 1 = it lies under the sky for sure; open: 1 = most likely
vec3 weathered(vec3 c, vec3 n, float foot, float a, float b, float roof, float open, inout float rough) {
	float wall = 1.0 - smoothstep(0.35, 0.6, abs(n.y));
	float up = clamp(n.y, 0.0, 1.0);
	vec3 soil = climate_soil.rgb;
	// rain throws the ground against the wall
	float splash = wall * step(-0.4, foot) * (1.0 - smoothstep(0.02, 0.30 + 0.75 * a, foot));
	c = mix(c, mix(c * soil * 4.0, soil, 0.45), splash * 0.62);
	// dust lies on what looks up and has blown into the rest
	c = mix(c, soil * 1.15, climate.z * (0.10 + 0.10 * a + 0.38 * up * b * max(roof, 0.35)));
	// moss: on roofs, tops and the damp foot of walls
	float damp = b * 0.55 + a * 0.45 + 0.16 * roof * up + 0.22 * splash;
	float moss = climate.y * smoothstep(0.62, 0.82, damp) * mix(0.55, 1.0, up);
	c = mix(c, vec3(0.060, 0.078, 0.022) * (0.7 + 0.8 * b), moss * 0.8);
	rough = mix(rough, 1.0, moss);
	// snow
	float lies = climate.x * smoothstep(0.38, 0.62, n.y + (b - 0.5) * 0.28 + (a - 0.5) * 0.12) * mix(climate.w * step(0.93, n.y) * 0.85 * open, 1.0, roof);
	c = mix(c, vec3(0.74, 0.77, 0.82) * (0.9 + 0.12 * b), lies);
	rough = mix(rough, 0.6, lies);
	return c;
}
