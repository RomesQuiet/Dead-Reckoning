shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Eyelashes and eyebrows (src/bridge/PersonBridge.cs): fine enough that they must fade, not be cut out. Near faces only.

uniform sampler2DArray strands : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 hair_tone : source_color, instance_index(2) = vec4(0.12, 0.08, 0.05, 1.0);

varying flat float cell;

void vertex() {
	cell = floor(CUSTOM0.y * 255.0 + 0.5);
}

void fragment() {
	vec2 uv = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + clamp(UV, 0.004, 0.996)) * 0.25;
	float a = texture(strands, vec3(uv, 10.0)).a;
	bool lash = cell < 1.5;
	vec3 grey = vec3(0.40, 0.39, 0.37);
	ALBEDO = lash ? vec3(0.018, 0.013, 0.010) : mix(hair_tone.rgb * 0.62, grey, hair_tone.a * 0.55);
	ALPHA = a * (lash ? 0.88 : 0.80) * clamp(1.6 - length(VERTEX) / 14.0, 0.0, 1.0);
	ROUGHNESS = 0.8;
}
