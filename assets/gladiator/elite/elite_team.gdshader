shader_type spatial;
// 菁英的隊伍色：遮罩 R＝隊伍色，G＝會反光的金屬；發光圖直接加上去。光在 hero_light 裡算，跟大劍客同一套。
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform sampler2D glow_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
uniform float glow_power = 1.6;

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	vec3 mask = texture(mask_tex, UV).rgb;
	// Sculta 做的零件沒有貼圖（UV 是負的）：顏色在頂點色裡，透明度 0＝隊伍色、0.5＝金屬、1＝一般。
	bool painted = UV.x < -0.5;
	if (painted) {
		base = plain_part(COLOR.rgb, NORMAL, INV_VIEW_MATRIX);
		mask = vec3(COLOR.a < 0.25 ? 1.0 : 0.0, COLOR.a > 0.25 && COLOR.a < 0.75 ? 1.0 : 0.0, 0.0);
	}
	vec3 albedo = base * mix(vec3(1.0), team_color, mask.r) * (painted ? 1.0 : 0.72); // 菁英的貼圖本來就畫得比較亮
	ALBEDO = hero_light(albedo, max(mask.g - mask.b, 0.0) * 0.45, NORMAL, VIEW, INV_VIEW_MATRIX) + (painted ? vec3(0.0) : texture(glow_tex, UV).rgb * glow_power);
}
