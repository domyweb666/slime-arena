shader_type spatial;
// 風格二的地面：兩張可接續的地磚（泥、第二張是草或石板，alpha＝高度）加一張光影圖（rgb＝乘上去的光，0.5＝不變；a＝第二張露出多少）。
// 第二張從哪裡露出來由它自己的高度決定：草的邊緣就是一根一根的草尖，石板是沙先從縫裡冒出來。不吃燈，影子已經畫在光影圖裡。
// 泥磚取兩次（轉一個角度、大小不同）再用不規則的大塊交錯，看不出一格一格重複。
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
// 每公尺重複幾次。
uniform float dirt_scale = 0.19;
uniform float grass_scale = 0.24;
// 第二張旁邊的泥壓暗幾成（草要厚、石板不用）。
uniform float soil_shade = 0.55;
// 第二張推歪多少（草要、石板不要，不然石板會變彎）。
uniform float second_warp = 0.05;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 light = texture(light_tex, UV);
	// 慢慢起伏的大塊，沒有週期感；一邊拿來混兩次泥，一邊把第二張推歪，草皮才不會排成方格。
	vec2 wave = vec2(sin(at.y * 0.61 + 1.7 * sin(at.x * 0.37)), sin(at.x * 0.53 + 1.9 * sin(at.y * 0.41 + 2.0)));
	vec4 dirt = texture(dirt_tex, at * dirt_scale);
	vec4 dirt_b = texture(dirt_tex, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * at * dirt_scale * 0.83 + 0.37);
	dirt = mix(dirt, dirt_b, smoothstep(-0.22, 0.22, (wave.x + wave.y) * 0.5 + (dirt_b.a - dirt.a) * 1.4));
	vec4 grass = texture(grass_tex, at * grass_scale + wave * second_warp);
	float need = 1.0 - light.a * 1.15;
	float over = smoothstep(need - 0.02, need + 0.10, grass.a) * smoothstep(0.01, 0.05, light.a);
	// 草根旁的泥比較暗，草看起來才有厚度。
	vec3 soil = dirt.rgb * (1.0 - soil_shade * smoothstep(0.05, 0.75, light.a));
	ALBEDO = mix(soil, grass.rgb, over) * light.rgb * 2.0;
}
