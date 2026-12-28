shader_type canvas_item;
render_mode blend_mix;
// The chart's ground (map rebuild, 2026-12-27): a tile of heights (red) and tree cover (green) painted like an
// engraved sea chart: tints by height, light from the north-west, contour lines, a crisp coast, shallows with
// depth lines. Everything is worked out per screen pixel, so it stays sharp at any zoom. See sim/chart_tiles.gd.

uniform vec3 sand : source_color = vec3(0.80, 0.73, 0.56);
uniform vec3 low : source_color = vec3(0.43, 0.52, 0.31);
uniform vec3 high : source_color = vec3(0.35, 0.44, 0.25);
uniform vec3 rock : source_color = vec3(0.54, 0.54, 0.50);
uniform vec3 top : source_color = vec3(0.54, 0.54, 0.50);
uniform vec3 woods : source_color = vec3(0.20, 0.30, 0.17);
uniform float peak = 100.0;
uniform float rock_above = 0.55;
uniform float top_above = 2.0;
uniform float shade_on = 1.0;
uniform float contour_on = 1.0;

varying vec2 local;  // metres from the island's middle

void vertex() {
	local = VERTEX;
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)),
		dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// 1 on the line where `v` crosses a multiple of `every`, about `width` screen pixels wide.
float lines(float v, float every, float width) {
	float w = max(fwidth(v), 0.0001);
	float d = abs(fract(v / every + 0.5) - 0.5) * every / w;
	// Lines packed closer than a few pixels would smear into a dark patch: fade them out.
	return (1.0 - smoothstep(width * 0.5, width * 0.5 + 1.0, d)) * smoothstep(3.0, 7.0, every / w);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 s = texture(TEXTURE, UV).rg;
	float h = s.r;
	float texel = max(length(fwidth(local)) / max(length(fwidth(UV / px)), 0.0001), 0.5);  // metres a sample
	float e = texture(TEXTURE, UV + vec2(px.x, 0.0)).r;
	float w = texture(TEXTURE, UV - vec2(px.x, 0.0)).r;
	float so = texture(TEXTURE, UV + vec2(0.0, px.y)).r;
	float no = texture(TEXTURE, UV - vec2(0.0, px.y)).r;
	vec2 slope = vec2(e - w, so - no) / (2.0 * texel);
	float steep = length(slope);
	// Light from the north-west; coarse tiles have their slopes smoothed away, so they are lit harder.
	float boost = 1.3 + clamp(log2(texel) * 0.35, 0.0, 2.0);
	vec3 n = normalize(vec3(-slope * boost, 1.0));
	float lit = dot(n, normalize(vec3(-0.55, -0.55, 0.63))) - 0.63;
	float fine = grain(local / 3.0);
	float broad = grain(local / 140.0) * 0.6 + grain(local / 41.0) * 0.4;

	float t = clamp(h / max(peak, 1.0), 0.0, 1.0);
	vec3 land = mix(low, high, clamp(t / max(rock_above, 0.05), 0.0, 1.0));
	land *= 0.9 + 0.2 * broad;
	land = mix(land, rock, smoothstep(rock_above - 0.06, rock_above + 0.06, t + (broad - 0.5) * 0.1));
	land = mix(land, rock, smoothstep(0.75, 1.15, steep));
	land = mix(land, top, smoothstep(top_above - 0.04, top_above + 0.04, t) * (1.0 - smoothstep(0.8, 1.1, steep)));
	land = mix(land, sand, 1.0 - smoothstep(1.4, 2.4, h + (broad - 0.5)));
	float trees = smoothstep(0.25, 0.65, s.g);
	// Crowns: darker, with a lit side toward the north-west.
	float crown = texture(TEXTURE, UV + px * 1.2).g - texture(TEXTURE, UV - px * 1.2).g;
	land = mix(land, woods * (0.85 + 0.35 * fine) * (1.0 + crown * 0.9), trees);
	land *= 1.0 + shade_on * clamp(lit, -0.55, 0.35) * 0.95;

	// Contours: every 20 m, every 100 m stronger (coarse zooms: only the strong ones).
	float near = 1.0 - smoothstep(6.0, 14.0, texel);
	float contour = max(lines(h, 20.0, 0.8) * 0.3 * near, lines(h, 100.0, 1.2) * 0.45);
	land = mix(land, vec3(0.24, 0.17, 0.08), contour * contour_on * step(3.0, h));

	// The sea: shallows turning to the deep, with a chart's depth lines.
	float deep = clamp(-h / 20.0, 0.0, 1.0);
	vec3 sea = mix(vec3(0.50, 0.70, 0.68), vec3(0.155, 0.31, 0.40), sqrt(deep));
	sea += (fine - 0.5) * 0.03;
	float depth_line = max(lines(h, 100.0, 1.0) * 0.0, max(1.0 - smoothstep(0.0, 1.5, abs(h + 3.0) / max(fwidth(h), 0.0001)), (1.0 - smoothstep(0.0, 1.5, abs(h + 9.0) / max(fwidth(h), 0.0001))) * 0.6));
	sea = mix(sea, vec3(0.80, 0.87, 0.80), depth_line * 0.35 * (1.0 - smoothstep(8.0, 30.0, texel)));
	float sea_alpha = 1.0 - smoothstep(9.0, 22.0, -h);

	float edge = max(fwidth(h), 0.0001);
	float above = smoothstep(-0.4 - edge * 0.7, -0.4 + edge * 0.7, h);
	vec3 colour = mix(sea, land, above);
	float alpha = mix(sea_alpha, 1.0, above);
	float coast = 1.0 - smoothstep(0.6, 1.8, abs(h + 0.4) / edge);
	colour = mix(colour, vec3(0.13, 0.09, 0.05), coast * 0.85);
	alpha = max(alpha, coast);
	COLOR = vec4(colour, alpha) * vec4(1.0, 1.0, 1.0, COLOR.a);
}
