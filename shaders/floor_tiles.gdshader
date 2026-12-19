// 戰鬥地板的方磚（平塗舊場景，多米 2026-12-19：地板也要一格一格拼接，環境特效換格子就好）。
// 整片地板是一個 MultiMesh，一塊磚一個實例（Arena._build_floor_tiles），一次畫完。
// 每塊磚是一個方塊（BoxMesh，頂面在 y = 0、往下 tile_depth 公尺）：頂面是地板色、四邊一條深一階的磚縫、
// 左上內緣一條淡淡的亮邊；側面平常被隔壁的磚擋住，隔壁的磚掉下去才露出來，就是洞壁。
// 每塊磚可以單獨控制（Arena.set_tile_look 寫進實例資料）：
//   INSTANCE_CUSTOM.x = 掉下去幾成（0 在原位，1 整塊沉到洞底以下看不到；邊沉邊縮邊歪）
//   INSTANCE_CUSTOM.y = 搖晃幾成（原地小角度晃）
//   INSTANCE_CUSTOM.z = 裂縫長到幾成
//   INSTANCE_CUSTOM.w = 這塊磚自己的亂數（0～1，搖晃的節奏、歪的方向、裂縫方向每塊不一樣）
//   實例顏色 = 頂面要染的顏色（sRGB），alpha = 染幾成（0 = 不染）
shader_type spatial;
render_mode unshaded;

uniform vec3 top_color : source_color = vec3(0.733, 0.459, 0.278);
uniform vec3 light_color : source_color = vec3(0.859, 0.643, 0.388);
uniform vec3 seam_color : source_color = vec3(0.443, 0.255, 0.231);
// 洞壁：朝前後（±Z）的面、朝左右（±X）的面（暗一階，看得出洞有深度）。
uniform vec3 wall_color : source_color = vec3(0.443, 0.255, 0.231);
uniform vec3 wall_side_color : source_color = vec3(0.259, 0.141, 0.2);
uniform vec3 crack_color : source_color = vec3(0.259, 0.141, 0.2);
// 一塊磚多寬、多厚（公尺）；格子原點（場地左上角，世界 XZ）。
uniform float tile_size = 1.23;
uniform float tile_depth = 0.8;
uniform vec2 grid_origin = vec2(0.0);
// 磚縫：每塊磚邊緣往內這麼寬畫磚縫色（相鄰兩塊合起來是兩倍寬）。
uniform float seam_width = 0.025;
// 亮邊：磚縫內側、上緣與左緣這麼寬，往亮面色靠幾成。
uniform float bevel_width = 0.035;
uniform float bevel_strength : hint_range(0.0, 1.0) = 0.3;
// 相鄰兩塊磚的明暗差（棋盤格交錯，亮的乘 1 + 這個數、暗的乘 1 − 這個數）。
uniform float checker_strength : hint_range(0.0, 0.2) = 0.02;
// 掉下去：沉多深（公尺，要比洞深，整塊才會藏到洞底下面）、縮掉幾成、最多歪幾弧度。
uniform float drop_distance = 1.2;
uniform float drop_shrink = 0.25;
uniform float drop_tilt = 0.35;
// 搖晃：最多歪幾弧度、每秒幾弧度的節奏。
uniform float shake_angle = 0.045;
uniform float shake_speed = 36.0;
// 裂縫線寬（占一塊磚的比例）。
uniform float crack_width = 0.022;

varying vec3 face;
varying vec2 top_uv;
varying vec4 tile_data;
varying vec4 tint;
varying float parity;

mat2 rotation(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
	return length(pa - ba * h);
}

void vertex() {
	face = NORMAL;
	top_uv = VERTEX.xz / tile_size;
	tile_data = INSTANCE_CUSTOM;
	tint = COLOR;
	vec2 cell = floor((MODEL_MATRIX[3].xz - grid_origin) / tile_size);
	parity = mod(cell.x + cell.y, 2.0);

	float drop = tile_data.x;
	float shake = tile_data.y;
	float seed = tile_data.w;
	// 以頂面中心為軸：縮、歪、往下沉。
	float pivot = tile_depth * 0.5;
	vec3 v = VERTEX;
	v.y -= pivot;
	v.xz *= 1.0 - drop_shrink * drop;
	float angle_x = shake * shake_angle * sin(TIME * shake_speed + seed * 40.0)
		+ drop * drop_tilt * (seed * 2.0 - 1.0);
	float angle_z = shake * shake_angle * sin(TIME * shake_speed * 1.37 + seed * 71.0)
		+ drop * drop_tilt * (fract(seed * 7.13) * 2.0 - 1.0);
	v.yz = rotation(angle_x) * v.yz;
	v.xy = rotation(angle_z) * v.xy;
	v.y += pivot - drop * drop_distance;
	VERTEX = v;
}

void fragment() {
	vec3 color;
	if (face.y > 0.5) {
		vec2 p = top_uv;
		// 離磚的邊多遠（公尺）；離上緣／左緣多遠（公尺）。
		float edge = (0.5 - max(abs(p.x), abs(p.y))) * tile_size;
		float lit_edge = (min(p.x, p.y) + 0.5) * tile_size;
		float soft = fwidth(edge) * 1.2;
		color = top_color * (parity < 0.5 ? 1.0 + checker_strength : 1.0 - checker_strength);
		float lit = 1.0 - smoothstep(seam_width + bevel_width - soft, seam_width + bevel_width + soft, lit_edge);
		color = mix(color, light_color, lit * bevel_strength);
		// 染色（實例顏色是 sRGB，換成線性再混）。
		color = mix(color, pow(tint.rgb, vec3(2.2)), tint.a);
		// 裂縫：從中心往外五條折線，長度跟著 tile_data.z 長。
		float crack = tile_data.z;
		if (crack > 0.001) {
			float turn = tile_data.w * 6.2832;
			float d = 1.0;
			for (int i = 0; i < 5; i++) {
				float angle = turn + float(i) * 1.2566;
				vec2 dir = vec2(cos(angle), sin(angle));
				vec2 side = vec2(-dir.y, dir.x);
				vec2 bend = dir * 0.2 * crack + side * 0.05;
				vec2 tip = dir * 0.46 * crack - side * 0.04;
				d = min(d, min(segment_distance(p, vec2(0.0), bend), segment_distance(p, bend, tip)));
			}
			float crack_soft = fwidth(p.x) * 1.5;
			float line = 1.0 - smoothstep(crack_width * 0.5, crack_width * 0.5 + crack_soft, d);
			color = mix(color, crack_color, line);
		}
		float seam = 1.0 - smoothstep(seam_width - soft, seam_width + soft, edge);
		color = mix(color, seam_color, seam);
	} else {
		color = abs(face.z) > 0.5 ? wall_color : wall_side_color;
	}
	ALBEDO = color;
}
