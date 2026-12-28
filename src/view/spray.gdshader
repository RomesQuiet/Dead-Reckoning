shader_type spatial;
// Drops and mist thrown up by the sea (src/view/spray.gd): each picture is a handful of drops (assets made in csharp/Sim/Drops.cs) that
// tears apart as it flies; lit by the sky and the sun, brightest against the sun, as wet spray is.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D drops : filter_linear_mipmap;  // four pictures side by side: R = drops, G = mist
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
global uniform vec4 sea_sky;
global uniform vec4 sun_dir;

varying float age;
varying float misty;
varying float pic;

void vertex() {
	age = INSTANCE_CUSTOM.x;
	misty = INSTANCE_CUSTOM.w;
	pic = floor(fract(INSTANCE_CUSTOM.z * 91.7) * 4.0);
	float size = length(MODEL_MATRIX[0].xyz);
	// drops lie along the way they fly and are drawn out by it; mist just turns
	float a = INSTANCE_CUSTOM.z * 6.2831 + age * (fract(INSTANCE_CUSTOM.z * 7.3) - 0.5) * 1.5;
	vec2 up = vec2(-sin(a), cos(a));
	float long_ = 1.0;
	vec2 going = (mat3(VIEW_MATRIX) * MODEL_MATRIX[1].xyz).xy / max(size, 0.0001);
	if (misty < 0.5) {
		up = normalize(going + vec2(0.0001, 0.0));
		long_ = 0.75 + 0.75 * length(going);
	}
	vec2 p = (vec2(up.y, -up.x) * VERTEX.x - up * VERTEX.y * long_) * size;
	vec4 mid = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	POSITION = PROJECTION_MATRIX * (mid + vec4(p, 0.0, 0.0));
	VERTEX = (mid + vec4(p, 0.0, 0.0)).xyz;
}

void fragment() {
	vec2 t = textureLod(drops, vec2((UV.x + pic) * 0.25, UV.y), max(log2(length(dFdx(UV)) * 128.0), 0.0)).rg;
	float grain = smoothstep(age * 0.75, age * 0.75 + 0.30, t.r);  // the drops part: the thin ones go first
	float a = mix(max(grain * 0.75, t.g * (1.0 - age) * 0.42), smoothstep(age * 0.6, 1.0, t.g) * (1.0 - age) * 0.34, misty);
	vec4 b = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	a *= smoothstep(0.0, mix(0.08, 0.6, misty), VERTEX.z - b.z / b.w);
	a *= smoothstep(0.25, 1.0, -VERTEX.z) * COLOR.a * smoothstep(1.0, 0.8, age);
	vec3 sun = normalize((VIEW_MATRIX * vec4(sun_dir.xyz + vec3(0.0, 0.001, 0.0), 0.0)).xyz);
	float against = pow(clamp(dot(normalize(VERTEX), sun), 0.0, 1.0), 6.0);
	ALBEDO = sea_sky.rgb * 0.62 + vec3(1.0, 0.95, 0.86) * sun_dir.w * (0.26 + 0.9 * against);
	ALPHA = clamp(a, 0.0, 1.0);
}
