// 場地事件「地板塌陷」的一格（StagePit 用）：平貼在地上的一張正方形，UV 0～1 剛好蓋住一格。
// 裂開（phase 0）：半透明的警告色在琥珀與紅之間閃、外框粗一點，深色裂縫從中間往外長。
// 坑（phase 1）：深色的洞，畫面上方（UV.y 小、世界 -Z）那一邊畫一條內壁（俯視鏡頭看得到遠側的內壁），外圈一條描邊色。
//               長回來時 hole 從 1 縮到 0，洞從四邊往中間收。
// 顏色由 StagePit 從 FlatPalette 寫進來（兩種畫風共用同一組顏色）。
// 手繪風（平塗畫風，StagePit 打開 sketch）：全部硬邊、不漸變。警告色琥珀、紅兩色直接互換，填色透明度固定；
// 裂縫每長一階折線就換一點形狀（像逐格重畫）；內壁分上下兩階色塊。
// 一階一階的數值（flash 只有 0 或 1、crack 與 hole 跳著變）由 StagePit 算好寫進來。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float phase = 0.0;
// 裂縫長到幾成（0～1）。
uniform float crack = 0.0;
// 警告閃到哪裡（0 = 琥珀，1 = 紅）。
uniform float flash = 0.0;
// 洞多大（1 = 整格）。
uniform float hole = 1.0;
// 每格的裂縫方向不一樣（弧度）。
uniform float seed = 0.0;
uniform vec4 warn_a : source_color = vec4(0.96, 0.63, 0.23, 1.0);
uniform vec4 warn_b : source_color = vec4(0.76, 0.23, 0.32, 1.0);
uniform vec4 ink : source_color = vec4(0.18, 0.12, 0.15, 1.0);
uniform vec4 hole_color : source_color = vec4(0.1, 0.07, 0.08, 1.0);
uniform vec4 wall_color : source_color = vec4(0.32, 0.22, 0.2, 1.0);
// 警告外框寬度、坑的外圈寬度、內壁高度（占半格的比例）。
uniform float warn_border = 0.09;
uniform float rim_width = 0.08;
uniform float wall_height = 0.42;
// 裂縫線寬（占一格的比例）。
uniform float crack_width = 0.022;
uniform bool sketch = false;
// 手繪風警告填色的透明度（固定，不跟著閃）。
const float SKETCH_FILL_ALPHA = 0.45;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
	return length(pa - ba * h);
}

void fragment() {
	vec2 p = UV - 0.5;
	float soft = fwidth(p.x) * 1.5;
	vec3 color;
	float alpha;
	if (phase < 0.5) {
		float edge = max(abs(p.x), abs(p.y));
		vec3 warn = mix(warn_a.rgb, warn_b.rgb, flash);
		float border = sketch
			? step(0.5 - warn_border, edge)
			: smoothstep(0.5 - warn_border - soft, 0.5 - warn_border + soft, edge);
		float fill = mix(sketch ? SKETCH_FILL_ALPHA : 0.28 + 0.32 * flash, 0.95, border);
		// 裂縫：從中心往外五條折線，長度跟著 crack 長。
		float d = 1.0;
		for (int i = 0; i < 5; i++) {
			float angle = seed + float(i) * 1.2566;
			vec2 dir = vec2(cos(angle), sin(angle));
			vec2 side = vec2(-dir.y, dir.x);
			// 手繪風：折點與尖端往旁邊偏多少跟著 crack 的階數換（每條線換的不一樣），卡通版不偏。
			float redraw_bend = sketch ? sin(crack * 41.0 + float(i) * 2.3) : 0.0;
			float redraw_tip = sketch ? sin(crack * 29.0 + float(i) * 4.1) : 0.0;
			vec2 bend = dir * 0.2 * crack + side * (0.05 + 0.03 * redraw_bend);
			vec2 tip = dir * 0.46 * crack - side * (0.04 + 0.035 * redraw_tip);
			d = min(d, min(segment_distance(p, vec2(0.0), bend), segment_distance(p, bend, tip)));
		}
		float line = sketch
			? 1.0 - step(crack_width * 0.5, d)
			: 1.0 - smoothstep(crack_width * 0.5, crack_width * 0.5 + soft, d);
		color = mix(warn, ink.rgb, line);
		alpha = max(fill, line);
	} else {
		float half_size = hole * 0.5;
		if (abs(p.x) > half_size || abs(p.y) > half_size) {
			discard;
		}
		vec2 q = p / max(half_size, 0.0001);
		// 遠側內壁：洞的上緣往下一條，越往下越暗。手繪風改成上下兩階色塊（上半原色、下半暗一階），邊界硬切。
		float wall;
		float wall_shade;
		if (sketch) {
			wall = 1.0 - step(-1.0 + wall_height, q.y);
			wall_shade = 1.0 - 0.4 * step(-1.0 + wall_height * 0.5, q.y);
		} else {
			wall = 1.0 - smoothstep(-1.0 + wall_height - 0.02, -1.0 + wall_height + 0.02, q.y);
			wall_shade = 1.0 - 0.4 * (q.y + 1.0) / wall_height;
		}
		vec3 hole_rgb = mix(hole_color.rgb, wall_color.rgb, wall * wall_shade);
		float rim = step(1.0 - rim_width, max(abs(q.x), abs(q.y)));
		color = mix(hole_rgb, ink.rgb, rim);
		alpha = 1.0;
	}
	ALBEDO = color;
	ALPHA = alpha;
}
