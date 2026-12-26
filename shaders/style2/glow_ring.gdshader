shader_type spatial;
// 角色腳下的圈：刷在地上的一圈顏料，切成三段慢慢轉，內外深色描邊，不發光。
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/ground_paint.gdshaderinc"

uniform vec4 ring_color : source_color = vec4(1.0);
uniform vec4 fill_color : source_color = vec4(1.0);
uniform float ring_width = 0.08;
uniform float fill_ratio = 1.0;
uniform float opacity = 1.0;

const float MIDDLE = 0.84;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float turn = atan(p.y, p.x) / TAU * 3.0 + TIME * 0.12;
	float soft = fwidth(d);
	float cut = abs(fract(turn) - 0.5);
	float wide = max(ring_width * 0.5 * mix(0.8, 1.2, paint_noise(p * 6.0)), soft);
	float off = abs(d - MIDDLE);
	float line = (1.0 - smoothstep(wide - soft, wide, off)) * (1.0 - step(0.42, cut));
	float ink = (1.0 - smoothstep(wide + 0.045 - soft, wide + 0.045, off)) * (1.0 - step(0.445, cut));
	vec3 tone = paint_tone(ring_color.rgb);
	ALBEDO = mix(tone * 0.16, tone, line);
	ALPHA = max(line * 0.95, ink * 0.6) * ring_color.a * opacity;
}
