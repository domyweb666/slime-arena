// 貼圖的方塊（圍牆、角落柱子、問號箱）：側面一張、頂面一張，照方塊自己的座標鋪。
// 明暗跟 toon.gdshader 一樣三段（每個面一個亮度），放在一起才像同一套玩具。
// box_size 要填這個方塊的實際大小（公尺）。
// side_tile／top_tile 是一張貼圖在面上蓋多大（公尺）：
//   填跟面一樣大 → 每面剛好一張（柱子、問號箱）；
//   填得比面小 → 沿長邊重複鋪（圍牆）。
shader_type spatial;
render_mode unshaded;

// 平塗模式的明暗照共用的 flat_common（跟史萊姆、樹石同一顆光、同一階暗面）。
#include "res://shaders/flat_common.gdshaderinc"
#include "res://shaders/style2/hero_light.gdshaderinc"
// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

uniform sampler2D side_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D top_texture : source_color, filter_linear_mipmap, repeat_enable;
// 平塗模式的圍牆、柱子側面：同一張側面圖，改用各向異性過濾（圍牆內側斜看時，貼地那條描邊線才不會被 mipmap 糊掉）。
// use_flat_side_texture 打開才用這張；卡通與問號箱照舊用 side_texture。
uniform sampler2D flat_side_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_flat_side_texture = false;
uniform vec3 box_size = vec3(1.0);
uniform vec2 side_tile = vec2(1.0);
uniform vec2 top_tile = vec2(1.0);
// 頂面不用貼圖、改用純色（柱子頂）。
uniform bool top_use_color = false;
uniform vec3 top_color : source_color = vec3(0.95, 0.71, 0.23);
uniform vec3 light_dir_world = vec3(-0.45, 1.0, 0.55);
// 平塗模式（Art.is_flat() 時打開）：光固定從畫面左上來，頂面、朝鏡頭的正面、朝左的側面都照貼圖原色（貼圖已經畫好亮面、本色），
// 背光的側面（朝畫面右邊、朝後）暗一階，明暗照 flat_common（docs/畫風規格-第三版.md「立體的東西」）。卡通模式關著，照原本三段明暗。
uniform bool flat_style = false;
// 畫面座標的法線 x 超過這個值、而且比往上的成分大，才算朝右的側面。
uniform float flat_side_threshold : hint_range(0.0, 1.0) = 0.35;
// 朝上的面（畫面座標法線 y 超過門檻、比朝右的成分大）往白色推幾成（在 sRGB 裡推）。
// 牆、柱子的頂面貼圖已經畫成亮面，用 0；問號箱六面同一張圖，要自己把頂面提亮一階。
uniform float flat_top_lighten : hint_range(0.0, 1.0) = 0.0;

varying vec3 local_position;
varying vec3 local_normal;
varying vec3 world_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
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
		vec2 side_uv = vec2(u, v) / side_tile;
		color = use_flat_side_texture ? texture(flat_side_texture, side_uv).rgb : texture(side_texture, side_uv).rgb;
	}

	vec3 face_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (face_normal.z < 0.0) {
		face_normal = -face_normal;
	}
	float band = 0.78;
	if (flat_style) {
		// 平塗用模型自己的面法線（鏡頭座標），不用上面從像素差分算的：圍牆內側那種幾乎側對鏡頭的面，
		// 差分算的法線每個像素正負亂跳，朝右／不朝右一格一格交錯，變成一片細碎斜紋（2026-12-17 右牆內側）。
		// 明暗照 flat_common 的那顆光（世界法線，木箱轉了也對）；朝上的面判斷照舊用鏡頭座標。
		vec3 flat_normal = normalize(NORMAL);
		bool faces_up = flat_normal.y > flat_side_threshold && flat_normal.y >= flat_normal.x;
		// 風格二：跟角色吃同一套光（冷暗面、暖亮面）。
		band = 1.0;
		color = hero_light(color, 0.0, flat_normal, VIEW, INV_VIEW_MATRIX) * (faces_up ? 1.0 + flat_top_lighten * 0.4 : 1.0);
	} else {
		vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
		float lit = dot(face_normal, light_dir);
		if (lit > 0.3) {
			band = 1.0;
		} else if (lit > -0.15) {
			band = 0.9;
		}
	}
	ALBEDO = color * band;
}
