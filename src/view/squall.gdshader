shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A squall seen from afar (src/view/hazards.gd): sheets of rain under a dark cloud. No edges: it thins to nothing where
// you look past its side, and toward the top and the sea. cloud = 1: the cloud over it.

uniform float cloud = 0.0;
uniform float seed = 0.0;
global uniform vec4 sea_sky;

uniform vec3 half_ = vec3(100.0, 60.0, 100.0);  // half the cloud's size
global uniform vec4 sun_dir;
global uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;

varying vec3 local;

// How thick the cloud is at p (in its own box): a flat foot, heaps on top, torn sides.
float thick(vec3 p) {
	vec3 q = p / half_;
	float r = length(q.xz);
	float h = q.y * 0.5 + 0.5;
	if (h < 0.0 || h > 1.0 || r > 1.0) {
		return 0.0;
	}
	vec2 at = q.xz * 0.085 + vec2(TIME * 0.0009, seed);
	vec2 lean = vec2(h * 0.045, h * -0.03);  // (what it is made of changes with the height too, or it stands there like a comb)
	float heap = textureLod(cloud_tex, at + lean, 1.0).g * 0.6 + textureLod(cloud_tex, at * 2.7 - lean * 3.0, 1.0).g * 0.4;
	float curl = textureLod(cloud_tex, at * 5.0 + lean * 9.0, 1.0).b;
	r += (0.5 - heap) * 0.9 + (h - 0.35) * 0.35;  // (no two sides alike, narrower on top)
	float body = smoothstep(0.95, 0.35, r) * smoothstep(0.0, 0.12, h + (curl - 0.5) * 0.12) * smoothstep(1.0, 0.45, h + (0.5 - heap) * 0.8);
	return clamp(body * 1.3 - (1.0 - curl) * 0.55, 0.0, 1.0);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float round_it = atan(local.x, local.z) * 12.0;
	vec3 grey = mix(sea_sky.rgb, vec3(dot(sea_sky.rgb, vec3(0.33))), 0.6);
	if (cloud > 0.5) {  // the cloud itself: marched through, dark and flat below, heaped and lit from the sun's side above
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		vec3 way = normalize(local - eye);
		// where the ray goes in and out of the box round it
		vec3 a = (-half_ - eye) / way;
		vec3 b = (half_ - eye) / way;
		vec3 lo = min(a, b);
		vec3 hi = max(a, b);
		float from = max(max(max(lo.x, lo.y), lo.z), 0.0);
		float to = min(min(hi.x, hi.y), hi.z);
		if (to <= from) {
			discard;
		}
		vec3 sun = normalize(sun_dir.xyz + vec3(0.0, 0.15, 0.0));
		float stride = (to - from) / 18.0;
		float t = from + stride * fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))));
		float left = 1.0;
		vec3 got = vec3(0.0);
		for (int i = 0; i < 18; i++) {
			vec3 p = eye + way * t;
			float d = thick(p);
			if (d > 0.01) {
				float shade = exp(-(thick(p + sun * half_.y * 0.22) * 1.6 + thick(p + sun * half_.y * 0.5) * 1.4));
				float high = clamp(p.y / half_.y * 0.5 + 0.5, 0.0, 1.0);
				vec3 lit = grey * mix(0.30, 0.95, high) + vec3(1.0, 0.93, 0.82) * sun_dir.w * 0.55 * shade * high;
				float took = 1.0 - exp(-d * stride * 5.0 / half_.y);
				got += lit * took * left;
				left *= 1.0 - took;
			}
			t += stride;
		}
		float a_ = 1.0 - left;
		ALBEDO = mix(got / max(a_, 0.001), sea_sky.rgb, 0.65 * smoothstep(600.0, 5000.0, length(VERTEX)));  // (the haze between)
		ALPHA = a_ * smoothstep(0.0, 1.0, (length(VERTEX) - 20.0) / 60.0);
	} else {
		float up = local.y / 70.0 + 0.5;
		float sheets = noise(vec2(round_it * 0.9 - TIME * 0.12, up * 1.5 + TIME * 0.35));
		float lines = noise(vec2(round_it * 9.0 + up * 5.0, up * 7.0 + TIME * 2.6));
		ALBEDO = grey * 0.52;
		ALPHA = smoothstep(0.0, 0.8, facing) * (0.16 + 0.26 * sheets + 0.12 * lines) * smoothstep(1.02, 0.8, up) * smoothstep(-0.02, 0.10, up);
	}
}
