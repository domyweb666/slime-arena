shader_type spatial;
// 地上的記號：落點圈、瞄準圈、炸彈預告、道具腳下的圈、震波（GroundRing 都用這支）。
// 畫法是刷在地上的顏料：外緣一條粗細不均的色線、線內外各一道深色描邊、裡面兩階填色，不發光。
// 色線的外側剛好在半徑上，邊界看得準。
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/ground_paint.gdshaderinc"

uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.15);
// 線寬占半徑的比例；0 = 沒有線（純填色的影子、紅片）。
uniform float ring_width : hint_range(0.0, 1.0) = 0.08;
// 填色從圓心蓋到半徑的幾成（預告圈用它表示快到了）。
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
// 大於 0 時外圈變虛線，數字是虛線段數。
uniform float dash_count = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

// 平面放大一點，外側的描邊才有地方畫。
const float GROW = 1.10;

varying vec3 at;

void vertex() {
	VERTEX.xz *= GROW;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * GROW;
	float d = length(p);
	float around = atan(p.y, p.x);
	float soft = fwidth(d);
	float has_line = step(0.0001, ring_width);
	float grain = paint_noise(at.xz * 3.2);
	// 內側刷得參差，外側保持準。
	float wide = max(ring_width * mix(0.75, 1.30, paint_noise(p * 7.0 + 3.0)), soft * 1.5);
	float ink = max(ring_width * 0.45, soft);

	float dash = 1.0;
	if (dash_count > 0.5) {
		dash = smoothstep(0.42, 0.46, abs(fract(around / TAU * dash_count + 0.5) - 0.5) + 0.22);
	}
	float line = smoothstep(1.0 - wide - soft, 1.0 - wide, d) * (1.0 - smoothstep(1.0 - soft, 1.0, d)) * dash * has_line;
	float edge = smoothstep(1.0 - wide - ink - soft, 1.0 - wide - ink, d) * (1.0 - smoothstep(1.0 + ink - soft, 1.0 + ink, d)) * dash * has_line;

	// 填色：靠邊濃、中間淡，交界參差；沒填滿時前緣深一點。
	float fill = (1.0 - smoothstep(fill_ratio - soft, fill_ratio, d)) * step(0.001, fill_ratio);
	float tier = mix(0.72, 1.10, step(0.70, d / max(fill_ratio, 0.001) + (grain - 0.5) * 0.22));
	float body = fill * fill_color.a * tier * mix(0.86, 1.08, step(0.5, grain));

	vec3 ring_tone = paint_tone(ring_color.rgb);
	vec3 color = paint_tone(fill_color.rgb);
	float alpha = clamp(body, 0.0, 1.0);
	float ink_alpha = edge * 0.80 * ring_color.a;
	color = mix(color, ring_tone * 0.16, ink_alpha / max(ink_alpha + alpha * (1.0 - ink_alpha), 0.001));
	alpha = ink_alpha + alpha * (1.0 - ink_alpha);
	float line_alpha = line * ring_color.a * mix(0.82, 1.0, step(0.28, grain));
	color = mix(color, ring_tone * mix(0.80, 1.0, step(1.0 - wide * 0.55, d)), line_alpha / max(line_alpha + alpha * (1.0 - line_alpha), 0.001));
	alpha = line_alpha + alpha * (1.0 - line_alpha);
	ALBEDO = color;
	ALPHA = alpha * opacity;
}
