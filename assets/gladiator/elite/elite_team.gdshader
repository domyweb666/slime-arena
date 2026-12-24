shader_type spatial;
// 菁英的隊伍色：遮罩 R＝隊伍色，G＝會反光的金屬；發光圖直接加上去。
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform sampler2D glow_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
uniform float glow_power = 1.6;

void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	float mask = texture(mask_tex, UV).r;
	ALBEDO = base * mix(vec3(1.0), team_color, mask);
	EMISSION = texture(glow_tex, UV).rgb * glow_power;
	ROUGHNESS = 0.9;
}
