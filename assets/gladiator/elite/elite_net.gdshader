shader_type spatial;
// 飛出去的網、罩在身上的網：遮罩 B 是格子裡的洞，挖掉。
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;

void fragment() {
	if (texture(mask_tex, UV).b > 0.5) {
		discard;
	}
	ALBEDO = texture(base_tex, UV).rgb;
	ROUGHNESS = 0.9;
}
