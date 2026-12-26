shader_type spatial;
// 風格二的地面：兩張可接續的地磚（泥、第二張是草或石板，alpha＝高度）加一張光影圖（rgb＝乘上去的光，0.5＝不變；a＝第二張露出多少）。
// 第二張從哪裡露出來由它自己的高度決定：草的邊緣就是一根一根的草尖，石板是沙先從縫裡冒出來。不吃燈，影子已經畫在光影圖裡。
// 泥的深淺壓低、再蓋一層大塊起伏，看不出一格一格重複。貼圖是 tools/art/painted/paint.py 抹過的。
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
// 每公尺重複幾次。
uniform float dirt_scale = 0.13;
uniform float grass_scale = 0.20;
// 第二張旁邊的泥壓暗幾成（草要厚、石板不用）。
uniform float soil_shade = 0.5;
// 第二張推歪多少（草要、石板不要，不然石板會變彎）。
uniform float second_warp = 0.05;
// 厚塗畫風（多米 2026-12-26）：地面要乾淨，角色才會跳出來。泥的深淺留幾成、泥跟草各乘多少。
uniform float dirt_contrast = 0.55;
uniform float dirt_saturation = 0.84;
uniform vec3 dirt_tint = vec3(1.55, 1.46, 1.36);
uniform vec3 second_tint = vec3(0.88, 0.92, 0.95);
uniform float second_saturation = 0.78;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 light = texture(light_tex, UV);
	// 慢慢起伏的大塊，沒有週期感；一邊拿來混兩次泥，一邊把第二張推歪，草皮才不會排成方格。
	vec2 wave = vec2(sin(at.y * 0.61 + 1.7 * sin(at.x * 0.37)), sin(at.x * 0.53 + 1.9 * sin(at.y * 0.41 + 2.0)));
	vec4 dirt = texture(dirt_tex, at * dirt_scale);
	vec3 flat_dirt = textureLod(dirt_tex, at * dirt_scale, 10.0).rgb;
	dirt.rgb = mix(flat_dirt, dirt.rgb, dirt_contrast);
	dirt.rgb = mix(vec3(dot(dirt.rgb, vec3(0.299, 0.587, 0.114))), dirt.rgb, dirt_saturation) * dirt_tint;
	// 大塊的冷暖深淺。
	dirt.rgb *= mix(vec3(1.0), vec3(1.18, 1.08, 0.94), smoothstep(-0.3, 0.5, (wave.x + wave.y) * 0.5));
	vec4 grass = texture(grass_tex, at * grass_scale + wave * second_warp);
	grass.rgb = mix(vec3(dot(grass.rgb, vec3(0.299, 0.587, 0.114))), grass.rgb, second_saturation) * second_tint;
	float need = 1.0 - light.a * 1.15;
	float over = smoothstep(need - 0.02, need + 0.10, grass.a) * smoothstep(0.01, 0.05, light.a);
	// 草根旁的泥比較暗，草看起來才有厚度。
	vec3 soil = dirt.rgb * (1.0 - soil_shade * smoothstep(0.05, 0.75, light.a));
	ALBEDO = mix(soil, grass.rgb, over) * light.rgb * 2.0;
}
