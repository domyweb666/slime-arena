// 平塗舊場景的方塊草叢（GrassPatch._build_tiles 長出來的整叢網格：葉子、底座共用）。
// 多米 2026-12-19：照荒野亂鬥的做法，不照法線分明暗（低多邊形每個小面各換一階會碎成一片）；
// 顏色只看頂點色：一片葉子從根部的深綠平順漸到葉面的亮綠，整叢只有這兩個綠。兩面都畫。
// UV.x = 這一叢的搖擺相位，UV.y = 這個點在葉子上多高（0 根 ～ 1 尖；底座是 0，不搖）。
shader_type spatial;
render_mode unshaded, cull_disabled;

// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

uniform float sway_amount = 0.03;
uniform float sway_speed = 1.6;

void vertex() {
	VERTEX.x += sin(TIME * sway_speed + UV.x) * sway_amount * UV.y * UV.y;
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
}
