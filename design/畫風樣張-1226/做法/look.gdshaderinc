// look：1＝厚塗描邊 2＝漫畫 3＝羅馬壁畫
uniform int look = 1;
const vec3 SUN = vec3(-0.55, 0.79, -0.27);
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
vec3 srgb(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }
vec3 sat(vec3 c, float s) { return max(mix(vec3(luma(c)), c, s), vec3(0.0)); }
// 網點：45 度排列，amount 0～1 是黑的比例。
float halftone(vec2 frag, float height, float amount) {
	vec2 p = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * frag / (height / 720.0 * 5.0);
	vec2 q = fract(p) - 0.5;
	return 1.0 - smoothstep(amount * 0.62 - 0.08, amount * 0.62 + 0.08, length(q));
}
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// 壁畫的幾個顏色（sRGB）：墨黑、深褐、赭紅、陶土、米白。
vec3 fresco(float v) {
	vec3 a = vec3(0.110, 0.078, 0.070); vec3 b = vec3(0.330, 0.150, 0.105); vec3 c = vec3(0.640, 0.285, 0.165);
	vec3 d = vec3(0.835, 0.545, 0.335); vec3 e = vec3(0.945, 0.860, 0.700);
	return v < 0.16 ? a : v < 0.31 ? b : v < 0.47 ? c : v < 0.66 ? d : e;
}
