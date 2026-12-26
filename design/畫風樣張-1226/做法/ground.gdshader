shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "look.gdshaderinc"
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
// 轉過角度疊四層再推歪，灰泥剝落的邊才是自然的，不會一格一格。
float flow(vec2 p) {
	mat2 turn = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	p += 0.8 * vec2(noise2(p * 1.1 + 5.0), noise2(turn * p * 1.1 + 9.0));
	float sum = 0.0; float w = 0.5;
	for (int i = 0; i < 4; i++) { sum += noise2(p * 0.55) * w; p = turn * p * 2.1 + 3.7; w *= 0.5; }
	return sum / 0.9375;
}

void fragment() {
	vec4 light = texture(light_tex, UV);
	vec2 wave = vec2(sin(at.y * 0.61 + 1.7 * sin(at.x * 0.37)), sin(at.x * 0.53 + 1.9 * sin(at.y * 0.41 + 2.0)));
	vec4 dirt = texture(dirt_tex, at * 0.13);
	vec4 grass = texture(grass_tex, at * 0.20 + wave * 0.05);
	float need = 1.0 - light.a * 1.15;
	float height = smoothstep(0.01, 0.05, light.a);
	vec3 mean_dirt = textureLod(dirt_tex, at * 0.13, 10.0).rgb;
	if (look == 1) {
		float over = smoothstep(need - 0.02, need + 0.08, grass.a) * height;
		vec3 soil = mix(mean_dirt, dirt.rgb, 0.55) * (1.0 - 0.5 * smoothstep(0.05, 0.75, light.a));
		soil = mix(soil, soil * vec3(1.18, 1.08, 0.94), smoothstep(-0.3, 0.5, (wave.x + wave.y) * 0.5));
		vec3 c = mix(sat(soil, 0.88) * vec3(1.62, 1.50, 1.36), sat(grass.rgb, 0.78) * vec3(0.88, 0.92, 0.95), over);
		ALBEDO = c * light.rgb * 2.0;
	} else if (look == 2) {
		float over = smoothstep(need + 0.02, need + 0.05, grass.a) * height;
		float edge = (smoothstep(need - 0.06, need - 0.03, grass.a) * height) - over;
		vec3 soil = mix(mean_dirt, dirt.rgb, 0.45) * vec3(2.75, 2.25, 1.45);
		vec3 c = mix(soil, sat(grass.rgb, 1.05) * 1.7, over);
		c = mix(c, c * 0.35, clamp(edge, 0.0, 1.0));
		float shade = luma(light.rgb) * 2.0;
		float lit = smoothstep(0.70, 0.74, shade);
		ALBEDO = c * mix(0.62, 1.0, lit) * mix(mix(0.78, 1.0, halftone(FRAGCOORD.xy, VIEWPORT_SIZE.y, 0.5)), 1.0, lit);
	} else {
		float over = smoothstep(need + 0.0, need + 0.03, grass.a) * height;
		float patches = flow(at);
		vec3 plaster = mix(vec3(0.815, 0.600, 0.400), vec3(0.870, 0.690, 0.490), smoothstep(0.44, 0.50, patches));
		plaster = mix(plaster, vec3(0.735, 0.480, 0.310), smoothstep(0.665, 0.675, patches));
		vec3 g = mix(vec3(0.255, 0.265, 0.165), vec3(0.42, 0.41, 0.25), step(0.10, luma(grass.rgb)));
		vec3 c = mix(plaster, g, over);
		c *= mix(0.78, 1.0, smoothstep(0.62, 0.68, luma(light.rgb) * 2.0));
		// 灰泥的細顆粒與裂紋。
		c *= 0.94 + 0.10 * noise2(at * 28.0);
		float crack = abs(noise2(at * 0.9 + 3.0) - 0.5 + (noise2(at * 5.0) - 0.5) * 0.10);
		c *= mix(0.80, 1.0, smoothstep(0.002, 0.010, crack + (1.0 - over) * 0.0));
		ALBEDO = lin(c);
	}
}
