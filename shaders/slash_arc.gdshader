shader_type spatial;
// 普攻的劍光：一片月牙形的光，頭從一邊掃到另一邊，後面拖一截越來越細、越來越淡的尾巴。
// 刃緣近白、往裡轉成隊伍色，再淡到沒有。亮度相加，看得到後面的人。UV.x 沿著揮的方向 0～1，UV.y 由內到外 0～1。
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 edge_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 body_color : source_color = vec4(0.98, 0.64, 0.11, 1.0);
// 頭掃到哪（0～1，超過 1 是收尾）、尾巴多長、月牙最厚的地方佔幾成。
uniform float sweep = 0.0;
uniform float tail : hint_range(0.05, 1.0) = 0.6;
uniform float thickness : hint_range(0.1, 1.0) = 0.5;

void fragment() {
	float behind = (sweep - UV.x) / tail;
	float inside = smoothstep(-0.04, 0.03, behind) * (1.0 - smoothstep(0.75, 1.0, behind));
	float swell = pow(clamp(1.0 - behind, 0.0, 1.0), 0.6) * smoothstep(-0.06, 0.12, behind);
	float band = max(thickness * swell * 1.15, 0.001);
	float depth = clamp((1.0 - UV.y) / band, 0.0, 1.0);
	float fade = pow(clamp(1.0 - behind, 0.0, 1.0), 1.1);
	// 沿著掃的方向幾道細紋，像刀刃刮過空氣。
	float streak = 0.72 + 0.28 * sin(depth * 26.0 + behind * 3.0);
	float outer = smoothstep(0.0, 0.05, 1.0 - UV.y);
	float hot = exp(-pow((depth - 0.10) / 0.10, 2.0));
	float soft = pow(1.0 - depth, 1.6) * streak;
	vec3 tint = mix(body_color.rgb, vec3(1.0, 0.82, 0.5), 0.30);
	ALBEDO = (edge_color.rgb * hot * 1.25 + tint * soft * 0.85) * inside * fade * outer;
}
