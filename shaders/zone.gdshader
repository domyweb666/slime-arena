// 安全區（縮圈）的毒圈：圈外一層分成幾階、慢慢飄的毒霧，看得到底下的地面（多米 2026-12-26：原本的純色深紅跟畫風不合；
// 圈外現在是慢慢扣血，人會在裡面走，警示與地形要看得到）。
// 貼在一張剛好蓋住場地地板的平面上（牆外不蓋）；地上的標記畫在它上面。圈內不畫。
// 圈邊不描線（多米 2026-12-27：亮亮的一圈很醜）：霧從圈邊往外漸漸變濃，邊界靠霧自己的邊看。
// 下一圈的白線在 zone_lines.gdshader。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/ground_paint.gdshaderinc"

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 橢圓場地：圈的橫、直半徑是 zone_radius 的幾倍（ArenaBounds.axes_of(1.0)，圓形是 1、1）。
uniform vec2 stretch = vec2(1.0);
uniform vec3 outside_color : source_color = vec3(0.29, 0.13, 0.30);
uniform float thickness = 0.74;

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

void fragment() {
	vec2 squashed = (flat_position - zone_center) / stretch;
	float len = length(squashed);
	if (len < zone_radius) {
		discard;
	}
	// 離圈邊幾公尺（橢圓場地也換算成公尺，柔邊才會一圈一樣寬）。
	float beyond = (len - zone_radius) * len / max(length(squashed / stretch), 0.0001);
	// 兩層往不同方向飄的雲，疊起來分成四階。
	vec2 bend = vec2(paint_noise(flat_position * 0.5 + TIME * 0.10), paint_noise(flat_position * 0.5 - TIME * 0.08 + 7.0));
	float cloud = paint_noise(flat_position * 0.75 + bend * 1.6 + vec2(TIME * 0.16, TIME * 0.05)) * 0.62
		+ paint_noise(flat_position * 1.9 - vec2(TIME * 0.12, TIME * 0.20) + bend) * 0.38;
	float tier = floor(clamp((cloud - 0.22) / 0.56, 0.0, 0.999) * 4.0) / 3.0;
	ALBEDO = outside_color * mix(0.50, 1.55, tier);
	// 圈邊柔邊：往外 0.3～0.6 公尺（跟著雲參差）從透明淡到全濃。不能再寬：畫的要跟扣血的判定對得上。
	ALPHA = (thickness + 0.10 * (1.0 - tier)) * smoothstep(0.0, mix(0.3, 0.6, cloud), beyond);
}
