// The air (2026-12-26), one for everything that moves in it: grass, leaves, flags, sails, clothes, smoke of a field.
// Gusts are patches in the air that drift past WITH the wind (cloth.gd blow() keeps how far the air has come), so you see
// one arrive over a meadow, bend it, fill a sail and go on. Nothing here may multiply TIME by the wind: when the wind
// changes a little, such a wave jumps by hundreds of turns (that was the strange, even wobble of all cloth and grass).
global uniform vec2 wind;                 // blows to; length 0..1 (12 m/s)
global uniform vec4 air;                  // xy: metres the air has come (mod 384), z: the flutter clock (mod 256; runs faster in more wind)
global uniform sampler2D air_noise : repeat_enable, filter_linear;  // four smooth noises, some 6 bumps across

// How hard it blows at a place on the ground, against the mean (about 0.4 a lull .. 1.8 a gust).
float gust_at(vec2 p) {
	float big = textureLod(air_noise, (p - air.xy) / 96.0, 0.0).r;
	float small = textureLod(air_noise, (p - air.xy) / 24.0, 0.0).g;
	return clamp(1.0 + (big - 0.5) * 1.9 + (small - 0.5) * 0.9, 0.25, 2.0);
}

// -1..1: a ripple that runs along `s` (radians or so) with the flutter clock; `lane` = another ripple beside it.
float ripple(float s, float lane) {
	return textureLod(air_noise, vec2((s - air.z) / 16.0, lane), 0.0).b * 2.0 - 1.0;
}

// -1..1: a slow, uneven tremble of its own for whatever stands at `seed`.
float tremble(vec2 seed, float quick) {
	return textureLod(air_noise, vec2(air.z * quick / 16.0 + seed.x, seed.y), 0.0).a * 2.0 - 1.0;
}
