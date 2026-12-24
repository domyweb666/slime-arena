// 新三個風格自己腳下的標記：半透明圓盤、粗的外環、環外面的描邊或光，一片板子畫完（原本要疊兩片）。
// 圈的半徑在板子的 ring_at 處，外面留給光暈。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 edge_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.3);
uniform vec4 glow_color : source_color = vec4(0.0);
uniform float ring_at = 0.8;
// 都是占圈半徑的比例：外環半寬、描邊半寬（含外環）、光暈半寬。
uniform float ring_half = 0.07;
uniform float edge_half = 0.12;
uniform float glow_half = 0.25;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void over(inout vec4 under, vec4 top) {
	float alpha = top.a + under.a * (1.0 - top.a);
	under = vec4(mix(under.rgb, top.rgb, alpha > 0.0 ? top.a / alpha : 0.0), alpha);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0) / ring_at;
	float e = fwidth(d);
	float off = abs(d - 1.0);
	vec4 paint = vec4(fill_color.rgb, fill_color.a * (1.0 - smoothstep(1.0 - e, 1.0, d)));
	float glow = clamp(1.0 - off / glow_half, 0.0, 1.0);
	over(paint, vec4(glow_color.rgb, glow_color.a * glow * glow));
	over(paint, vec4(edge_color.rgb, edge_color.a * (1.0 - smoothstep(edge_half - e, edge_half, off))));
	over(paint, vec4(ring_color.rgb, ring_color.a * (1.0 - smoothstep(ring_half - e, ring_half, off))));
	ALBEDO = paint.rgb;
	ALPHA = paint.a * opacity;
}
