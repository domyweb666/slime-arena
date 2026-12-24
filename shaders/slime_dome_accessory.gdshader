// 新三個風格頭上的小芽、王冠：從設計稿截的圖，貼在跟身體的圖同一個平面、同一組「橫、上」方向的板子上，
// 所以翻滾、前傾、擠壓都跟身體的圖黏在一起。畫在身體前面（深度多往鏡頭靠一點）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://shaders/slime_dome.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	vec3 center;
	vec3 side_local;
	vec2 side;
	vec2 up;
	dome_axes(MODELVIEW_MATRIX, center, side_local, side, up);
	VERTEX = center + vec3(side * VERTEX.x + up * VERTEX.y, 0.0);
	POSITION = dome_clip(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, 0.5);
}

void fragment() {
	vec4 texel = texture(picture, UV);
	ALBEDO = texel.rgb;
	ALPHA = texel.a * opacity;
}
