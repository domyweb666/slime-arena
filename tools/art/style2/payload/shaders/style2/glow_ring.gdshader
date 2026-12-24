shader_type spatial;
// 玩家腳下的圈：一條細亮線、線內一圈往裡淡的柔光、慢慢轉的缺口。亮度相加，看得到底下的泥地。
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 fill_color : source_color = vec4(1.0);
uniform float ring_width = 0.08;
uniform float fill_ratio = 1.0;
uniform float opacity = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float around = atan(p.y, p.x);
	float line = exp(-pow((d - 0.80) / 0.030, 2.0));
	float halo = exp(-pow((d - 0.80) / 0.13, 2.0)) * 0.42;
	float inner = smoothstep(0.10, 0.80, d) * (1.0 - smoothstep(0.78, 0.84, d)) * 0.26;
	float notch = 0.72 + 0.28 * smoothstep(-0.3, 0.5, sin(around * 3.0 + TIME * 0.9));
	float edge = 1.0 - smoothstep(0.93, 1.0, d);
	ALBEDO = (mix(ring_color.rgb, vec3(1.0, 0.98, 0.85), 0.45) * line * notch * 1.25 + ring_color.rgb * (halo + inner)) * edge * opacity;
}
