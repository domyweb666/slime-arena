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

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float dist = length(point);
	float edge = fwidth(dist) * 1.5;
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
