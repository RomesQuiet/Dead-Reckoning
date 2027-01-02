shader_type spatial;
render_mode cull_disabled;
// Grass near you, blade by blade (src/view/grass_view.gd, 2026-12-26; before, crossed photographs right up to your boots).
// One mesh holds a handful of plain strips; here every strip becomes a blade of its own: where it stands in the clump, how
// long, how wide, which way it leans and how far it has bent under its own weight all come from the place it grows, so no
// two clumps in the world are alike. A blade is a curve that keeps its length: the wind, and your feet, only bend it more.
// UV.x: which blade + (0..1 across it). UV.y: 0 root .. 1 tip. Instance colour: the land's own green; alpha: turf or long grass.

#include "res://src/view/air.gdshaderinc"
global uniform float wetness;
global uniform vec4 feet;
uniform float fade_from = 20.0;
uniform float fade_end = 26.0;
const vec3 SOIL = vec3(0.120, 0.094, 0.052);  // as grass.gdshader
const float SOIL_TINT = 0.6;

varying vec3 land;
varying vec3 look;    // height on the blade, dryness, own shade
varying float across;

vec3 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 own = fract(root.xz * 0.0625) * 173.0;           // (the same clump always, whatever the camera does)
	float id = floor(UV.x);
	across = fract(UV.x) * 2.0 - 1.0;
	float t = UV.y;
	vec3 r = dice(own + id * 7.31), q = dice(own.yx * 1.7 + id * 3.17 + 9.0), z = dice(own + 31.0);
	float long_ = COLOR.a;                                 // 0 short turf .. 1 long wispy grass
	float a = r.x * 6.2832, out_ = sqrt(r.y);
	vec2 stand = vec2(cos(a), sin(a)) * out_ * 0.34;
	vec2 place = root.xz + stand;
	float gone = smoothstep(fade_from, fade_end, distance(place, CAMERA_POSITION_WORLD.xz) + (r.z - 0.5) * 5.0);
	float tall = mix(0.21, 0.46, long_) * (0.50 + 0.85 * q.x * q.x + 0.25 * z.x) * length(MODEL_MATRIX[1].xyz) * (1.15 - 0.45 * out_) * (1.0 - gone);
	tall *= 1.0 + 1.1 * step(0.965, q.z) * smoothstep(0.4, 0.8, long_);           // here and there a stalk gone to seed
	float wide = mix(0.0050, 0.0042, long_) * (0.7 + 0.7 * r.z);
	// it leans outward from its clump, and hangs over under its own weight
	float la = a + (q.y - 0.5) * 2.6;
	vec2 bend = vec2(cos(la), sin(la)) * (0.12 + 1.15 * q.z * q.z + 0.45 * out_) * mix(0.8, 1.0, long_);
	// the wind bends it over (a long blade more), and it shivers
	float mean = clamp(length(wind), 0.0, 1.2);
	vec2 dir = mean > 0.001 ? wind / max(length(wind), 0.001) : vec2(1.0, 0.0);
	float g = gust_at(place);
	float press = mean * mean * g + 0.10 * mean;
	float soft = 0.55 + 3.2 * tall;
	vec2 seed = r.xy + place * 0.031;
	bend += dir * press * 1.25 * soft + vec2(tremble(seed, 0.8), tremble(seed + 0.5, 0.9)) * (0.02 + 0.42 * press) * soft;
	// feet part it
	vec3 f = vec3(place.x - feet.x, root.y - feet.y, place.y - feet.z);
	float under = (1.0 - smoothstep(0.12, feet.w, length(f.xz))) * step(abs(f.y), 1.2);
	bend = mix(bend, normalize(f.xz + 0.001) * 1.45, under);
	float th = min(length(bend), 1.9);
	vec2 way = bend / max(length(bend), 1e-4);
	float s = th * t;
	float k = tall / max(th, 0.02);
	float along = k * (1.0 - cos(s)), up = k * sin(s);
	// across the blade: square to the way it bends, turned a little to you when it would be seen edge-on
	vec2 to_eye = normalize(CAMERA_POSITION_WORLD.xz - place + 0.001);
	vec2 sd = normalize(vec2(-way.y, way.x) + vec2(cos(r.z * 6.28), sin(r.z * 6.28)) * 0.5);
	vec2 face = vec2(-to_eye.y, to_eye.x) * (dot(vec2(-to_eye.y, to_eye.x), sd) < 0.0 ? -1.0 : 1.0);
	sd = normalize(mix(sd, face, 0.45));
	float far_ = length(CAMERA_POSITION_WORLD - root);
	float w = max(wide, far_ * 0.00080) * (1.0 - t * t * 0.96);  // (never thinner than a pixel or so: it would only flicker)
	vec3 p = vec3(stand.x + way.x * along + sd.x * across * w, up, stand.y + way.y * along + sd.y * across * w);
	VERTEX = inverse(mat3(MODEL_MATRIX)) * p;
	vec3 tan_ = vec3(way.x * sin(s), cos(s), way.y * sin(s));
	vec3 n = normalize(cross(vec3(sd.x, 0.0, sd.y), tan_));
	n *= n.y < 0.0 ? -1.0 : 1.0;
	n = normalize(n + vec3(sd.x, 0.0, sd.y) * across * 0.55);
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * mix(n, vec3(0.0, 1.0, 0.0), 0.45 + 0.4 * smoothstep(4.0, 20.0, far_)));
	land = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	look = vec3(t, step(0.90, q.y) * (0.5 + 0.5 * r.z) + 0.25 * r.x * z.y, 0.80 + 0.42 * r.y);
}

void fragment() {
	vec3 lum = vec3(0.2126, 0.7152, 0.0722);
	float ll = dot(land, lum);
	float pl = dot(SOIL, lum) * clamp(ll * 4.9, 0.5, 2.2);
	vec3 hue = land / max(ll, 0.02) * pl;
	hue.b = min(hue.b, max(hue.r, hue.g));
	vec3 ground = mix(SOIL * (pl / dot(SOIL, lum)), hue, SOIL_TINT);
	float t = look.x;
	vec3 green = mix(hue * vec3(0.92, 1.0, 0.72), hue * vec3(1.32, 1.18, 0.80), t);      // yellower and lighter toward the tip
	vec3 straw = vec3(1.0, 0.80, 0.46) * pl * 1.7;
	vec3 c = mix(green, straw, clamp(look.y + 0.35 * smoothstep(0.75, 1.0, t) * look.z * 0.5, 0.0, 0.9));
	c *= look.z * (1.0 - 0.14 * (1.0 - abs(across)));       // the vein down the middle
	c = mix(ground * 0.55, c * 1.12, smoothstep(0.0, 0.55, t));
	c *= mix(1.0, 0.7, wetness);
	ALBEDO = clamp(c, 0.0, 0.9);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.35));
	BACKLIGHT = c * vec3(1.05, 1.05, 0.5) * 1.35 * t;
	ROUGHNESS = mix(0.55, 0.25, wetness);
	SPECULAR = 0.16 * t;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.6, t));
	AO_LIGHT_AFFECT = 0.35;
}
