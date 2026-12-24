shader_type spatial;
// 大劍客的隊伍色：貼圖裡隊伍色的地方是灰階，乘上隊伍色就好。
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	float mask = texture(mask_tex, UV).r;
	ALBEDO = base * mix(vec3(1.0), team_color, mask);
	ROUGHNESS = 0.9;
}
