shader_type spatial;
// Eyes, teeth and tongue (src/bridge/PersonBridge.cs). The iris in the picture is grey: the person's colour goes on it.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 eye_tone : source_color, instance_index(4) = vec4(0.22, 0.13, 0.07, 1.0);

varying flat float what;

void vertex() {
	what = floor(CUSTOM0.x * 255.0 + 0.5);
}

void fragment() {
	if (what < 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float a = length(p) * 1.948;  // the angle from the middle of the pupil
		vec2 dir = length(p) > 0.001 ? normalize(p) : vec2(0.0);
		// the iris lies a little behind the cornea: it slides as you look past it
		vec3 v = normalize(VERTEX);
		vec2 slide = vec2(dot(-v, TANGENT), dot(-v, BINORMAL)) * 0.055 * smoothstep(0.55, 0.0, a);
		vec2 q = dir * sin(min(a, 1.55)) - slide;
		vec4 t = texture(picture, vec2((q.x * 0.5 + 0.5) * 0.5, q.y * 0.5 + 0.5));
		float r = length(q);
		vec3 iris = eye_tone.rgb * (0.35 + 1.5 * t.r) * smoothstep(0.43, 0.33, r) + eye_tone.rgb * 0.05;
		iris *= smoothstep(0.115, 0.145, r);
		vec3 white = t.rgb * vec3(0.92, 0.90, 0.88);
		vec3 c = mix(white, iris, t.a);
		float lid = smoothstep(-0.10, 0.55, -(UV.y * 2.0 - 1.0) + 0.18) * 0.55 + smoothstep(0.55, 1.05, a) * 0.5;  // shade under the upper lid and in the corners
		ALBEDO = c * (1.0 - clamp(lid, 0.0, 0.8));
		ROUGHNESS = 0.06;
		SPECULAR = 0.55;
		AO = 1.0 - clamp(lid, 0.0, 0.7) * 0.8;
		AO_LIGHT_AFFECT = 0.4;
	} else {
		vec2 uv = what < 1.5 ? vec2(0.5 + UV.x * 0.5, UV.y) : vec2(0.875 + clamp(UV.x, 0.0, 1.0) * 0.125, clamp(UV.y, 0.0, 1.0) * 0.25);
		ALBEDO = texture(picture, uv).rgb * (what < 1.5 ? vec3(0.62, 0.58, 0.50) : vec3(0.6));
		ROUGHNESS = 0.25;
		AO = 0.45;
		AO_LIGHT_AFFECT = 0.7;
	}
}
