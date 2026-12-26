// 安全區（縮圈）的線：圈的邊緣一道翻動的霧浪（亮的一條、外側深色描邊），已預告的下一圈是白粉畫的虛線。都不發光。
// 貼在毒圈（zone.gdshader）上面一點點的另一張平面。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/ground_paint.gdshaderinc"

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 下一圈；半徑小於 0 表示目前沒有預告，不畫。
uniform vec2 next_center = vec2(0.0);
uniform float next_radius = -1.0;
// 橢圓場地：圈的橫、直半徑是半徑的幾倍（ArenaBounds.axes_of(1.0)，圓形是 1、1）。
uniform vec2 stretch = vec2(1.0);
uniform vec4 edge_color : source_color = vec4(0.72, 0.36, 0.66, 1.0);
uniform vec4 next_edge_color : source_color = vec4(0.93, 0.88, 0.74, 0.92);
// 霧浪、下一圈虛線的寬度（公尺）。
uniform float edge_width = 0.20;
uniform float next_edge_width = 0.15;

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

// 離圈心多遠，換算成「半徑 r 的圓」上的距離：在圈邊剛好是 r，離圈邊幾公尺就差幾，橢圓的線才會一樣粗。
float oval_distance(vec2 offset, float r) {
	vec2 squashed = offset / stretch;
	float len = max(length(squashed), 0.0001);
	return r + (len - r) * len / max(length(squashed / stretch), 0.0001);
}

void fragment() {
	// 正的是圈外。內側的描邊剛好在圈邊，外側是參差的浪。
	float beyond = oval_distance(flat_position - zone_center, zone_radius) - zone_radius;
	float wave = edge_width * mix(0.5, 2.0, paint_noise(flat_position * 2.2 + vec2(TIME * 0.5, -TIME * 0.4)));
	float ink = step(-0.07, beyond) * step(beyond, wave + 0.08);
	float foam = step(0.0, beyond) * step(beyond, wave);
	vec3 color = mix(edge_color.rgb * 0.22, edge_color.rgb * mix(0.78, 1.0, step(beyond, wave * 0.5)), foam);
	float alpha = max(foam, ink * 0.75) * edge_color.a;

	if (next_radius > 0.0) {
		vec2 next_offset = flat_position - next_center;
		float off = abs(oval_distance(next_offset, next_radius) - next_radius);
		// 白線切成一段一段慢慢轉，跟「現在的圈」分得出來。
		float turn = atan(next_offset.y / stretch.y, next_offset.x / stretch.x) / TAU * round(next_radius * 4.0) + TIME * 0.25;
		float cut = abs(fract(turn) - 0.5);
		float half_width = next_edge_width * 0.5 * mix(0.75, 1.25, paint_noise(flat_position * 5.0));
		float chalk = step(off, half_width) * step(cut, 0.28);
		float shade = step(off, half_width + 0.05) * step(cut, 0.32) * 0.5;
		color = mix(color, next_edge_color.rgb * 0.18, shade * (1.0 - chalk));
		color = mix(color, next_edge_color.rgb, chalk);
		alpha = max(alpha, max(shade, chalk * next_edge_color.a * mix(0.8, 1.0, step(0.35, paint_noise(flat_position * 9.0)))));
	}
	ALBEDO = color;
	ALPHA = alpha;
}
