shader_type spatial;
// 機關的木頭與石頭（尖刺牆的木樁、深坑的收邊）：顏色在頂點色，跟角色吃同一套光，再刷上一條一條的木紋。描邊接在 next_pass。
// UV：x 是繞一圈（或寬）的位置、y 是順著木頭走幾公尺。頂點色的 a 是木紋多重（石頭是 0）。
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://shaders/style2/hero_light.gdshaderinc"
#include "res://shaders/ground_paint.gdshaderinc"

void fragment() {
	// 大塊的筆觸加細長的木紋，分成幾階才像抹上去的。
	float stroke = paint_noise(vec2(UV.x * 9.0, UV.y * 1.6));
	float line = paint_noise(vec2(UV.x * 26.0, UV.y * 2.4 + 5.0));
	float grain = floor((stroke * 0.55 + line * 0.45) * 4.0) / 3.0 - 0.5;
	vec3 base = COLOR.rgb * (1.0 + grain * 0.62 * COLOR.a);
	ALBEDO = hero_light(base, 0.0, NORMAL, VIEW, INV_VIEW_MATRIX);
}
