shader_type canvas_item;
// 按鈕暫時不能按：整顆變灰、對比壓低。

uniform vec3 gray : source_color = vec3(0.45, 0.45, 0.47);
uniform float wash : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	float light = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = mix(vec3(light), gray, wash);
}
