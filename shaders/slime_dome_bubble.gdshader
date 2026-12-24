// 新三個風格的果凍護盾：正對鏡頭的一顆泡泡，中間很淡、邊緣一圈亮，左上一道反光，看得清楚裡面的史萊姆。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://shaders/slime_dome.gdshaderinc"

uniform vec4 fill_color : source_color = vec4(0.6, 0.85, 1.0, 0.12);
uniform vec4 glow_color : source_color = vec4(0.6, 0.85, 1.0, 0.5);
uniform vec4 rim_color : source_color = vec4(1.0);
// 最外圈再包一條描邊（木版畫的墨線），不要就給透明。
uniform vec4 ink_color : source_color = vec4(0.0);
uniform float rim_width = 0.045;
uniform float ink_width = 0.05;
// 往內暈開多寬；0 就是硬邊。
uniform float glow_width = 0.3;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	VERTEX = center + vec3(VERTEX.xy * size, 0.0);
	POSITION = dome_clip(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, 0.65);
}

void over(inout vec4 under, vec4 top) {
	float alpha = top.a + under.a * (1.0 - top.a);
	under = vec4(mix(under.rgb, top.rgb, alpha > 0.0 ? top.a / alpha : 0.0), alpha);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float e = fwidth(d);
	float disc = 1.0 - smoothstep(1.0 - e, 1.0, d);
	float rim_out = 1.0 - ink_width;
	float rim_in = rim_out - rim_width;
	vec4 paint = fill_color;
	over(paint, vec4(glow_color.rgb, glow_color.a * pow(smoothstep(1.0 - glow_width - ink_width, rim_out, d), 2.0)));
	over(paint, vec4(rim_color.rgb, rim_color.a * smoothstep(rim_in - e, rim_in, d)));
	over(paint, vec4(ink_color.rgb, ink_color.a * smoothstep(rim_out - e, rim_out, d)));
	// 左上的反光：一段弧加一點。
	float around = atan(-p.y, p.x);
	float arc = 1.0 - smoothstep(0.0, e * 1.5, abs(d - 0.8) - 0.035 * (1.0 - pow(abs(around - 2.35) / 0.5, 2.0)));
	arc *= step(abs(around - 2.35), 0.5);
	float dot_shape = 1.0 - smoothstep(0.045 - e, 0.045, length(p - vec2(-0.76, -0.2)));
	over(paint, vec4(rim_color.rgb, 0.85 * max(arc, dot_shape)));
	ALBEDO = paint.rgb;
	ALPHA = paint.a * disc;
}
