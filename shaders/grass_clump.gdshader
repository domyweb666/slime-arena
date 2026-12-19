// 新場景的堆疊草叢（GrassClump 長出來的網格）：顏色是頂點色（根深尖亮），明暗照 flat_common 兩階，兩面都畫。
// 葉子越高搖得越多（微風），每叢照自己在世界的位置錯開，不會整片一起擺。
shader_type spatial;
render_mode unshaded, cull_disabled;

// 明暗照平塗共用的 flat_common。
#include "res://shaders/flat_common.gdshaderinc"
// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

// 顏色往中間色收（1 = 頂點色原樣；方塊草叢用比較低的對比，整片接近同一個綠，不會一根根跳出來）。
uniform float tone_contrast = 1.0;
uniform vec3 tone_mid : source_color = vec3(0.1961, 0.5176, 0.3922);
uniform float sway_amount = 0.035;
uniform float sway_speed = 1.6;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.7 + origin.z * 0.5;
	float bend = VERTEX.y * VERTEX.y;
	VERTEX.x += sin(TIME * sway_speed + phase) * sway_amount * bend;
	VERTEX.z += cos(TIME * sway_speed * 0.8 + phase) * sway_amount * 0.5 * bend;
}

vec3 srgb_to_linear(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	vec3 base = mix(tone_mid, srgb_to_linear(COLOR.rgb), tone_contrast);
	vec3 normal = FRONT_FACING ? world_normal : -world_normal;
	ALBEDO = base * flat_band(normal);
}
