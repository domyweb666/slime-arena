// 水燈夜／木版畫／果凍玩具的史萊姆躲在草裡的半透明身體，只在半透明時換上。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, skip_vertex_transform;

#define SLIME_GHOST
#include "res://shaders/slime_dome_body.gdshaderinc"
