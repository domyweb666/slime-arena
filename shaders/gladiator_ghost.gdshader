shader_type spatial;
// 大劍客的半透明版（倒地後淡出）：顏色跟 assets/gladiator/gladiator_team.gdshader 一樣，多一個 opacity。
// 先畫一次深度，身體後面的手腳才不會從前面透出來。
render_mode unshaded, cull_disabled, depth_prepass_alpha, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	vec3 mask = texture(mask_tex, UV).rgb;
	// Sculta 做的零件沒有貼圖（UV 是負的）：顏色在頂點色裡，透明度 0＝隊伍色、0.5＝金屬、1＝一般。
	bool painted = UV.x < -0.5;
	if (painted) {
		base = plain_part(COLOR.rgb, NORMAL, INV_VIEW_MATRIX);
		mask = vec3(COLOR.a < 0.25 ? 1.0 : 0.0, COLOR.a > 0.25 && COLOR.a < 0.75 ? 1.0 : 0.0, 0.0);
	}
	ALBEDO = hero_light(base * mix(vec3(1.0), team_color, mask.r), max(mask.g - mask.b, 0.0), NORMAL, VIEW, INV_VIEW_MATRIX);
	// 哪裡是臉寫在模型頂點色的紅色：1＝不是（沒標的模型都是 1），越接近 0 越是臉。零件沒有臉。
	float face = painted ? 0.0 : clamp(1.0 - COLOR.r / 0.98, 0.0, 1.0);
	if (face > 0.0) {
		// 臉的貼圖另外取細一級，遠遠看眉眼才不會糊掉；不是臉的地方完全照舊。
		vec3 fine = texture(base_tex, UV, -1.0).rgb;
		ALBEDO = mix(ALBEDO, face_light(fine, NORMAL, VIEW, INV_VIEW_MATRIX), face);
	}
	// 頂點色的透明度 0.85：直接用那個顏色，不打光（盾兵盔縫裡的眼睛）。
	if (painted && COLOR.a > 0.78 && COLOR.a < 0.92) {
		ALBEDO = COLOR.rgb;
	}
	ALPHA = opacity;
}
