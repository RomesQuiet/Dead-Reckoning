shader_type spatial;
render_mode depth_draw_opaque;
// prop.gdshader for many materials at once: a floor of a house near you is one draw (src/view/far_house.gd, 2026-12-28).
// What prop.gdshader has as uniforms, every point says here: COLOR.rgb = its tint, COLOR.a = its row in `kinds`,
// CUSTOM0 = the middle of the piece it belonged to (the pictures are laid from there).

uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 kinds[384];  // three to a kind: layer, span, squash, tint_amount | roofing, lying, gloss, metal | uv_unit

varying flat vec4 tint;
varying flat vec4 made_a;
varying flat vec4 made_b;
varying flat vec2 uv_unit;

#define MANY
#define layer made_a.x
#define span made_a.y
#define squash made_a.z
#define tint_amount made_a.w
#define roofing made_b.x
#define lying made_b.y
#define gloss made_b.z
#define metal made_b.w

#include "res://src/view/prop.gdshaderinc"
