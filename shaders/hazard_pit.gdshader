shader_type spatial;
// 深坑裡面：坑壁一層一層的土，越往下越暗，底下幾乎全黑。不吃燈，亮暗照高度畫死，才一眼看得出有多深。
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://shaders/ground_paint.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.62, 0.42, 0.26);
uniform vec3 low_color : source_color = vec3(0.30, 0.17, 0.14);
uniform vec3 dark_color : source_color = vec3(0.035, 0.022, 0.040);
// 坑多深（公尺）。
uniform float depth = 3.2;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float down = clamp(-at.y / depth, 0.0, 1.0);
	float around = atan(at.z, at.x);
	// 接縫在正下方那一點，鏡頭看不到那面牆。
	around = mod(around + 4.712389, 6.2831853);
	float wave = paint_noise(vec2(around * 2.2, at.y * 1.1)) * 0.34;
	float layer = floor((-at.y + wave) * 3.2);
	float tone = paint_hash(vec2(layer, 3.7));
	float blot = floor(paint_noise(vec2(around * 7.0, at.y * 5.0)) * 3.0) / 2.0;
	vec3 earth = mix(top_color, low_color, smoothstep(0.0, 0.55, down)) * mix(0.74, 1.14, tone) * mix(0.86, 1.12, blot);
	// 光從左上來：右下那一面照得到，左上那一面背光。
	float lit = dot(normalize(at.xz + vec2(0.0001)), vec2(0.90, 0.44)) * 0.5 + 0.5;
	earth *= mix(0.62, 1.10, lit);
	// 收邊底下一道影子，再往下慢慢全黑。
	earth *= mix(0.45, 1.0, smoothstep(0.02, 0.32, -at.y));
	ALBEDO = mix(earth, dark_color, smoothstep(0.08, 0.80, down));
}
