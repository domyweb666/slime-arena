shader_type spatial;
// 普攻的劍光：一片月牙形的硬邊色塊，頭從一邊掃到另一邊，後面拖一截越來越細的尾巴。
// 外緣是亮的劍刃、裡面是隊伍色，內外兩側各描一條深色邊，沙地是什麼顏色都看得清楚。UV.x 沿著揮的方向 0～1，UV.y 由內到外 0～1。
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 edge_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 body_color : source_color = vec4(0.98, 0.64, 0.11, 1.0);
uniform vec4 ink_color : source_color = vec4(0.12, 0.06, 0.03, 1.0);
// 頭掃到哪（0～1，超過 1 是收尾）、尾巴多長、月牙最厚的地方佔幾成、描邊多粗。
uniform float sweep = 0.0;
uniform float tail : hint_range(0.05, 1.0) = 0.6;
uniform float thickness : hint_range(0.1, 1.0) = 0.5;
uniform float ink : hint_range(0.0, 0.3) = 0.075;

void fragment() {
	float behind = (sweep - UV.x) / tail;
	float inside = step(0.0, behind) * step(behind, 1.0);
	// 月牙：頭附近最厚，往尾巴收尖；頭那一側也收圓。
	float swell = pow(clamp(1.0 - behind, 0.0, 1.0), 0.6) * smoothstep(-0.06, 0.12, behind);
	float inner = 1.0 - thickness * swell;
	float band = 1.0 - inner;
	float from_outer = 1.0 - UV.y;
	float from_inner = UV.y - inner;
	float solid = inside * step(0.0, from_inner) * step(0.02, band);
	float line = min(ink, band * 0.35);
	float is_ink = max(step(from_outer, line), step(from_inner, line));
	float is_edge = step(from_outer, line + (band - line * 2.0) * 0.55);
	ALBEDO = mix(mix(body_color.rgb, edge_color.rgb, is_edge), ink_color.rgb, is_ink);
	// 隊伍色那一半透一點，看得到後面的人。
	ALPHA = solid * mix(mix(0.72, 0.96, is_edge), 0.9, is_ink);
}
