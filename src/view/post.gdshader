shader_type canvas_item;
// The light of the picture (src/view/post_fx.gd): sun shafts streaming from the sun through gaps (trees, towers, sails),
// a soft vignette, and a gentle colour grade. Sees only the 3D picture; the HUD draws over it.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 sun_uv = vec2(0.5, 0.2);
uniform float shafts = 0.0;
uniform vec3 shaft_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float vignette = 0.13;
uniform float aspect = 1.78;
uniform float under = 0.0;  // 0..1: the camera is under the water (post_fx.gd)

void fragment() {
	vec2 uv = SCREEN_UV;
	if (under > 0.001) {  // under the water: the picture wavers
		uv += vec2(sin(uv.y * 28.0 + TIME * 2.1), cos(uv.x * 23.0 + TIME * 1.7)) * 0.004 * under;
	}
	vec3 col = textureLod(screen, uv, 0.0).rgb;
	{  // what lies in front stands out from what lies behind it: contrast with the picture round it, not with a fixed grey
		vec2 px = 1.0 / vec2(textureSize(screen, 0));
		vec3 around = vec3(0.0);
		for (int i = 0; i < 6; i++) {  // (six looks on a ring; no chain of smaller pictures: that cost 3 ms)
			float a = float(i) * 1.0472 + 0.4;
			around += textureLod(screen, uv + vec2(cos(a), sin(a)) * px * (i % 2 == 0 ? 11.0 : 24.0), 0.0).rgb;
		}
		around /= 6.0;
		float here = dot(col, vec3(0.3, 0.59, 0.11));
		float there = dot(around, vec3(0.3, 0.59, 0.11));
		col *= 1.0 + clamp((here - there) / (there + 0.2), -0.45, 0.0) * 0.4;
	}
	if (under > 0.001) {  // ...is soft (light scattered in the water) and blue-green, darker the further down you look
		vec3 soft = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			soft += texture(screen, uv + vec2(cos(a), sin(a) * aspect) * 0.006).rgb;
		}
		col = mix(col, soft / 8.0, 0.35 * under);
		float lum0 = dot(col, vec3(0.3, 0.59, 0.11));
		vec3 water = vec3(0.05, 0.32, 0.36) * (0.45 + 0.9 * (1.0 - SCREEN_UV.y));
		col = mix(col, water + col * vec3(0.35, 0.75, 0.75), 0.4 * under);
		col += vec3(0.6, 0.9, 0.85) * pow(max(1.0 - SCREEN_UV.y * 1.4, 0.0), 3.0) * 0.25 * under * lum0;  // light from above
	}
	if (shafts > 0.001) {
		vec2 d = sun_uv - SCREEN_UV;
		float reach = length(d * vec2(aspect, 1.0));
		vec2 stepv = d / 16.0 * 0.85;
		vec2 p = SCREEN_UV + stepv * fract(sin(dot(SCREEN_UV * 1000.0, vec2(12.9, 78.2))) * 43758.5);  // jitter: no banding
		float acc = 0.0;
		float w = 1.0;
		for (int i = 0; i < 16; i++) {
			p += stepv;
			vec3 s = texture(screen, p).rgb;
			float l = dot(s, vec3(0.3, 0.59, 0.11));
			acc += smoothstep(0.72, 0.98, l) * w;
			w *= 0.93;
		}
		col += shaft_color * (acc / 16.0) * shafts * smoothstep(1.6, 0.0, reach) * 0.9;
	}
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(vec3(lum), col, 1.08);                 // a touch more colour
	col = (col - 0.5) * 1.04 + 0.5;                  // a touch more contrast
	vec2 q = SCREEN_UV - 0.5;
	col *= 1.0 - vignette * smoothstep(0.35, 0.95, length(q * vec2(aspect * 0.6, 1.0)) * 1.25);
	COLOR = vec4(col, 1.0);
}
