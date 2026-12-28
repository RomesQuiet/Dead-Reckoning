shader_type sky;
render_mode use_half_res_pass;
// The sky: the colours of the hour from sky.gd, a sun disc with a soft glow, haze at the horizon, and clouds with depth
// (2026-12-25): a slab of air 1.2 km up is walked through in a few steps; round heaps stand where `clouds.png` (our own
// noise, tools/clouds.py) says, curls eat at their edges, and each step looks toward the sun to see how much cloud stands
// in its light (bright rims, grey bellies). Thin streaks lie higher up. As many as the weather says (`cover`).
// The clouds are drawn at half size and laid over the sky: soft things don't show it, and it costs a quarter.
// The reflection/ambient pass skips them (the light of the sky doesn't flicker). No TIME in here: sky.gd moves them
// (the global `clouds`), so a turning wind doesn't throw them across the sky and the mirrored sky isn't redrawn every frame.

uniform vec3 sky_top_color : source_color = vec3(0.25, 0.5, 0.85);
uniform vec3 sky_horizon_color : source_color = vec3(0.7, 0.85, 0.95);
uniform vec3 ground_horizon_color : source_color = vec3(0.7, 0.85, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.3, 0.35, 0.4);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform float night = 0.0;
uniform vec3 sky_far_color : source_color = vec3(0.7, 0.85, 0.95);  // the horizon with your back to the sun (mornings and evenings)
uniform vec3 bounce_color = vec3(0.1);  // the light the ground (or the sea) under you throws back up
uniform vec3 sun_to = vec3(0.0, 1.0, 0.0);  // toward the sun or the moon, and its light. (Not LIGHT0: a cloud over the sun
uniform vec3 sun_light = vec3(1.0);         // dims the lamp many times a second, and every time the mirrored sky was redrawn)
#include "res://src/view/clouds.gdshaderinc"
global uniform vec4 lightning;  // toward the last strike, w = how bright it is now
global uniform float rainbow;

const int STEPS = 12;
const float THICK = 0.62;   // how tall they may grow (in cloud heights)

vec4 heaps(vec3 d, vec2 pixel) {
	float cover = cloud_sun.z;
	vec2 moved = clouds.xy + clouds.zw;
	vec3 sun = sun_to;
	vec3 sun_col = sun_light * mix(1.0, 0.35, night);
	vec2 base = d.xz / (d.y + 0.05);  // (the earth curves away: the farthest are not endlessly far)
	float away = length(base);
	float thick = min(THICK, 1.7 / max(away, 0.01));  // toward the horizon you see them from the side: don't stride over them
	float lod = log2(1.0 + away * 0.55);
	vec2 to_sun = sun.xz / max(sun.y, 0.28);
	float toward = max(dot(d, sun), 0.0);
	float phase = 0.72 + 0.5 * pow(toward, 6.0) + 1.5 * pow(toward, 40.0);
	vec3 above = mix(sky_horizon_color, sky_top_color, 0.35) * mix(0.95, 0.75, cover);
	float jitter = 0.25 + 0.5 * fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	vec3 col = vec3(0.0);
	float open = 1.0;
	for (int i = 0; i < STEPS; i++) {
		float h = (float(i) + jitter) / float(STEPS);
		vec2 p = base * (1.0 + h * thick) + moved;
		float dens = cloud_at(p, h, lod);
		if (dens > 0.004) {
			float shade = cloud_at(p + to_sun * 0.07, h + 0.11, lod) * 0.9 + cloud_at(p + to_sun * 0.19, h + 0.30, lod + 0.7) * 1.3;
			float through = max(exp(-shade * 2.6), 0.42 * exp(-shade * 0.55));  // (light wanders about inside: never quite black)
			vec3 light = sun_col * through * phase * 0.80 * cloud_color + above * (0.32 + 0.4 * h);
			float a = 1.0 - exp(-dens * 9.0 / float(STEPS) * 1.35);
			col += light * a * open;
			open *= 1.0 - a;
			if (open < 0.03) {
				break;
			}
		}
	}
	float a = 1.0 - open;
	// far ones sink into the haze
	float haze = 1.0 - exp(-away * 0.085);
	col = mix(col, sky_horizon_color * a, haze * 0.85);
	// thin streaks, much higher
	vec2 hp = d.xz / (d.y + 0.14);
	float hl = log2(1.0 + away * 0.3);
	float high = textureLod(cloud_tex, hp * 0.05 + moved * 0.012, hl).a * 0.6 + textureLod(cloud_tex, hp * 0.17 + moved * 0.012, hl).a * 0.4;
	high *= 0.55 + 0.9 * textureLod(cloud_tex, hp * 0.031 + vec2(0.4, 0.1), 0.0).r;
	high = smoothstep(0.78, 1.3, high) * 0.5 * smoothstep(0.03, 0.35, d.y) * (1.0 - cover * 0.6);
	vec3 thin = (sun_col * 0.75 * phase + above * 0.6) * cloud_color;
	col += thin * high * open;
	open *= 1.0 - high;
	float rim = smoothstep(0.0, 0.05, d.y);
	return vec4(col, 1.0 - open) * rim;
}

