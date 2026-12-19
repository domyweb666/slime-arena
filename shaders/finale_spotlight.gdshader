shader_type canvas_item;
// 決勝一擊特寫的背景壓暗：整片蓋一層暗色，攻擊者與被打的人身邊各挖一個亮圈（邊緣柔和）。
// 亮圈的位置、半徑都是畫面像素，由 DecisiveFinale 每幀算好傳進來。

uniform float dim : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform vec2 spot_a = vec2(0.0);
uniform vec2 spot_b = vec2(0.0);
uniform float radius_a = 100.0;
uniform float radius_b = 100.0;
// 亮圈外緣漸暗那一段占半徑幾成。
uniform float softness : hint_range(0.01, 1.0) = 0.4;
// 平塗（手繪特效風）：亮圈不是柔邊，是硬邊、邊緣參差帶尖角，每拍把尖角重抽一次
// （跟 screen_flash.gdshader 的 hard_edge 同一套畫法）。
uniform bool hard_edge = false;
// 這一拍的編號：每拍把圈邊的尖角重抽一次。
uniform float redraw = 0.0;
// 圈邊一圈有幾個尖角。
const float HOLE_TIPS = 13.0;
// 硬邊時尖角的根部在半徑的幾成（尖端最遠到整個半徑）。
// 不會比柔邊開始變暗的位置（1 - softness）小，人物身上不會被暗色蓋到。
const float HARD_BASE = 0.78;

float hash_1(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

float hole(vec2 p, vec2 center, float radius) {
	float d = distance(p, center);
	return 1.0 - smoothstep(radius * (1.0 - softness), radius, d);
}

// 硬邊的亮圈：圈裡 1、圈外 0。seed 讓兩個圈的尖角長得不一樣。
float hard_hole(vec2 p, vec2 center, float radius, float seed) {
	vec2 point = p - center;
	float around = atan(point.y, point.x) / TAU + 0.5;
	// 每個尖角佔的角度不等寬、長短也不一樣。
	float cell = around * HOLE_TIPS + redraw * 0.37 + seed * 0.61;
	float index = mod(floor(cell), HOLE_TIPS);
	float peak = 0.3 + 0.4 * hash_1(index + redraw * 17.0 + seed);
	float f = fract(cell);
	float tooth = f < peak ? f / peak : (1.0 - f) / (1.0 - peak);
	float tip = hash_1(index * 3.1 + redraw * 5.0 + seed);
	float base = max(HARD_BASE, 1.0 - softness);
	float edge = radius * mix(base, 1.0, tip * pow(tooth, 1.6));
	return length(point) > edge ? 0.0 : 1.0;
}

void fragment() {
	vec2 p = UV * rect_size;
	float light;
	if (hard_edge) {
		light = max(hard_hole(p, spot_a, radius_a, 0.0), hard_hole(p, spot_b, radius_b, 41.0));
	} else {
		light = max(hole(p, spot_a, radius_a), hole(p, spot_b, radius_b));
	}
	COLOR = vec4(tint.rgb, dim * (1.0 - light));
}
