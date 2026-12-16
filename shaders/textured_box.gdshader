// 貼圖的方塊（圍牆、角落柱子、問號箱）：側面一張、頂面一張，照方塊自己的座標鋪。
// 明暗跟 toon.gdshader 一樣三段（每個面一個亮度），放在一起才像同一套玩具。
// box_size 要填這個方塊的實際大小（公尺）。
// side_tile／top_tile 是一張貼圖在面上蓋多大（公尺）：
//   填跟面一樣大 → 每面剛好一張（柱子、問號箱）；
//   填得比面小 → 沿長邊重複鋪（圍牆）。
shader_type spatial;
render_mode unshaded;

uniform sampler2D side_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D top_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 box_size = vec3(1.0);
uniform vec2 side_tile = vec2(1.0);
uniform vec2 top_tile = vec2(1.0);
// 頂面不用貼圖、改用純色（柱子頂）。
uniform bool top_use_color = false;
uniform vec3 top_color : source_color = vec3(0.95, 0.71, 0.23);
uniform vec3 light_dir_world = vec3(-0.45, 1.0, 0.55);

varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 half_size = box_size * 0.5;
	vec3 p = local_position;
	vec3 n = local_normal;
	vec3 color;
	if (abs(n.y) > 0.5) {
		// 頂面（底面看不到，照頂面畫）：貼圖的橫向對著方塊的長邊。
		vec2 uv = box_size.x >= box_size.z
			? vec2(p.x + half_size.x, p.z + half_size.z)
			: vec2(p.z + half_size.z, p.x + half_size.x);
		color = top_use_color ? top_color : texture(top_texture, uv / top_tile).rgb;
	} else {
		// 側面：從外面看過去左到右，貼圖上緣對著方塊上緣，四面都不會左右相反。
		float u;
		if (abs(n.x) > 0.5) {
			u = (n.x > 0.0 ? -p.z : p.z) + half_size.z;
		} else {
			u = (n.z > 0.0 ? p.x : -p.x) + half_size.x;
		}
		float v = half_size.y - p.y;
		color = texture(side_texture, vec2(u, v) / side_tile).rgb;
	}

	vec3 face_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (face_normal.z < 0.0) {
		face_normal = -face_normal;
	}
	vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
	float lit = dot(face_normal, light_dir);
	float band = 0.78;
	if (lit > 0.3) {
		band = 1.0;
	} else if (lit > -0.15) {
		band = 0.9;
	}
	ALBEDO = color * band;
}