void sky() {
	vec3 d = EYEDIR;
	if (AT_HALF_RES_PASS) {
		vec4 c = (AT_CUBEMAP_PASS || d.y <= 0.0) ? vec4(0.0) : heaps(d, FRAGCOORD.xy);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else {
		vec3 col;
		if (d.y >= 0.0) {
			// pale and thick at the horizon, deep blue overhead; with a low sun its colour lies on the sun's side
			float side = dot(normalize(d.xz + vec2(1e-5)), normalize(sun_to.xz + vec2(1e-5))) * 0.5 + 0.5;
			vec3 rim = mix(sky_far_color, sky_horizon_color, smoothstep(0.1, 0.95, side));
			col = mix(sky_top_color, rim, pow(1.0 - d.y, mix(5.0, 3.4, smoothstep(0.1, 0.45, sun_to.y))));
		} else if (AT_CUBEMAP_PASS) {
			col = mix(sky_far_color * 0.5 + bounce_color * 0.5, bounce_color, clamp(-d.y * 3.0, 0.0, 1.0));  // what lights things from below
		} else {
			col = mix(ground_horizon_color, ground_bottom_color, clamp(-d.y * 4.0, 0.0, 1.0));
		}
		float toward = max(dot(d, sun_to), 0.0);
		vec3 sun_col = sun_light;
		// glow round the sun, wide and warm when it stands low
		float low = 1.0 - smoothstep(0.1, 0.5, sun_to.y);
		col += sun_col * (pow(toward, 5.0) * mix(0.05, 0.16, low) + pow(toward, 48.0) * 0.32) * (1.0 - night * 0.8);
		if (AT_CUBEMAP_PASS) {
			col = mix(col, vec3(dot(col, vec3(0.33))), cloud_sun.z * 0.35 * step(0.0, d.y));  // (a clouded sky lights the land greyer)
		} else {
			vec4 c = HALF_RES_COLOR;
			col += sun_col * smoothstep(0.99988, 0.99993, toward) * 7.0 * (1.0 - night) * step(0.0, d.y);  // the disc
			// a rainbow stands 42 degrees from the point opposite the sun, red outside; a fainter one at 51, the other way round
			if (rainbow > 0.004 && d.y > -0.02) {
				float r = acos(clamp(dot(d, -sun_to), -1.0, 1.0));
				vec3 bow = vec3(0.0);
				for (int k = 0; k < 2; k++) {
					float x = k == 0 ? (r - 0.705) / 0.040 : (0.925 - r) / 0.055;
					vec3 band = clamp(1.0 - abs(vec3(x) - vec3(0.80, 0.50, 0.20)) * vec3(3.2, 3.0, 3.2), 0.0, 1.0);
					bow += band * (k == 0 ? 1.0 : 0.28);
				}
				float inside_ = smoothstep(0.71, 0.60, r) * 0.10;  // (the sky is paler inside it)
				col += (bow * 0.42 + inside_) * rainbow * smoothstep(-0.02, 0.10, d.y) * dot(sun_col, vec3(0.33));
			}
			float lit = lightning.w * (0.10 + 0.55 * pow(max(dot(d, lightning.xyz), 0.0), 3.0) + 1.5 * pow(max(dot(d, lightning.xyz), 0.0), 26.0));
			col = col * (1.0 - c.a) + c.rgb + vec3(0.62, 0.70, 0.95) * lit * (0.25 + 0.75 * c.a);
		}
		COLOR = col;
	}
}
