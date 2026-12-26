shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "look.gdshaderinc"
#include "res://shaders/style2/hero_light.gdshaderinc"
uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform sampler2D glow_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
uniform float dim = 1.0;
void fragment() {
	vec3 base = texture(base_tex, UV).rgb;
	vec3 mask = texture(mask_tex, UV).rgb;
	float gloss = max(mask.g - mask.b, 0.0);
	vec3 albedo = base * mix(vec3(1.0), team_color, mask.r) * dim;
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 v = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	float key = dot(n, SUN);
	float fres = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	float spec = pow(clamp(dot(n, normalize(SUN + v)), 0.0, 1.0), 18.0) * gloss;
	vec3 glow = texture(glow_tex, UV).rgb;
	if (look == 1) {
		vec3 lit = hero_light(sat(albedo, mix(1.04, 1.30, mask.r)) * 1.28, gloss, NORMAL, VIEW, INV_VIEW_MATRIX);
		float rim = smoothstep(0.50, 0.72, fres) * smoothstep(-0.25, 0.35, key);
		ALBEDO = lit + (albedo * 0.8 + 0.16) * vec3(1.0, 0.86, 0.58) * rim * 0.85 + glow;
	} else if (look == 2) {
		vec3 flat_c = sat(albedo, mix(1.18, 1.5, mask.r)) * 2.3;
		float mid = smoothstep(0.10, 0.14, key);
		float dark = smoothstep(-0.38, -0.34, key);
		vec3 shade = mix(vec3(0.25, 0.22, 0.42), mix(vec3(0.55, 0.47, 0.68), vec3(1.0), mid), dark);
		float dots = mix(1.0, mix(0.72, 1.0, halftone(FRAGCOORD.xy, VIEWPORT_SIZE.y, 0.55)), (1.0 - mid) * dark);
		ALBEDO = flat_c * shade * dots + step(0.45, spec) * vec3(0.9) + glow;
	} else {
		float value = (luma(srgb(albedo * 1.7)) + gloss * 0.30) * mix(0.62, 1.12, smoothstep(-0.02, 0.06, key));
		vec3 paint = fresco(clamp(value - 0.03, 0.0, 0.99));
		vec3 team = srgb(sat(team_color, 0.95)) * mix(0.62, 1.05, smoothstep(-0.02, 0.06, key));
		paint = mix(paint, team, step(0.35, mask.r));
		paint = mix(paint, vec3(0.97, 0.90, 0.74), step(0.40, spec));
		ALBEDO = lin(paint) + glow * 0.7;
	}
}
