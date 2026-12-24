shader_type spatial;
// 普攻的劍光：一片扇形的弧，亮的頭從一邊掃到另一邊，後面拖一截尾巴。UV.x 沿著揮的方向 0～1，UV.y 由內到外 0～1。
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 head_color : source_color = vec4(1.0, 0.96, 0.8, 1.0);
uniform vec4 tail_color : source_color = vec4(0.98, 0.64, 0.11, 1.0);
// 頭掃到哪（0～1，超過 1 是收尾）、尾巴多長。
uniform float sweep = 0.0;
uniform float tail : hint_range(0.05, 1.0) = 0.6;

void fragment() {
	float behind = (sweep - UV.x) / tail;
	float along = step(0.0, behind) * sqrt(clamp(1.0 - behind, 0.0, 1.0));
	// 外緣（劍尖）最亮，往內變薄；越舊的地方越細。
	float inner = mix(0.7, 0.15, along);
	float across = smoothstep(inner, inner + 0.12, UV.y) * (1.0 - smoothstep(0.93, 1.0, UV.y));
	ALBEDO = mix(tail_color.rgb, head_color.rgb, along);
	ALPHA = along * across * head_color.a;
}
