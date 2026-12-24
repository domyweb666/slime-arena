// 新整體風格的地上圓圈：瞄準圈、敵人的危險圈與中間那塊影子、書與問號箱腳下的圈、東西的影子。
// 數值照設計稿 battle.py 的 ring()、danger()、shadow()，線寬都是公尺（56 像素 = 1 公尺），圈多大線都一樣粗。
// 半徑＝節點縮放；板子比圈大 reach 倍，圈外的光暈、線的外半邊才有地方畫。顏色由 LookFx 給，舊的 ring.gdshader 不動。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float reach = 1.3;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// 圈裡面的填色。hatch 大於 0 時不填滿，改成一條一條橫的刻線（木版畫的影子），數字是每條隔幾公尺。
uniform vec4 fill_color : source_color = vec4(0.0);
uniform float hatch = 0.0;
// 邊緣的光暈（往裡外兩邊淡掉）。
uniform vec4 glow_color : source_color = vec4(0.0);
uniform float glow_width = 0.16;
// 線底下墊的一圈（比較寬，兩邊各露出一點），與線本身；dash 大於 0 是虛線（一段加一個空格的長度，公尺）。
uniform vec4 edge_color : source_color = vec4(0.0);
uniform float edge_width = 0.2;
uniform vec4 line_color : source_color = vec4(1.0);
uniform float line_width = 0.1;
uniform float dash = 0.0;
// 往圓心的一圈短刻線：幾條、從半徑的幾成到幾成、多寬。
uniform vec4 spoke_color : source_color = vec4(0.0);
uniform float spokes = 0.0;
uniform float spoke_from = 0.72;
uniform float spoke_to = 0.97;
uniform float spoke_width = 0.07;
// 裡面再一圈虛線：在半徑的幾成、多寬、一段加一個空格多長。
uniform vec4 inner_color : source_color = vec4(0.0);
uniform float inner_at = 0.8;
uniform float inner_width = 0.055;
uniform float inner_dash = 0.5;

varying flat float radius;

void vertex() {
	radius = length(MODEL_MATRIX[0].xyz);
}

// 把 color 蓋在 under 上面（預乘過透明度）。
vec4 over(vec4 under, vec4 color, float cover) {
	float a = color.a * cover;
	return vec4(color.rgb * a, a) + under * (1.0 - a);
}

// 圓周上的虛線：一整圈剛好整數段，實的占六成。
float dashes(float around, float at, float period, float soft) {
	if (period <= 0.0) {
		return 1.0;
	}
	float count = max(floor(TAU * at / period + 0.5), 1.0);
	float t = abs(fract(around * count) - 0.5) * period;
	return 1.0 - smoothstep(period * 0.3 - soft, period * 0.3 + soft, t);
}

void fragment() {
	vec2 point = (UV * 2.0 - 1.0) * reach * radius;
	float dist = length(point);
	float soft = max(fwidth(dist), 0.0001) * 0.75;
	float around = atan(point.y, point.x) / TAU + 0.5;
	float off = abs(dist - radius);
	vec4 sum = vec4(0.0);
	float inside = 1.0 - smoothstep(radius - soft, radius + soft, dist);
	if (hatch > 0.0) {
		float row = abs(fract(point.y / hatch) - 0.5) * hatch;
		inside *= 1.0 - smoothstep(hatch * 0.31 - soft, hatch * 0.31 + soft, row);
	}
	if (glow_color.a > 0.0) {
		float t = off / glow_width;
		// 板子邊緣前收乾淨，才不會看到方形的邊。
		sum = over(sum, glow_color, exp(-t * t) * (1.0 - smoothstep(reach * 0.92, reach, dist / radius)));
	}
	sum = over(sum, fill_color, inside);
	if (spokes > 0.0) {
		float nearest = (floor(around * spokes) + 0.5) / spokes;
		float across = abs(around - nearest) * TAU * dist;
		float along = step(radius * spoke_from, dist) * step(dist, radius * spoke_to);
		sum = over(sum, spoke_color, along * (1.0 - smoothstep(spoke_width * 0.5 - soft, spoke_width * 0.5 + soft, across)));
	}
	if (inner_color.a > 0.0) {
		float line = 1.0 - smoothstep(inner_width * 0.5 - soft, inner_width * 0.5 + soft, abs(dist - radius * inner_at));
		sum = over(sum, inner_color, line * dashes(around, radius * inner_at, inner_dash, soft));
	}
	float broken = dashes(around, radius, dash, soft);
	sum = over(sum, edge_color, broken * (1.0 - smoothstep(edge_width * 0.5 - soft, edge_width * 0.5 + soft, off)));
	sum = over(sum, line_color, broken * (1.0 - smoothstep(line_width * 0.5 - soft, line_width * 0.5 + soft, off)));
	ALBEDO = sum.rgb / max(sum.a, 0.0001);
	ALPHA = sum.a * opacity;
}
