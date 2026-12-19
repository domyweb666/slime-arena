// 跳斬瞄準的拋物線弧線：一條面向鏡頭的細帶子，粗細用螢幕像素算（遠近都一樣粗）。
// 網格（AimIndicator 每幀重建）每個取樣點放兩個頂點，位置相同：
//   VERTEX = 弧線上那一點（世界座標，節點是 top_level 不動）、NORMAL = 往弧線前進的方向、
//   UV.x = -1／+1（往哪一側撐開）。
// 在這裡換到螢幕上，往前進方向的垂直方向撐開半個寬度。
// 中間 core_pixels_720 寬用 core_color，兩側各 edge_pixels_720 用 edge_color（描邊）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 core_color : source_color = vec4(0.9961, 0.9529, 0.7529, 1.0);
uniform vec4 edge_color : source_color = vec4(0.1333, 0.1098, 0.1020, 0.9);
// 720p 畫面下幾個螢幕像素（視窗變大照比例變粗，跟 outline_flat.gdshader 同一個算法）。
uniform float core_pixels_720 = 3.0;
uniform float edge_pixels_720 = 1.0;

varying float side;

void vertex() {
	vec4 here = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 ahead = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * 0.05, 1.0);
	vec2 half_size = VIEWPORT_SIZE * 0.5;
	vec2 screen_here = here.xy / here.w * half_size;
	vec2 screen_ahead = ahead.xy / ahead.w * half_size;
	vec2 along = screen_ahead - screen_here;
	// 弧線正對鏡頭（螢幕上前進方向長度 0）時隨便挑一個方向，免得除以 0。
	along = length(along) > 0.0001 ? normalize(along) : vec2(1.0, 0.0);
	vec2 across = vec2(-along.y, along.x);
	float scale = VIEWPORT_SIZE.y / 720.0;
	float half_width = (core_pixels_720 * 0.5 + edge_pixels_720) * scale;
	here.xy += across * UV.x * half_width / half_size * here.w;
	POSITION = here;
	side = UV.x;
}

void fragment() {
	float total = core_pixels_720 * 0.5 + edge_pixels_720;
	float core_edge = core_pixels_720 * 0.5 / total;
	float distance_out = abs(side);
	float soft = fwidth(distance_out);
	float core = 1.0 - smoothstep(core_edge - soft, core_edge + soft, distance_out);
	float outer = 1.0 - smoothstep(1.0 - soft, 1.0, distance_out);
	vec4 color = mix(edge_color, core_color, core);
	ALBEDO = color.rgb;
	ALPHA = color.a * outer;
}
