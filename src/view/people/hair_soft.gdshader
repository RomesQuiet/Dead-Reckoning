shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
// The thin edges of the strands, over hair.gdshader, near you only: see hair.gdshaderinc.
#define SOFT
#include "res://src/view/people/hair.gdshaderinc"
