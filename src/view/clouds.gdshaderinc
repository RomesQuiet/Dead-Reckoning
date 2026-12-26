// Where the clouds are (2026-12-26): one answer for the sky that draws them (sky.gdshader) and for the land and sea that lie
// in their shade. They stand in the WORLD, 1.2 km up: you sail out from under one, and its shadow crosses the hills at the
// pace of the wind. sky.gd works out the same sum for the place where you are and dims the sun there; far places are drawn
// lighter or darker than that.
global uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
global uniform vec4 clouds;      // xy: how far they have drifted, zw: where you are (all in cloud heights of 1.2 km)
global uniform vec4 cloud_sun;   // xy: how the sun's rays lean (cloud heights sideways), z: how much of the sky they fill, w: how much light gets through where you are

const float CLOUD_UP = 1200.0;
const float CLOUD_DARK = 0.30;   // what is left of the sun under a thick one (sky.gd: the same number)

// How much cloud there is at p (in cloud heights), h = 0 the flat bottom .. 1 the highest tops.
float cloud_at(vec2 p, float h, float lod) {
	float cover = cloud_sun.z;
	vec4 wide = textureLod(cloud_tex, p * 0.055, max(lod - 3.0, 0.0));
	float closed = smoothstep(0.62, 0.9, cover);  // overcast: one grey sheet
	float here = clamp((wide.r - (1.0 - cover)) * 2.4 + 0.14 + closed * 0.5, 0.0, 1.0);  // are there clouds in this part of the sky, and how big
	if (here <= 0.0) {
		return 0.0;
	}
	float heap = textureLod(cloud_tex, p * 0.19 + vec2(0.31, 0.77), max(lod - 1.0, 0.0)).g;
	float tall = 0.3 + 0.7 * here;
	float shape = smoothstep(0.0, 0.07, h) * (1.0 - smoothstep(tall * 0.35, tall, h));
	float body = (heap + closed * 0.2 - (1.0 - here) * 0.76) * shape * 2.1;
	if (body <= 0.0) {
		return 0.0;
	}
	float curl = textureLod(cloud_tex, p * 0.62 + vec2(h * 0.21, h * 0.13), lod).b;
	return clamp(body - (1.0 - curl) * mix(0.75, 0.45, here), 0.0, 1.0);
}

// How bright the sun lies on a place of the world, against where you are (1 near you: there the sun itself is dimmed).
float cloud_shade(vec2 xz, float dist) {
	float far_ = smoothstep(30.0, 160.0, dist);
	if (far_ <= 0.0 || cloud_sun.z > 0.88) {
		return 1.0;
	}
	float through = mix(CLOUD_DARK, 1.0, exp(-cloud_at(xz / CLOUD_UP + cloud_sun.xy + clouds.xy, 0.2, 2.5) * 5.0));
	return mix(1.0, clamp((through + 0.25) / (cloud_sun.w + 0.25), 0.45, 1.9), far_);  // (+ 0.25: the light of the sky, which no single cloud takes away)
}
