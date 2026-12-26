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
// 橢圓場地：圈的橫、直半徑是半徑的幾倍（ArenaBounds.axes_of(1.0)，圓形是 1、1）。
uniform vec2 stretch = vec2(1.0);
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

// 離圈心多遠，換算成「半徑 r 的圓」上的距離：在圈邊剛好是 r，離圈邊幾公尺就差幾，橢圓的線才會一樣粗。
float oval_distance(vec2 offset, float r) {
	vec2 squashed = offset / stretch;
	float len = max(length(squashed), 0.0001);
	return r + (len - r) * len / max(length(squashed / stretch), 0.0001);
}

void fragment() {
	vec2 offset = flat_position - zone_center;
	float dist = oval_distance(offset, zone_radius);
	float soft = fwidth(dist) * 1.5;
	float edge = ring(dist, zone_radius, edge_width, soft);
	float glow = exp((dist - zone_radius) / 0.26) * (1.0 - edge) * step(dist, zone_radius);
	vec3 color = edge_color.rgb * (edge + glow * 0.45);
	float alpha = clamp(edge + glow * 0.35, 0.0, 1.0) * edge_color.a;

	if (next_radius > 0.0) {
		vec2 next_offset = flat_position - next_center;
		float next_dist = oval_distance(next_offset, next_radius);
		// 白線切成一段一段慢慢轉，跟「現在的圈」分得出來。
		float turn = atan(next_offset.y / stretch.y, next_offset.x / stretch.x) / TAU * round(next_radius * 5.0) + TIME * 0.35;
		float dash = smoothstep(0.30, 0.36, abs(fract(turn) - 0.5) + 0.12);
		float next_edge = ring(next_dist, next_radius, next_edge_width, fwidth(next_dist) * 1.5) * dash;
		float next_glow = exp(-abs(next_dist - next_radius) / 0.16) * mix(0.4, 1.0, dash);
		color = mix(color, next_edge_color.rgb, next_edge * next_edge_color.a) + next_edge_color.rgb * next_glow * 0.28;
		alpha = max(alpha, next_edge * next_edge_color.a);
	}
	ALBEDO = color;
	ALPHA = alpha;
}
