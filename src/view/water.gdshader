shader_type spatial;
// The sea. The swells are src/sim/waves.gd's (world_gen.gd passes them every frame), the same ones ships ride.
// Only water at sea level near the camera is lifted: rivers, lakes and the far ring stay flat.
render_mode blend_mix, diffuse_toon, specular_toon;

uniform vec4 water_color : source_color = vec4(0.1, 0.45, 0.75, 0.68);  // clear enough to see the sea floor: sand shallows light, the deep dark
uniform vec4 crest_color : source_color = vec4(0.55, 0.85, 0.95, 0.9);
uniform vec4 waves[4];  // (kx, kz, amplitude, phase)
uniform float pattern = 1.0;  // the fixed light patches that let you judge your speed

varying float crest;
varying float lift;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = abs(world.y + 0.4) < 0.3 ? 1.0 - smoothstep(150.0, 188.0, length(VERTEX.xz)) : 0.0;
	float h = 0.0;
	vec2 slope = vec2(0.0);
	float full = 0.001;
	for (int i = 0; i < 4; i++) {
		float a = waves[i].x * world.x + waves[i].y * world.z + waves[i].w;
		h += waves[i].z * sin(a);
		slope += waves[i].xy * waves[i].z * cos(a);
		full += waves[i].z;
	}
	VERTEX.y += h * fade;
	NORMAL = normalize(vec3(-slope.x * fade, 1.0, -slope.y * fade));
	lift = clamp(h / full, -1.0, 1.0) * fade * min(full * 2.0, 1.0);
	crest = (sin(world.x * 0.35) + sin(world.z * 0.28)) * 0.5 * pattern;
}

void fragment() {
	vec4 c = mix(water_color, crest_color, smoothstep(0.55, 0.95, crest) * 0.5);
	c = mix(c, crest_color, smoothstep(0.35, 0.95, lift) * 0.8);  // the tops catch the light and break
	c.rgb *= 1.0 + min(lift, 0.0) * 0.25;  // troughs darker
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.15;
}