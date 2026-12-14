// Wind for plants (art pass, 2026-12-14), shared by leaves.gdshader and bark.gdshader. The world's wind (global
// `wind`, the same the sails and flags get) bends the whole plant from its foot (more the higher a vertex is), gusts roll
// across the land in waves, branches swing on their own beat (vertex colour R = how far out on the branches, G = phase),
// and leaves flutter fast (B = 1 on leaves).
global uniform vec2 wind;

vec3 wind_offset(vec3 root, vec3 local, vec4 col, float height_scale) {
	float force = clamp(length(wind), 0.0, 1.2);
	vec2 dir = force > 0.001 ? wind / max(length(wind), 0.001) : vec2(1.0, 0.0);
	float phase = root.x * 0.13 + root.z * 0.17;
	float gust = 0.55 + 0.45 * sin(TIME * 0.7 - dot(root.xz, dir) * 0.045) * sin(TIME * 0.31 + phase * 0.5);
	float h = max(local.y, 0.0) / max(height_scale, 0.5);
	float bend = h * h;
	// the whole plant leans and sways
	float sway = (0.02 + 0.07 * force) * gust * sin(TIME * (0.9 + 0.5 * force) + phase) + 0.06 * force * gust;
	vec3 off = vec3(dir.x, 0.0, dir.y) * sway * bend * height_scale * 0.35;
	// branches
	float b = col.r;
	float bp = col.g * 6.2831;
	off += vec3(dir.x, 0.35, dir.y) * b * (0.05 + 0.18 * force) * gust * sin(TIME * (1.7 + force) + bp + phase);
	off.y -= b * 0.04 * force * gust;
	// leaves
	float l = col.b;
	off += vec3(sin(TIME * 7.3 + bp * 3.0 + local.x * 3.1), sin(TIME * 8.9 + bp * 5.0 + local.z * 2.7), cos(TIME * 6.1 + bp * 2.0)) * l * (0.012 + 0.05 * force) * (0.5 + gust);
	return off;
}
