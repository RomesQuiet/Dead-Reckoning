shader_type spatial;
// A river as a LIQUID (developer, 2026-12-12: "water should be a liquid, not a texture"). The surface is real geometry:
// travelling waves run DOWNSTREAM at the water's own speed and stand up into rapids where the bed is steep; the colour
// comes from how deep the water is over what is under it (seen through, bent by the ripples); foam gathers on the banks
// and on the rapids. UV.x = 0..1 across, UV.y = metres along the course, COLOR.r = speed / 6 (terrain.gd flow_at).
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.03, 0.25, 0.34, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.22, 0.58, 0.52, 1.0);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.98);
uniform vec3 sky_color : source_color = vec3(0.62, 0.78, 0.93);
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
global uniform sampler2D ripple_tex;  // the simulated water near you (water_sim.gd): swimmers, splashes, rain, churn under falls
global uniform vec4 ripple_area;
global uniform vec2 ripple_center;
global uniform float rain;

varying float speed;
varying float across;
varying float lift;
varying vec3 wpos;

int wrap_cell(int c, int n) { return c - n * int(floor(float(c) / float(n))); }
vec4 rip_cell(ivec2 c) { int n = int(ripple_area.y); return texelFetch(ripple_tex, ivec2(wrap_cell(c.x, n), wrap_cell(c.y, n)), 0); }
float rip_fade(vec2 xz) {
	if (ripple_area.z < 0.5) { return 0.0; }
	vec2 d = abs(xz - ripple_center) / (ripple_area.x * ripple_area.y * 0.5);
	return 1.0 - smoothstep(0.78, 0.94, max(d.x, d.y));
}
vec4 ripv(vec2 xz) {
	vec2 g = xz / ripple_area.x - 0.5;
	vec2 fl = floor(g);
	ivec2 i = ivec2(fl);
	vec2 f = g - fl;
	return mix(mix(rip_cell(i), rip_cell(i + ivec2(1, 0)), f.x), mix(rip_cell(i + ivec2(0, 1)), rip_cell(i + ivec2(1, 1)), f.x), f.y);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// height of the surface at (u across -1..1, s along in metres, v speed): waves that travel with the flow
float surf(float u, float s, float v, float t) {
	float rough = 0.025 + 0.11 * clamp(v / 3.5, 0.0, 1.0);
	float mid = 1.0 - 0.5 * u * u;  // the middle runs fastest and heaps up
	float h = sin(s * 0.75 - t * v * 1.5 + u * 3.0) * 0.6 + sin(s * 1.9 - t * v * 2.4 - u * 5.0) * 0.3 + sin(s * 3.6 - t * v * 3.4 + u * 9.0) * 0.1;
	return h * rough * mid;
}

void vertex() {
	speed = COLOR.r * 6.0;
	across = UV.x * 2.0 - 1.0;
	float h = surf(across, UV.y, speed, TIME);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float rf = rip_fade(w.xz);
	float r = rf > 0.0 ? ripv(w.xz).r * rf : 0.0;
	VERTEX.y += h + r;
	lift = h;
	wpos = w;
}

void fragment() {
	float v = max(speed, 0.25);
	float e = 0.15;
	float s0 = UV.y;
	float h0 = surf(across, s0, v, TIME);
	float dhs = (surf(across, s0 + e, v, TIME) - h0) / e;
	float dhu = (surf(across + 0.05, s0, v, TIME) - h0) / (0.05 * 0.5);
	// fine ripples drifting with the flow: sampled in a frame that moves downstream
	vec2 q = vec2(UV.x * 18.0, s0 * 1.3 - TIME * v * 1.1);
	vec2 rip = vec2(noise(q + vec2(0.0, 0.2)) - noise(q - vec2(0.0, 0.2)), noise(q + vec2(0.2, 0.0)) - noise(q - vec2(0.2, 0.0)));
	vec3 n = normalize(vec3(-dhu * 0.5 - rip.x * 0.25, 1.0, -dhs - rip.y * 0.25 * (0.4 + v * 0.3)));
	float rf = rip_fade(wpos.xz);
	float churn = 0.0;
	if (rf > 0.0) {  // (in world axes: the mesh's own slope above is along/across the course, close enough to add)
		vec4 here = ripv(wpos.xz);  // (height, slope x, slope z, foam)
		n = normalize(n + vec3(-here.g, 0.0, -here.b) * 1.6 * rf);
		churn = here.a * rf;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float d = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 below = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float depth = max(VERTEX.z - below.z / below.w, 0.0);
	depth = mix(depth, min(depth, 1.2), smoothstep(150.0, 450.0, -VERTEX.z));  // (2026-12-16) far off the ray behind a steep river runs long: it drew a dark slab on hillsides

	vec4 c = mix(shallow_color, deep_color, 1.0 - exp(-depth * 0.9));
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	c.rgb *= 1.0 - fresnel * 0.8;  // (the sky and the banks are mirrored by the engine: SPECULAR below)
	vec2 bend = n.xz * 0.05 * clamp(depth * 0.8, 0.0, 1.0);
	vec3 under = textureLod(screen_tex, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999)), 0.0).rgb;
	float clear = exp(-depth * 1.1) * 0.8;  // shallow: you see the bed
	vec3 seen = c.rgb * (1.0 - clear);  // (the bed is lit already: it goes out as it is, below)

	// foam: on the banks where it is shallow, along the heaped crests of the rapids, and in streaks that run with the flow
	float lace = noise(q * vec2(0.6, 0.6) + 7.0) * 0.6 + noise(q * vec2(1.7, 1.2)) * 0.4;
	float bank = (1.0 - smoothstep(0.0, 0.25, depth)) * smoothstep(0.35, 0.65, lace + 0.2 * sin(depth * 14.0 - TIME * 2.0));
	float rapid = smoothstep(1.6, 3.2, speed) * smoothstep(0.02, 0.12, lift) * smoothstep(0.42, 0.7, lace);
	float edge_foam = smoothstep(0.82, 1.0, abs(across)) * smoothstep(0.45, 0.7, lace) * 0.8;
	float foam = clamp(max(max(bank, smoothstep(0.08, 0.6, churn) * smoothstep(0.25, 0.55, lace + churn * 0.3)), max(rapid, edge_foam)), 0.0, 1.0);

	// (2026-12-16) water on a steep bed is a white cascade, never a dark sheet: from the valley a mountain stream drawn as
	// deep water read as a dark slab on the hillside (the tilt of this piece of surface, from its own geometry)
	vec3 gn = normalize(mat3(INV_VIEW_MATRIX) * cross(dFdy(VERTEX), dFdx(VERTEX)));
	float cascade = smoothstep(0.03, 0.12, 1.0 - abs(gn.y));
	foam = max(foam, cascade * (0.55 + 0.45 * smoothstep(0.3, 0.7, lace)));
	seen *= 1.0 - cascade * 0.6;
	vec3 through = under * vec3(0.82, 0.97, 0.94) * mix(clear, 1.0, cascade * 0.6) * (1.0 - fresnel * 0.8) * (1.0 - foam);
	ALBEDO = mix(seen, foam_color, foam);
	EMISSION = through;
	ALPHA = clamp(smoothstep(0.0, 0.08, depth) + foam, 0.0, 1.0);  // it thins to nothing where the bed comes up to the surface  // it thins to nothing where the bed comes up to the surface
	ROUGHNESS = mix(0.08, 0.85, foam);
	SPECULAR = 0.5 * (1.0 - foam);
}
