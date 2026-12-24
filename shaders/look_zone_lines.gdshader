// 安全區（縮圈）的線，整體風格（水燈夜、木版畫、果凍玩具）用；原本的風格照舊用 zone_lines.gdshader，線的畫法跟那支一樣。
// 多的只有一件事：圈邊線、下一圈白線外面都包一圈深色（halo_color）。這幾個風格的地板有淺有深，白線要包邊才到哪都看得清楚。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 下一圈；半徑小於 0 表示目前沒有預告，不畫。
uniform vec2 next_center = vec2(0.0);
uniform float next_radius = -1.0;
uniform vec4 edge_color : source_color = vec4(0.875, 0.243, 0.137, 1.0);
uniform vec4 next_edge_color : source_color = vec4(1.0, 1.0, 1.0, 0.9);
// 邊緣亮線、下一圈白線的寬度（公尺）。
uniform float edge_width = 0.16;
uniform float next_edge_width = 0.12;
// 兩條線外面包的深色，每邊多寬（公尺）。
uniform vec4 halo_color : source_color = vec4(0.1, 0.1, 0.2, 0.9);
uniform float halo_width = 0.07;
// 手繪風（木版畫打開）。
uniform bool sketch = false;

// 每秒重畫幾次（跟 ring.gdshader 的 SKETCH_RATE 一樣，8 = 每格 125 毫秒）。
const float SKETCH_RATE = 8.0;
// 線往裡往外歪最多線寬的幾成。圈的平均半徑不變（起伏是幾個正弦波相加，繞一圈平均是 0）。
const float SKETCH_WOBBLE = 0.3;
// 線的粗細在原本線寬的幾成之間變。最細的半寬（0.75 × 0.5）要大於 SKETCH_WOBBLE，
// 圈的真正邊界才一直壓在紅線底下，深紅與地板的交界不會露出來。
const float SKETCH_THIN = 0.75;
const float SKETCH_THICK = 1.3;
// 起伏一個波大約幾公尺長（三層：大彎、中彎、小抖）。
const vec3 SKETCH_WAVE_LENGTHS = vec3(5.5, 2.3, 0.9);
const vec3 SKETCH_WAVE_WEIGHTS = vec3(0.5, 0.3, 0.2);
// 白線的斷口：幾個、每個多長（公尺）。紅線不斷（斷了會露出交界）。
const int SKETCH_GAPS = 2;
const float SKETCH_GAP_LENGTH = 0.35;

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

float ring(float dist, float r, float width, float soft) {
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + soft, abs(dist - r));
}

// 0 到 1 的亂數。
float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// 繞一圈剛好接得起來的波：波數取整數，起點每次重畫都重抽。
float wave(float angle, float r, float wave_length, float seed) {
	float count = max(round(TAU * r / wave_length), 2.0);
	return sin(angle * count + hash(seed) * TAU);
}

// 手繪線：offset 是這一點到圓心的向量，r 是圈的半徑，seed 每條線、每次重畫都不同。extra 是線外面再加寬幾公尺（畫包邊用，歪法不變）。回傳這一點有沒有線（0 或 1，邊緣只留一個像素的抗鋸齒）。
float sketch_ring(vec2 offset, float r, float width, float extra, float seed, int gaps) {
	float dist = length(offset);
	float pixel = fwidth(dist);
	float angle = atan(offset.y, offset.x);
	float wobble = wave(angle, r, SKETCH_WAVE_LENGTHS.x, seed + 1.0) * SKETCH_WAVE_WEIGHTS.x
		+ wave(angle, r, SKETCH_WAVE_LENGTHS.y, seed + 2.0) * SKETCH_WAVE_WEIGHTS.y
		+ wave(angle, r, SKETCH_WAVE_LENGTHS.z, seed + 3.0) * SKETCH_WAVE_WEIGHTS.z;
	float thickness = mix(SKETCH_THIN, SKETCH_THICK, wave(angle, r, SKETCH_WAVE_LENGTHS.y * 1.7, seed + 4.0) * 0.5 + 0.5);
	float half_width = width * 0.5 * thickness + extra;
	float line = clamp((half_width - abs(dist - r - wobble * width * SKETCH_WOBBLE)) / pixel + 0.5, 0.0, 1.0);
	for (int i = 0; i < gaps; i++) {
		float gap_angle = hash(seed + 10.0 + float(i)) * TAU - PI;
		// 沿著圈線量，這一點離斷口中心幾公尺（角度差繞回 -PI 到 PI）。
		float along = abs(mod(angle - gap_angle + PI, TAU) - PI) * r;
		line *= clamp((along - SKETCH_GAP_LENGTH * 0.5) / pixel + 0.5, 0.0, 1.0);
	}
	return line;
}

// 一條圈線：x = 線本身、y = 連外面那圈深色。
vec2 zone_line(vec2 offset, float r, float width, float seed, int gaps) {
	if (sketch) {
		return vec2(sketch_ring(offset, r, width, 0.0, seed, gaps), sketch_ring(offset, r, width, halo_width, seed, gaps));
	}
	float dist = length(offset);
	float soft = fwidth(dist) * 1.5;
	return vec2(ring(dist, r, width, soft), ring(dist, r, width + halo_width * 2.0, soft));
}

void fragment() {
	float seed = floor(TIME * SKETCH_RATE);
	vec2 edge = zone_line(flat_position - zone_center, zone_radius, edge_width, seed, 0);
	vec3 color = mix(halo_color.rgb, edge_color.rgb, edge.x);
	float alpha = max(edge.x * edge_color.a, edge.y * halo_color.a);
	if (next_radius > 0.0) {
		vec2 next = zone_line(flat_position - next_center, next_radius, next_edge_width, seed + 50.0, SKETCH_GAPS);
		color = mix(color, mix(halo_color.rgb, next_edge_color.rgb, next.x), next.y);
		alpha = max(alpha, max(next.x * next_edge_color.a, next.y * halo_color.a));
	}
	ALBEDO = color;
	ALPHA = alpha;
}
