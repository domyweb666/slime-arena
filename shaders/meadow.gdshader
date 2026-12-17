// 新場景牆外的草地（平塗）：一片素色草綠，上面幾塊硬邊的亮色草皮斑，牆腳下一圈深色（牆的影子），邊緣有一點起伏。
// 不吃燈光；花紋照世界座標算，地面多大都接得起來。
shader_type spatial;
render_mode unshaded;

uniform vec3 base_color : source_color = vec3(0.6, 0.75, 0.42);
uniform vec3 light_color : source_color = vec3(0.68, 0.81, 0.48);
uniform vec3 dark_color : source_color = vec3(0.5, 0.66, 0.35);
// 牆的外面離中心多遠（公尺）、牆腳深色那圈多寬。
uniform float inner_half = 9.0;
uniform float rim_width = 0.45;
// 亮色草皮斑的多寡（越大越少）。
uniform float patch_threshold = 0.42;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float n = sin(p.x * 0.42 + sin(p.y * 0.31) * 1.7) * sin(p.y * 0.37 + sin(p.x * 0.27) * 1.3);
	n += 0.35 * sin(p.x * 1.1 + p.y * 0.7);
	vec3 color = n > patch_threshold ? light_color : base_color;
	float out_dist = max(abs(p.x), abs(p.y)) - inner_half;
	float along = abs(p.x) > abs(p.y) ? p.y : p.x;
	float rim = rim_width + 0.12 * sin(along * 1.3) + 0.08 * sin(along * 3.1);
	if (out_dist < rim) {
		color = dark_color;
	}
	ALBEDO = color;
}
