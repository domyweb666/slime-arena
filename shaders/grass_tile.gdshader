// 平塗舊場景的方塊草叢（GrassPatch._build_tiles 長出來的整叢網格：葉子、描邊、殘株共用）。
// 多米 2026-12-19：照荒野亂鬥的做法，不照法線分明暗（低多邊形每個小面各換一階會碎成一片）；
// 顏色只看頂點色（平塗的綠與描邊色）。兩面都畫。
// UV.x = 這一叢的搖擺相位，UV.y = 這個點在葉子上多高（0 根 ～ 1 尖；貼地的東西是 0，不搖）。
// UV2.x = 沿視線往後推多少公尺：同一列的葉子都在同一個斜面上，靠這個分前後；描邊推最多，墊在所有葉面後面。
// 沿視線推不會改變畫面上的位置，描邊跟葉子搖的時候也用同一個相位，所以不會分家。
shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;

// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

uniform float sway_amount = 0.03;
uniform float sway_speed = 1.6;

void vertex() {
	VERTEX.x += sin(TIME * sway_speed + UV.x) * sway_amount * UV.y * UV.y;
	VERTEX += normalize(VERTEX - CAMERA_POSITION_WORLD) * UV2.x;
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
}
