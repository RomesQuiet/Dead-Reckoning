shader_type spatial;
render_mode depth_draw_opaque;
// Props and buildings (island_builder.gd `_material`; remade in the art pass, 2026-12-14): real CC0 PBR materials
// (surface_* arrays, layer order = tools/art_bake.gd SURFACE), mapped by each face's own direction in the world, so
// bricks lie level on a wall at any angle, roof tiles run along the slope with their rows level, floors read from above.
// Relief and roughness from the maps; grime at the foot of walls, streaks down them, weather on the tops, wet in rain.
// layer < 0 = a plain painted colour with a little grain.

uniform sampler2DArray albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray nrao_tex : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float layer = -1.0;
uniform float span = 2.0;  // metres one picture covers
uniform float squash = 1.0;  // the picture covers span / squash metres up: a wide photo baked square (bricks: 2)
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 1.0;  // 1 = multiply by tint; lower keeps more of the picture's own colour
uniform float roofing = 0.0;      // 1 = slopes use the roof mapping (rows level, down the slope)
uniform float lying = 0.0;        // 1 = a beam or plank lying down: the grain runs along it
uniform vec2 uv_unit = vec2(0.0); // not 0 = the mesh counts in tiles, and one of them covers this much of the picture (roofs)
uniform float gloss = 0.0;        // 1 = window glass: smooth, mirrors the sky
uniform float metal = 0.0;        // iron: door straps, hinges, handles

#include "res://src/view/prop.gdshaderinc"
