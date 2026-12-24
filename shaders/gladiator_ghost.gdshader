shader_type spatial;
// 大劍客的半透明版（躲在草裡、倒地後淡出）：顏色跟 assets/gladiator/gladiator_team.gdshader 一樣，多一個 opacity。
// 先畫一次深度，身體後面的手腳才不會從前面透出來。
render_mode cull_disabled, diffuse_burley, specular_disabled, depth_prepass_alpha;

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	float mask = texture(mask_tex, UV).r;
	ALBEDO = base * mix(vec3(1.0), team_color, mask);
	ROUGHNESS = 0.9;
	ALPHA = opacity;
}
