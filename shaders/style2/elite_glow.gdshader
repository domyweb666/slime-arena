shader_type spatial;
// 菁英招式的警示與特效（EliteVfx 畫的三角形）：顏色從頂點來，UV2.x 分三種畫法，UV 是離邊多遠。
// 0 填色：中間淡、靠邊濃，慢慢往外流的細紋。1 光帶：UV.x 橫跨 -1～1，中間一條亮線、兩側的光淡掉。
// 2 實體的邊線（警示的界線）：亮線剛好 CORE 寬，外面的光很淡，界線才看得準。
// 顏色是預乘的：底下先壓暗再加光，泥地、草皮、石板上紅都是紅。
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// 界線的亮線占整條帶子寬度的幾成（EliteVfx.HALO 的倒數）。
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
		float stripe = 0.86 + 0.14 * sin((at.x + at.z) * 7.0 - TIME * 5.0);
		float body = strength * mix(0.72, 1.15, x) * stripe;
		ALBEDO = tint * body;
		ALPHA = clamp(body * 1.05, 0.0, 0.8);
	} else if (UV2.x < 1.5) {
		float core = exp(-pow(x / 0.20, 2.0));
		float glow = pow(1.0 - x, 2.2);
		ALBEDO = (tint * (glow * 0.8 + core * 0.6) + mix(tint, vec3(1.0, 0.97, 0.88), 0.55) * core * 0.7) * strength;
		ALPHA = clamp((glow * 0.22 + core * 0.45) * strength, 0.0, 1.0);
	} else {
		float soft = fwidth(UV.x);
		float core = 1.0 - smoothstep(CORE - soft, CORE + soft, x);
		float glow = pow(1.0 - x, 2.6);
		float flow = 0.85 + 0.15 * sin((at.x - at.z) * 4.0 + TIME * 6.0);
		ALBEDO = (tint * (core * 0.95 + glow * 0.75 * flow) + vec3(1.0, 0.62, 0.40) * core * 0.26 * flow) * strength;
		ALPHA = clamp(core * 0.95 + glow * 0.40, 0.0, 1.0) * strength;
	}
}
