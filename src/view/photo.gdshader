shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Photo-scanned things (src/view/props.gd): colour, bumps, and occlusion / roughness / metal in one picture. Rain
// darkens them and makes them shine; a little of everybody's own dirt and tone so two barrels are never twins.

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float depth = 1.0;
global uniform float wetness;

varying flat float own;

void vertex() {
	own = fract(dot(floor(MODEL_MATRIX[3].xyz * 7.0), vec3(0.317, 0.713, 0.539)));
}

void fragment() {
	vec4 c = texture(colour, UV);
	vec3 s = texture(surface, UV).rgb;
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float wet = wetness * (0.45 + 0.55 * clamp(up.y, 0.0, 1.0));
	vec3 a = c.rgb * tint * (0.86 + 0.22 * own);
	ALBEDO = a * mix(1.0, 0.6, wet * (1.0 - s.b)) * mix(1.0, s.r, 0.45);  // (hollows and joints stay dark in the sun too)
	ROUGHNESS = mix(clamp(s.g, 0.05, 1.0), 0.22, wet * 0.75);
	METALLIC = s.b;
	SPECULAR = 0.45;
	AO = s.r;
	AO_LIGHT_AFFECT = 0.65;
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = depth * 1.35;
}
