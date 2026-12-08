shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Ground: sand / grass / rock textures (CC0 ambientCG) blended by zone (UV.x: 0 sand, 1 grass, 2 rock), tinted by the biome's vertex colour.
uniform sampler2D sand_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float tiles_per_m = 0.4;
uniform float near_cut = 0.0; // the rough far copies are not drawn this close: they poke above the real ground, with nothing to stand on
uniform vec3 boost = vec3(1.8, 3.0, 3.0); // 1 / each texture's mean brightness (sand, grass, rock): only the grain is used, the biome colour sets the hue
varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri(sampler2D t, vec3 w) {
	vec3 b = pow(abs(wnor), vec3(4.0));
	b /= b.x + b.y + b.z;
	return texture(t, w.zy * tiles_per_m).rgb * b.x + texture(t, w.xz * tiles_per_m).rgb * b.y + texture(t, w.xy * tiles_per_m).rgb * b.z;
}

void fragment() {
	if (near_cut > 0.0 && distance(wpos.xz, CAMERA_POSITION_WORLD.xz) < near_cut) {
		discard;
	}
	float z = UV.x;
	float ws = clamp(1.0 - z, 0.0, 1.0);
	float wg = clamp(1.0 - abs(z - 1.0), 0.0, 1.0);
	float wr = clamp(z - 1.0, 0.0, 1.0);
	vec3 tex = tri(sand_tex, wpos) * boost.x * ws + tri(grass_tex, wpos) * boost.y * wg + tri(rock_tex, wpos) * boost.z * wr;
	float grain = dot(tex, vec3(0.333)); // texture as brightness only
	ALBEDO = grain * COLOR.rgb;
	ROUGHNESS = 1.0;
}
