shader_type spatial;
// 飛出去的網、罩在身上的網：遮罩 B 是格子裡的洞，挖掉。
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;

void fragment() {
	if (texture(mask_tex, UV).b > 0.5) {
		discard;
	}
	ALBEDO = hero_light(texture(base_tex, UV).rgb, 0.0, NORMAL, VIEW, INV_VIEW_MATRIX);
}
