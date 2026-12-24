shader_type spatial;
// 火盆的火：一片永遠面向鏡頭的光，火舌用雜訊往上捲，外面一圈柔光。亮度相加，不會蓋住後面的東西。
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME * 0.55 + seed;
	float n = texture(noise_tex, vec2(p.x * 0.10 + seed, p.y * 0.13 - t * 0.55)).a;
	float m = texture(noise_tex, vec2(p.x * 0.22 - seed, p.y * 0.20 - t * 0.85)).a;
	float y = (p.y - 0.22) / 0.72;
	float bend = (n - 0.45) * 1.1 * clamp(y, 0.0, 1.0);
	float wide = 0.40 * pow(clamp(1.0 - y, 0.0, 1.0), 0.75) * smoothstep(-0.16, 0.10, y);
	float body = clamp(1.0 - abs(p.x + bend) / max(wide, 0.001), 0.0, 1.0);
	float heat = body * (0.70 + 0.9 * m) * step(0.001, wide) - clamp(y, 0.0, 1.0) * 0.30;
	vec3 flame = vec3(1.0, 0.20, 0.03) * smoothstep(0.02, 0.35, heat) + vec3(0.6, 0.62, 0.08) * smoothstep(0.28, 0.65, heat) + vec3(0.2, 0.5, 0.55) * smoothstep(0.62, 1.0, heat);
	float glow = exp(-dot(p - vec2(0.0, 0.42), p - vec2(0.0, 0.42)) * 6.5) * (0.85 + 0.25 * sin(TIME * 11.0 + seed * 9.0));
	glow *= smoothstep(1.0, 0.6, max(abs(p.x), abs(p.y * 2.0 - 1.0)));
	ALBEDO = flame + vec3(0.62, 0.22, 0.05) * glow;
}
