// 安全區（縮圈）：圈外蓋一層半透明紫紅，圈的邊緣一條亮線。
// 貼在一張剛好蓋住場地地板的平面上（牆外不染），圓心就是平面的中心，半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float zone_radius = 10.0;
uniform vec4 outside_color : source_color = vec4(0.78, 0.1, 0.48, 0.4);
uniform vec4 edge_color : source_color = vec4(1.0, 0.6, 0.88, 0.95);
// 邊緣亮線的寬度（公尺）。
uniform float edge_width = 0.16;

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

void fragment() {
	float dist = length(flat_position);
	float soft = fwidth(dist) * 1.5;
	float outside = smoothstep(zone_radius - soft, zone_radius + soft, dist);
	float edge = 1.0 - smoothstep(edge_width * 0.5, edge_width * 0.5 + soft, abs(dist - zone_radius));
	ALBEDO = mix(outside_color.rgb, edge_color.rgb, edge);
	ALPHA = max(outside * outside_color.a, edge * edge_color.a);
}
