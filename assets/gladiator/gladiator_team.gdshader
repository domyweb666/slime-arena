shader_type spatial;
// 大劍客的隊伍色：貼圖裡隊伍色的地方是灰階，乘上隊伍色就好。光在 hero_light 裡算。
// 遮罩 R＝隊伍色，G＝會反光的刃與亮銅；舊的灰階遮罩（三色版一樣）當作沒有反光。
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	vec3 mask = texture(mask_tex, UV).rgb;
	vec3 albedo = base * mix(vec3(1.0), team_color, mask.r);
	ALBEDO = hero_light(albedo, max(mask.g - mask.b, 0.0), NORMAL, VIEW, INV_VIEW_MATRIX);
}
