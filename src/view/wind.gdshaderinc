// Wind for plants, shared by leaves.gdshader and bark.gdshader. The gusts of air.gdshaderinc bend the whole plant from its
// foot (more the higher a vertex is) and it swings back on its own slow beat; branches follow a little later (vertex
// colour R = how far out on the branches, G = phase), and leaves flutter (B = 1 on leaves) only as hard as it blows.
#include "res://src/view/air.gdshaderinc"

vec3 wind_offset(vec3 root, vec3 local, vec4 col, float height_scale) {
	float force = clamp(length(wind), 0.0, 1.2);
	vec2 dir = force > 0.001 ? wind / max(length(wind), 0.001) : vec2(1.0, 0.0);
	vec2 seed = fract(root.xz * vec2(0.0137, 0.0191));
	float g = gust_at(root.xz + local.xz);
	float push = force * force * g + force * 0.12;       // the wind's pressure
	float h = max(local.y, 0.0) / max(height_scale, 0.5);
	float bend = h * h;
	vec3 along = vec3(dir.x, 0.0, dir.y);
	vec3 across = vec3(-dir.y, 0.0, dir.x);
	// the whole plant leans, and swings round that lean
	float swing = tremble(seed, 0.35);
	vec3 off = (along * (0.10 * push + 0.035 * force * swing) + across * 0.03 * force * tremble(seed + 0.37, 0.3)) * bend * height_scale * 0.5;
	// branches
	float b = col.r;
	vec2 bs = seed + vec2(col.g, col.g * 0.61);
	off += (along * (0.20 * push + 0.16 * force * tremble(bs, 0.7)) + vec3(0.0, 0.11 * force * tremble(bs + 0.5, 0.8) - 0.05 * push, 0.0)) * b;
	// leaves
	float l = col.b;
	vec2 ls = bs + local.xz * 0.21 + local.y * 0.13;
	off += vec3(tremble(ls, 2.6), tremble(ls + 0.3, 3.1), tremble(ls + 0.7, 2.3)) * l * 0.075 * push;
	return off;
}
