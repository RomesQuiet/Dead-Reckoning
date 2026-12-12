shader_type spatial;
// Wet skin and clothes (src/view/water_life.gd): a dark glossy film laid over a person (material_overlay) after a swim,
// in the rain or when a sea comes over the rail; `wet` 0..1 per body, drying off over a minute or two.
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

instance uniform float wet = 0.0;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = wet * 0.32;
	ROUGHNESS = 0.16;
	SPECULAR = 0.9;
}