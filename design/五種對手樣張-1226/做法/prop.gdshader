shader_type spatial;
// 手上、背上的東西：頂點色就是顏色，透明度 0 的地方換成隊伍色，1 是一般，0.5 是會反光的金屬。
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);

void fragment() {
	bool team = COLOR.a < 0.25;
	bool metal = COLOR.a > 0.25 && COLOR.a < 0.75;
	vec3 base = COLOR.rgb * (team ? team_color : vec3(1.0));
	ALBEDO = hero_light(base, metal ? 1.0 : 0.0, NORMAL, VIEW, INV_VIEW_MATRIX);
}
