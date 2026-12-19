// 安全區（縮圈）的線：圈的邊緣一條亮紅線（蓋住深紅與地板的交界）；已預告的下一圈畫一條白線。
// 貼在毒圈（zone.gdshader）上面一點點的另一張平面，半透明、邊緣柔化。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 下一圈；半徑小於 0 表示目前沒有預告，不畫。
uniform vec2 next_center = vec2(0.0);
uniform float next_radius = -1.0;
uniform vec4 edge_color : source_color = vec4(0.875, 0.243, 0.137, 1.0);
uniform vec4 next_edge_color : source_color = vec4(1.0, 1.0, 1.0, 0.9);
// 邊緣亮線、下一圈白線的寬度（公尺）。
uniform float edge_width = 0.16;
uniform float next_edge_width = 0.12;

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

float ring(float dist, float r, float width, float soft) {
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + soft, abs(dist - r));
}

void fragment() {
	float dist = length(flat_position - zone_center);
	float soft = fwidth(dist) * 1.5;
	float edge = ring(dist, zone_radius, edge_width, soft);
	vec3 color = edge_color.rgb;
	float alpha = edge * edge_color.a;

	if (next_radius > 0.0) {
		float next_dist = length(flat_position - next_center);
		float next_soft = fwidth(next_dist) * 1.5;
		float next_edge = ring(next_dist, next_radius, next_edge_width, next_soft);
		color = mix(color, next_edge_color.rgb, next_edge);
		alpha = max(alpha, next_edge * next_edge_color.a);
	}
	ALBEDO = color;
	ALPHA = alpha;
}
