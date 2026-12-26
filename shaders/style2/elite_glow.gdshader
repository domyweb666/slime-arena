shader_type spatial;
// 菁英招式的警示與特效（EliteVfx 畫的三角形）：顏色從頂點來，UV2.x 分三種畫法，UV 是離邊多遠。
// 0 填色：兩階的顏料，慢慢動的粗斜紋。1 光帶：UV.x 橫跨 -1～1，中間一條亮線、兩側的光淡掉。
// 2 實體的邊線（警示的界線）：色線剛好 CORE 寬，外面一道深色描邊，不發光，界線才看得準。
// 顏色是預乘的：底下先壓暗再加光，泥地、草皮、石板上紅都是紅。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// 界線的亮線占整條帶子寬度的幾成（EliteVfx.HALO 的倒數）。
#include "res://shaders/ground_paint.gdshaderinc"

const float CORE = 0.25;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x);
	vec3 tint = COLOR.rgb;
	float strength = COLOR.a;
	if (UV2.x < 0.5) {
		// 地上的紅片：靠邊濃，斜紋慢慢動，看得出是「正在發生」。
		float stripe = mix(0.82, 1.0, step(0.0, sin((at.x + at.z) * 7.0 - TIME * 5.0)));
		float body = strength * mix(0.78, 1.12, step(0.62, x + (paint_noise(at.xz * 3.2) - 0.5) * 0.25)) * stripe;
		ALBEDO = paint_tone(tint) * body;
		ALPHA = clamp(body * 1.05, 0.0, 0.8);
	} else if (UV2.x < 1.5) {
		float core = exp(-pow(x / 0.20, 2.0));
		float glow = pow(1.0 - x, 2.2);
		ALBEDO = (tint * (glow * 0.8 + core * 0.6) + mix(tint, vec3(1.0, 0.97, 0.88), 0.55) * core * 0.7) * strength;
		ALPHA = clamp((glow * 0.22 + core * 0.45) * strength, 0.0, 1.0);
	} else {
		float soft = fwidth(UV.x);
		float core = 1.0 - smoothstep(CORE - soft, CORE + soft, x);
		float ink = (1.0 - smoothstep(CORE * 1.7 - soft, CORE * 1.7 + soft, x)) * 0.6;
		ALBEDO = paint_tone(tint) * mix(0.16 * ink, 0.95, core) * strength;
		ALPHA = max(core * 0.95, ink) * strength;
	}
}
