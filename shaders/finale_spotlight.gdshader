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

float hole(vec2 p, vec2 center, float radius) {
	float d = distance(p, center);
	return 1.0 - smoothstep(radius * (1.0 - softness), radius, d);
}

void fragment() {
	vec2 p = UV * rect_size;
	float light = max(hole(p, spot_a, radius_a), hole(p, spot_b, radius_b));
	COLOR = vec4(tint.rgb, dim * (1.0 - light));
}
