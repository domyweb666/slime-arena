// 地面圓形標記：外圈一條線＋裡面一塊半透明填色。
// 影子、瞄準圈、落點圈、震波都用這一個。貼在 2×2 的 PlaneMesh 上，用 scale 決定半徑。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 ring_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.15);
// 外圈線寬，占半徑的比例。
uniform float ring_width : hint_range(0.0, 1.0) = 0.08;
// 填色從圓心蓋到半徑的幾成（落點圈用它表示「快落地了」）。
uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
// 大於 0 時外圈變虛線，數字是虛線段數。
uniform float dash_count = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// 手繪風（平塗畫風的落點圈、瞄準圈、炸彈預告圈、必殺球腳下的圈；GroundRing.use_sketch() 打開）：
// 圈線改用手繪序列圖（assets/flat/vfx/ground-sketch，白色、橫排 SKETCH_FRAMES 格、循環），乘上 ring_color；
// 線的粗細、斷口照圖（ring_width、dash_count 不用），圈線外緣一樣在半徑上。填色是線裡面整片同一個透明度的硬邊圓。
uniform bool sketch = false;
uniform sampler2D sketch_texture : source_color, filter_linear, repeat_disable;
// 圖有幾格、每秒換幾格（8 = 每格 125 毫秒）。
const float SKETCH_FRAMES = 4.0;
const float SKETCH_RATE = 8.0;
// 圖上圈線外緣在半格寬的幾成（tools/art/draw_flat_vfx.py 的 ground_sketch 畫在 47／50）。
const float SKETCH_REACH = 0.94;
// 填色蓋到半徑的幾成（剛好壓在圈線底下）。
const float SKETCH_FILL_REACH = 0.93;

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float dist = length(point);
	float edge = fwidth(dist) * 1.5;
	if (sketch) {
		float frame = mod(floor(TIME * SKETCH_RATE), SKETCH_FRAMES);
		vec2 cell = vec2(0.5) + point * 0.5 * SKETCH_REACH;
		float line = texture(sketch_texture, vec2((frame + cell.x) / SKETCH_FRAMES, cell.y)).a;
		float fill_reach = min(fill_ratio, SKETCH_FILL_REACH);
		float sketch_fill = 1.0 - smoothstep(fill_reach - edge, fill_reach, dist);
		ALBEDO = mix(fill_color.rgb, ring_color.rgb, line);
		ALPHA = max(line * ring_color.a, sketch_fill * fill_color.a * (1.0 - line)) * opacity;
	} else {
	float inside = 1.0 - smoothstep(1.0 - edge, 1.0, dist);
	float ring = smoothstep(1.0 - ring_width - edge, 1.0 - ring_width, dist) * inside;
	if (dash_count > 0.5) {
		float around = atan(point.y, point.x) / TAU + 0.5;
		ring *= step(0.5, fract(around * dash_count));
	}
	float fill = (1.0 - smoothstep(fill_ratio - edge, fill_ratio, dist)) * inside;
	float ring_alpha = ring * ring_color.a;
	float fill_alpha = fill * fill_color.a * (1.0 - ring);
	ALBEDO = mix(fill_color.rgb, ring_color.rgb, ring);
	ALPHA = max(ring_alpha, fill_alpha) * opacity;
	}
}
