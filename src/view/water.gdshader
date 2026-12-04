shader_type spatial;
// Stylized sea: a STILL pattern of two crossing sine waves, lighter colour on the crests.
// No animation (developer, 2026-11-30: moving water looked strange and confused navigation); the fixed
// pattern gives you something to judge your own speed and turning against. Physics uses the flat WATER_LEVEL.
render_mode blend_mix, diffuse_toon, specular_toon;

uniform vec4 water_color : source_color = vec4(0.1, 0.45, 0.75, 0.68);  // clear enough to see the sea floor: sand shallows light, the deep dark
uniform vec4 crest_color : source_color = vec4(0.55, 0.85, 0.95, 0.9);
uniform float wave_height = 0.15;
uniform float wave_length = 18.0;

varying float crest;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = 6.2831 / wave_length;
	float a = world.x * k;
	float b = world.z * k * 0.8;
	VERTEX.y += wave_height * (sin(a) + sin(b));
	NORMAL = normalize(vec3(-wave_height * k * cos(a), 1.0, -wave_height * k * 0.8 * cos(b)));
	crest = (sin(a) + sin(b)) * 0.5;
}

void fragment() {
	vec4 c = mix(water_color, crest_color, smoothstep(0.55, 0.95, crest));
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.15;
}
