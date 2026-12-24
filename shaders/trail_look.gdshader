// 新整體風格的跳躍拖尾（設計稿 battle.py 的 trail()）：一條光帶的橫切面在這裡一次畫完，不疊好幾層半透明。
// UV.y 是橫向（0 和 1 是兩邊、0.5 是中心），UV.x 是沿著路徑走了幾公尺，頂點色的透明度是「這一段還剩多濃」。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// 0 = 水燈夜（柔光加亮芯）、1 = 木版畫（斷續色帶加兩條墨線）、2 = 果凍玩具（半透明三層硬邊）。
uniform int kind = 0;
uniform vec4 body_color : source_color = vec4(1.0);
uniform vec4 light_color : source_color = vec4(1.0);
uniform vec4 line_color : source_color = vec4(1.0);

vec4 over(vec4 under, vec4 color, float cover) {
	float a = color.a * cover;
	return vec4(color.rgb * a, a) + under * (1.0 - a);
}

void fragment() {
	float side = abs(UV.y - 0.5) * 2.0;
	float soft = max(fwidth(UV.y) * 2.0, 0.0001);
	vec4 sum = vec4(0.0);
	if (kind == 0) {
		float wide = 1.0 - smoothstep(0.35, 1.0, side);
		float middle = 1.0 - smoothstep(0.12, 0.62, side);
		sum = over(sum, body_color, 0.3 * wide);
		sum = over(sum, body_color, 0.6 * middle);
		sum = over(sum, light_color, 0.95 * (1.0 - smoothstep(0.13 - soft, 0.13 + soft, side)));
	} else if (kind == 1) {
		// 長短不一的斷口（設計稿 90 12 60 16 30 20 像素）。
		float along = mod(UV.x, 4.07);
		float gap = step(1.607, along) * step(along, 1.821) + step(2.893, along) * step(along, 3.179) + step(3.714, along);
		sum = over(sum, body_color, (1.0 - gap) * (1.0 - smoothstep(0.38 - soft, 0.38 + soft, side)));
		float ink = abs(side - 0.83);
		sum = over(sum, line_color, (1.0 - gap) * (1.0 - smoothstep(0.15 - soft, 0.15 + soft, ink)));
	} else {
		sum = over(sum, body_color, 0.35 * (1.0 - smoothstep(1.0 - soft * 2.0, 1.0, side)));
		sum = over(sum, light_color, 0.75 * (1.0 - smoothstep(0.52 - soft, 0.52 + soft, side)));
		sum = over(sum, line_color, 0.95 * (1.0 - smoothstep(0.16 - soft, 0.16 + soft, side)));
	}
	ALBEDO = sum.rgb / max(sum.a, 0.0001);
	ALPHA = sum.a * COLOR.a;
}
