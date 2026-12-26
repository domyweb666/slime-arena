shader_type spatial;
// 角色的描邊（厚塗畫風）：模型撐大一圈、只畫背面，螢幕上固定粗細，遠近都一樣。接在角色材質的 next_pass。
render_mode unshaded, cull_front, skip_vertex_transform, shadows_disabled, fog_disabled;

// 720p 畫面下幾個像素。
uniform float pixels_720 = 1.8;
uniform vec3 ink : source_color = vec3(0.10, 0.06, 0.05);

void vertex() {
	vec3 place = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_way = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float depth = (PROJECTION_MATRIX * vec4(place, 1.0)).w;
	// 一個 720p 像素在這個深度是幾公尺。
	float pixel = 2.0 * depth / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
	// 再往後退一點，身體裡面的小零件才不會冒出一堆黑線。
	VERTEX = place + out_way * pixel * pixels_720 + normalize(place) * pixel * 1.5;
	NORMAL = out_way;
}

void fragment() {
	ALBEDO = ink;
}
