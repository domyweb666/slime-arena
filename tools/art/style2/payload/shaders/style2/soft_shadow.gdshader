shader_type spatial;
// 角色腳下的影子：貼地的一片，靠腳那頭濃、往外越來越淡，帶一點冷紫。一個角色一次繪製，不用即時陰影。
// 平面的 -X 端是腳、+X 端是影子伸出去的那頭（DropShadow.place 轉好方向）。
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 fill_color : source_color = vec4(0.03, 0.015, 0.06, 1.0);
uniform vec4 ring_color : source_color = vec4(0.0);
uniform float ring_width = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float along = p.x * 0.5 + 0.5;
	// 腳邊寬、中段是身體、末端收圓。
	float wide = mix(0.62, 0.86, smoothstep(0.1, 0.55, along));
	float body = 1.0 - smoothstep(0.25, 1.0, length(vec2((p.x - 0.02) / 0.98, p.y / wide)));
	float feet = exp(-dot(vec2(p.x + 0.42, p.y) * vec2(3.0, 2.1), vec2(p.x + 0.42, p.y) * vec2(3.0, 2.1)));
	ALBEDO = fill_color.rgb;
	ALPHA = clamp(body * mix(0.80, 0.55, along) + feet * 0.45, 0.0, 0.82) * opacity;
}
