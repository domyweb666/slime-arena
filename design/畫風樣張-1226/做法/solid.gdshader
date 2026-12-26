shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "look.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(tex, UV).rgb * COLOR.rgb;
	if (look == 1) {
		// 場地退後：淡一點、暗一點、偏冷一點，角色才會跳出來。
		ALBEDO = sat(c, 0.86) * vec3(0.86, 0.90, 0.98);
	} else if (look == 2) {
		vec3 s = srgb(c);
		float v = max(luma(s), 0.02);
		float band = v < 0.17 ? 0.10 : v < 0.31 ? 0.27 : v < 0.45 ? 0.50 : 0.76;
		ALBEDO = lin(clamp(sat(s, 1.2) * vec3(0.96, 0.98, 1.10) * band / v, vec3(0.0), vec3(1.0)));
	} else {
		vec3 s = srgb(c);
		float v = luma(s);
		vec3 paint = v < 0.15 ? vec3(0.120, 0.085, 0.075) : v < 0.29 ? vec3(0.270, 0.165, 0.125) : v < 0.44 ? vec3(0.430, 0.265, 0.190) : v < 0.60 ? vec3(0.600, 0.410, 0.290) : vec3(0.80, 0.665, 0.500);
		// 草木留一個橄欖黑綠，旗子留紅。
		float green = smoothstep(0.02, 0.07, s.g - max(s.r, s.b));
		paint = mix(paint, v < 0.22 ? vec3(0.125, 0.135, 0.095) : v < 0.36 ? vec3(0.255, 0.265, 0.165) : vec3(0.42, 0.41, 0.25), step(0.5, green));
		paint = mix(paint, vec3(0.60, 0.13, 0.09) * (v < 0.22 ? 0.72 : 1.0), step(0.30, s.r - max(s.g, s.b)));
		ALBEDO = lin(paint * (0.94 + 0.12 * noise2(world.xz * 3.0 + world.y * 5.0)));
	}
}
