// 3D 自然物件的外框（跟 outline_flat.gdshader 一樣：撐大一圈、只畫背面，粗細用螢幕像素算）。
// 差別：低多邊形模型（石頭、草、樹）每個面法線是分開的，沿法線撐開轉角會裂開；這裡改成從模型中心往外推
// （同一個位置的頂點推的方向一樣，撐出來還是完整的一塊）。center 是模型自己座標裡的中心（NatureKit 照網格的範圍算）。
shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform;

uniform vec3 outline_color : source_color = vec3(0.1765, 0.1216, 0.1451);
uniform float pixels_720 = 2.5;
uniform vec3 center = vec3(0.0, 0.5, 0.0);

void vertex() {
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = VERTEX - center;
	if (length(out_dir) < 0.0001) {
		out_dir = NORMAL;
	}
	vec3 push = normalize(mat3(MODELVIEW_MATRIX) * normalize(out_dir));
	vec4 clip = PROJECTION_MATRIX * vec4(view_position, 1.0);
	float pixel_length = 2.0 * clip.w / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float pixels = pixels_720 * VIEWPORT_SIZE.y / 720.0;
	VERTEX = view_position + push * pixel_length * pixels;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ALBEDO = outline_color;
}
