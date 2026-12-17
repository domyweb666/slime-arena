// 3D 自然物件的外框（色、粗細跟 outline_flat 一樣，都照 flat_common）。
// 差別：低多邊形模型（樹、灌木）每個面法線是分開的，沿法線撐開轉角會裂開；這裡改成從模型中心往外推
// （同一個位置的頂點推的方向一樣，撐出來還是完整的一塊）。center 是模型自己座標裡的中心（NatureKit 照網格的範圍算）。
// 凹進去的模型（葉團、石牆）背面會從凹處穿出來變黑塊，NatureKit 只給樹與 EEE 灌木加這層。
shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform;

#include "res://shaders/flat_common.gdshaderinc"

uniform float pixels_720 = 3.0;
uniform vec3 center = vec3(0.0, 0.5, 0.0);

void vertex() {
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = VERTEX - center;
	if (length(out_dir) < 0.0001) {
		out_dir = NORMAL;
	}
	vec3 push = normalize(mat3(MODELVIEW_MATRIX) * normalize(out_dir));
	VERTEX = flat_outline_vertex(view_position, push, PROJECTION_MATRIX, VIEWPORT_SIZE, pixels_720);
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ALBEDO = flat_ink();
}
