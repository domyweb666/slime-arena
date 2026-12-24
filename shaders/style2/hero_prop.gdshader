shader_type spatial;
// 場上的小東西（炸彈的鐵球、技能書的書皮）：跟角色吃同一套光，才像同一個世界的。gloss 是金屬感，heat 是燒紅。
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.3);
uniform float gloss : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	// 一點敲打過的深淺，才不會像塑膠。
	float dent = sin(local.x * 23.0 + sin(local.y * 17.0) * 2.0) * sin(local.z * 19.0 + local.y * 11.0);
	vec3 base = albedo * (1.0 + 0.16 * dent);
	vec3 lit = hero_light(base, gloss, NORMAL, VIEW, INV_VIEW_MATRIX);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	ALBEDO = lit + vec3(1.0, 0.30, 0.05) * heat * (0.35 + rim * 1.4);
}
