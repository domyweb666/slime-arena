shader_type spatial;
// 地上的發光記號：落點圈、瞄準圈、炸彈預告、道具腳下的圈、震波（GroundRing 都用這支）。參數跟 shaders/ring.gdshader 一樣。
// 外緣那條亮線的外側剛好在半徑上，線外只有一點點光，所以邊界看得準；線內往圓心淡掉。
// 顏色是預乘的：底下先壓暗一層，光再加上去，在泥地、草皮、石板上都是原來的顏色。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.15);
// 線寬占半徑的比例；0 = 沒有線（純填色的影子、紅片）。
uniform float ring_width : hint_range(0.0, 1.0) = 0.08;
// 填色從圓心蓋到半徑的幾成（預告圈用它表示快到了）。
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
// 大於 0 時外圈變虛線，數字是虛線段數。
uniform float dash_count = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

// 平面放大一點，線外的光才有地方畫。
const float GROW = 1.22;

void vertex() {
	VERTEX.xz *= GROW;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * GROW;
	float d = length(p);
	float around = atan(p.y, p.x);
	float soft = fwidth(d) * 1.2;
	float wide = max(ring_width * 0.62, soft * 1.6);
	float has_line = step(0.0001, ring_width) * ring_color.a;

	float dash = 1.0;
	if (dash_count > 0.5) {
		dash = smoothstep(0.42, 0.50, abs(fract(around / TAU * dash_count + 0.5) - 0.5) + 0.22);
	}
	// 亮線：外側是硬的，內側收得軟一點；一股亮光慢慢繞圈走。
	float line = smoothstep(1.0 - wide * 1.7, 1.0 - wide * 0.7, d) * (1.0 - smoothstep(1.0 - soft, 1.0 + soft, d)) * dash;
	float flow = 0.80 + 0.20 * sin(around * 3.0 - TIME * 2.6) * sin(around * 5.0 + TIME * 1.7);
	float hot = exp(-pow((d - 1.0 + wide * 0.62) / (wide * 0.45), 2.0)) * dash;
	float glow_in = exp(-(1.0 - d) / 0.13) * step(d, 1.0) * mix(0.35, 1.0, dash);
	float glow_out = exp(-(d - 1.0) / 0.055) * step(1.0, d) * (1.0 - smoothstep(1.12, 1.21, d)) * mix(0.35, 1.0, dash);

	// 填色：中間淡、靠邊濃；沒填滿時前緣有一條亮邊。
	float fill = (1.0 - smoothstep(fill_ratio - soft, fill_ratio + soft, d)) * step(0.001, fill_ratio);
	float body = fill * fill_color.a * mix(0.72, 1.12, smoothstep(0.0, 1.0, d / max(fill_ratio, 0.001)));
	float front = exp(-pow((d - fill_ratio) / 0.022, 2.0)) * step(0.02, fill_ratio) * (1.0 - step(0.985, fill_ratio)) * step(0.05, fill_color.a);

	float cover = clamp(max(line * 0.92 * has_line, body), 0.0, 1.0);
	cover = max(cover, clamp((glow_in + glow_out) * 0.34 * has_line, 0.0, 1.0));
	vec3 light = fill_color.rgb * body;
	light = mix(light, ring_color.rgb, line * has_line * 0.92);
	light += mix(ring_color.rgb, vec3(1.0, 0.93, 0.74), 0.38) * hot * flow * 0.62 * has_line;
	light += ring_color.rgb * (glow_in * 0.50 + glow_out * 0.55) * flow * has_line;
	light += mix(fill_color.rgb, vec3(1.0, 0.9, 0.7), 0.25) * front * 0.8 * min(fill_color.a * 2.0, 1.0);
	ALBEDO = light * opacity;
	ALPHA = cover * opacity;
}
