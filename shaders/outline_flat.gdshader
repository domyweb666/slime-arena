// 平塗畫風的外框（docs/畫風規格-第三版.md）：描邊色、粗細照 flat_common（畫面上固定像素，遠近、縮放、鏡頭怎麼拉都一樣粗）。
// 只在 Art.is_flat() 時用；卡通模式照舊用 outline.gdshader（世界單位的粗細）。
// 做法跟 outline.gdshader 一樣：把模型撐大一圈、只畫背面。差別是撐多大：先換到鏡頭座標，
// 算出「一個螢幕像素在這個深度是幾公尺」，再乘上要的像素數。
// box_mode：方塊（BoxMesh）每個面的法線是分開的，沿法線撐開轉角會裂開；
// 改成每個角往外推（三個軸各看頂點在哪一側），撐出來還是一個完整的方塊，每個面都往外長同樣的像素數。
// 用 box_mode 的方塊要以自己的中心為原點（BoxMesh 本來就是）。
shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform;

#include "res://shaders/flat_common.gdshaderinc"
// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

// 720p 畫面下外框幾個螢幕像素（預設＝FLAT_OUTLINE_PX_720；必殺球、道具等小東西會自己調細一點）。
uniform float pixels_720 = 3.0;
uniform bool box_mode = false;
// 外框不用描邊色、改用指定的顏色（多米 2026-12-20：圍牆不要粗黑描邊，改成牆的暗面細線，跟石板地板的石縫同一種畫法）。
uniform bool use_line_color = false;
uniform vec3 line_color : source_color = vec3(0.0);

void vertex() {
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 push;
	if (box_mode) {
		mat3 model_view = mat3(MODELVIEW_MATRIX);
		vec3 side = sign(VERTEX);
		push = normalize(model_view[0]) * side.x + normalize(model_view[1]) * side.y + normalize(model_view[2]) * side.z;
	} else {
		push = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	}
	VERTEX = flat_outline_vertex(view_position, push, PROJECTION_MATRIX, VIEWPORT_SIZE, pixels_720);
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	ALBEDO = use_line_color ? line_color : flat_ink();
}
