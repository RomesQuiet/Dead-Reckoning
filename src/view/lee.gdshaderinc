// The shelter of the land (src/view/lee.gd): x = wind on the water, y = swell, z = land close by. Two maps, one fading
// into the next; open sea outside them. The swell is told against the place where you are, whose waves the game sends.
global uniform sampler2D lee_tex : repeat_disable, filter_linear;
global uniform sampler2D lee_old : repeat_disable, filter_linear;
global uniform vec4 lee_area;  // corner x, z, 1 / size (0 = none), how far over to the new one
global uniform vec4 lee_was;
global uniform float lee_was_here;

vec3 lee_one(sampler2D map, vec4 area, vec2 xz) {
	if (area.z <= 0.0) {
		return vec3(1.0, 1.0, 0.0);
	}
	vec2 uv = (xz - area.xy) * area.z;
	vec2 e = min(uv, 1.0 - uv);
	return mix(vec3(1.0, 1.0, 0.0), textureLod(map, uv, 0.0).rgb, smoothstep(0.0, 0.06, min(e.x, e.y)));
}

vec3 lee_at(vec2 xz) {
	return mix(lee_one(lee_old, lee_was, xz), lee_one(lee_tex, lee_area, xz), lee_area.w);
}
