// 安全區（縮圈）的線：圈的邊緣一條亮紅線，往圈內透一點光（蓋住深紅與地板的交界），圈外保持純色；已預告的下一圈畫一條白線。
// 貼在毒圈（zone.gdshader）上面一點點的另一張平面。顏色是預乘的：光相加，線底下壓暗一點，在草皮上也看得清楚。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 下一圈；半徑小於 0 表示目前沒有預告，不畫。
uniform vec2 next_center = vec2(0.0);
uniform float next_radius = -1.0;
uniform vec4 edge_color : source_color = vec4(0.875, 0.243, 0.137, 1.0);
uniform vec4 next_edge_color : source_color = vec4(1.0, 0.97, 0.86, 0.9);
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
	vec2 offset = flat_position - zone_center;
	float dist = length(offset);
	float soft = fwidth(dist) * 1.5;
	float edge = ring(dist, zone_radius, edge_width, soft);
	float glow = exp((dist - zone_radius) / 0.26) * (1.0 - edge) * step(dist, zone_radius);
	vec3 color = edge_color.rgb * (edge + glow * 0.45);
	float alpha = clamp(edge + glow * 0.35, 0.0, 1.0) * edge_color.a;

	if (next_radius > 0.0) {
		vec2 next_offset = flat_position - next_center;
		float next_dist = length(next_offset);
		// 白線切成一段一段慢慢轉，跟「現在的圈」分得出來。
		float turn = atan(next_offset.y, next_offset.x) / TAU * round(next_radius * 5.0) + TIME * 0.35;
		float dash = smoothstep(0.30, 0.36, abs(fract(turn) - 0.5) + 0.12);
		float next_edge = ring(next_dist, next_radius, next_edge_width, fwidth(next_dist) * 1.5) * dash;
		float next_glow = exp(-abs(next_dist - next_radius) / 0.16) * mix(0.4, 1.0, dash);
		color = mix(color, next_edge_color.rgb, next_edge * next_edge_color.a) + next_edge_color.rgb * next_glow * 0.28;
		alpha = max(alpha, next_edge * next_edge_color.a);
	}
	ALBEDO = color;
	ALPHA = alpha;
}
