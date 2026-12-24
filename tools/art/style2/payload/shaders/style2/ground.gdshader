shader_type spatial;
// 風格二的地面：兩張可接續的地磚（泥、草，alpha＝高度）加一張光影圖（rgb＝乘上去的光，0.5＝不變；a＝草長多高）。
// 草從哪裡長出來由草磚的高度決定，邊緣就是一根一根的草尖。不吃燈，影子已經畫在光影圖裡。
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
// 每公尺重複幾次。
uniform float dirt_scale = 0.19;
uniform float grass_scale = 0.24;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 light = texture(light_tex, UV);
	vec4 dirt = texture(dirt_tex, at * dirt_scale);
	vec4 grass = texture(grass_tex, at * grass_scale);
	float need = 1.0 - light.a * 1.15;
	float over = smoothstep(need - 0.02, need + 0.10, grass.a) * smoothstep(0.01, 0.05, light.a);
	// 草根旁的泥比較暗，草看起來才有厚度。
	vec3 soil = dirt.rgb * (1.0 - 0.55 * smoothstep(0.05, 0.75, light.a));
	ALBEDO = mix(soil, grass.rgb, over) * light.rgb * 2.0;
}
