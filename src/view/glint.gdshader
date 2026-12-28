shader_type spatial; 
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec4 tint : source_color; instance uniform float life = 1.0;
void vertex() { float z = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz); MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]); VERTEX *= (0.7 + 0.12 * z); VERTEX.z += 0.25; }
void fragment() { vec2 p = (UV - 0.5) * 2.0; float a = life * 1.5708; p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p; float r = length(p); float star = 0.012 / (abs(p.x * p.y) * 6.0 + 0.012) * (1.0 - smoothstep(0.1, 1.0, r)) + exp(-r * r * 26.0); float k = sin(clamp(life, 0.0, 1.0) * PI); ALBEDO = tint.rgb * star * k * 3.0 * (1.0 - smoothstep(0.55, 0.95, r)); }
