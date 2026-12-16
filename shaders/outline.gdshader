// 粗黑輪廓：把模型沿法線撐大一圈，只畫背面。
shader_type spatial;
render_mode unshaded, cull_front;

uniform float thickness = 0.055;
uniform vec3 outline_color : source_color = vec3(0.04, 0.04, 0.06);

void vertex() {
	VERTEX += NORMAL * thickness;
}

void fragment() {
	ALBEDO = outline_color;
}
