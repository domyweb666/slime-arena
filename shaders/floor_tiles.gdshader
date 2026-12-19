// 戰鬥地板的方磚（平塗舊場景，多米 2026-12-19：地板也要一格一格拼接，環境特效換格子就好）。
// 整片地板是一個 MultiMesh，一塊磚一個實例（Arena._build_floor_tiles），一次畫完。
// 每塊磚是一個方塊（BoxMesh，頂面在 y = 0、往下 tile_depth 公尺）：
// 不畫磚縫、亮邊、明暗差（多米 2026-12-19 看實機：平常要看不出拼接，跟一整片地板一樣；磚被動到才看得出一塊一塊）。
// 頂面的紋路（多米 2026-12-20：地板有點太素，想要有點紋路）：整個場地一張石板地的圖（floor_pattern，
// tools/art/draw_flat_floor_cobble.py 畫的），每塊磚照自己在場地裡的位置去讀，紋路跨過磚邊、照樣看不出拼接；
// 磚搖晃、掉下去時紋路跟著那塊磚走。沒給圖（use_floor_pattern 關著）就是素色的 top_color。
// 側面平常被隔壁的磚擋住，隔壁的磚掉下去才露出來，就是洞壁。
// 每塊磚可以單獨控制（Arena.set_tile_look 寫進實例資料）：
//   INSTANCE_CUSTOM.x = 掉下去幾成（0 在原位，1 整塊沉到洞底以下看不到；邊沉邊縮邊歪）
//   INSTANCE_CUSTOM.y = 搖晃幾成（原地小角度晃）
//   INSTANCE_CUSTOM.z = 裂縫長到幾成
//   INSTANCE_CUSTOM.w = 這塊磚自己的亂數（0～1，搖晃的節奏、歪的方向、裂縫方向每塊不一樣）
//   實例顏色 = 頂面要染的顏色（sRGB），alpha = 染幾成（0 = 不染）
shader_type spatial;
render_mode unshaded;

uniform vec3 top_color : source_color = vec3(0.733, 0.459, 0.278);
// 整個場地的地板紋路：圖剛好蓋滿場地（中心在世界原點、邊長 arena_half * 2 公尺）。
uniform bool use_floor_pattern = false;
uniform sampler2D floor_pattern : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float arena_half = 8.0;
// 洞壁：朝前後（±Z）的面、朝左右（±X）的面（暗一階，看得出洞有深度）。
uniform vec3 wall_color : source_color = vec3(0.443, 0.255, 0.231);
uniform vec3 wall_side_color : source_color = vec3(0.259, 0.141, 0.2);
uniform vec3 crack_color : source_color = vec3(0.259, 0.141, 0.2);
// 一塊磚多寬、多厚（公尺）。
uniform float tile_size = 1.23;
uniform float tile_depth = 0.8;
// 側面上緣比頂面低多少（公尺）。
uniform float side_top_inset = 0.006;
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
varying vec2 pattern_uv;
varying vec4 tile_data;
varying vec4 tint;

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
	// 這個點在場地的哪裡（磚還沒搖、沒掉之前的位置）。
	pattern_uv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / (arena_half * 2.0) + 0.5;
	tile_data = INSTANCE_CUSTOM;
	tint = COLOR;

	float drop = tile_data.x;
	float shake = tile_data.y;
	float seed = tile_data.w;
	// 以頂面中心為軸：縮、歪、往下沉。
	float pivot = tile_depth * 0.5;
	vec3 v = VERTEX;
	// 側面的上緣壓低一點點：不然隔壁磚的側面上緣剛好跟這塊磚的頂面同高，會搶著畫，地板上冒出一顆顆洞壁色的小點。
	if (abs(NORMAL.y) < 0.5 && v.y > 0.0) {
		v.y -= side_top_inset;
	}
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
		color = use_floor_pattern ? texture(floor_pattern, pattern_uv).rgb : top_color;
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
				// 手繪風：折點與尖端往旁邊偏多少跟著裂縫的階數換（StagePit 讓裂縫一階一階長，每長一階像重畫一次）。
				float redraw_bend = sin(crack * 41.0 + float(i) * 2.3);
				float redraw_tip = sin(crack * 29.0 + float(i) * 4.1);
				vec2 bend = dir * 0.2 * crack + side * (0.05 + 0.03 * redraw_bend);
				vec2 tip = dir * 0.46 * crack - side * (0.04 + 0.035 * redraw_tip);
				d = min(d, min(segment_distance(p, vec2(0.0), bend), segment_distance(p, bend, tip)));
			}
			// 線硬邊。
			float line = 1.0 - step(crack_width * 0.5, d);
			color = mix(color, crack_color, line);
		}
	} else {
		color = abs(face.z) > 0.5 ? wall_color : wall_side_color;
	}
	ALBEDO = color;
}
