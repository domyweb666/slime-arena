shader_type spatial;
// 羅馬第二版的地面：沙、石面兩張可接續的地磚，場中央一張馬賽克，加一張整個場地的光影圖（rgb＝乘上去的光與石頭顏色，0.5＝不變；a＝石板露出多少）。
// 石板的縫、鑲邊、石環都畫在光影圖裡。跟 ground.gdshader 一樣取四次貼圖：沙只取一次，省下來的給馬賽克。
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D medal_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D light_tex : filter_linear_mipmap, repeat_disable;
// 每公尺重複幾次。
uniform float sand_scale = 0.13;
uniform float stone_scale = 0.33;
// 馬賽克的半徑（公尺）。
uniform float medal_radius = 3.5;
// 厚塗畫風：沙的深淺留幾成。
uniform float sand_contrast = 0.55;

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec4 light = texture(light_tex, UV);
	vec4 sand = texture(sand_tex, at * sand_scale);
	sand.rgb = mix(textureLod(sand_tex, at * sand_scale, 10.0).rgb, sand.rgb, sand_contrast);
	vec4 stone = texture(stone_tex, at * stone_scale);
	vec4 medal = texture(medal_tex, at / (medal_radius * 2.0) + 0.5);
	stone = mix(medal, stone, step(medal_radius, length(at)));
	float need = 1.0 - light.a * 1.15;
	float over = smoothstep(need - 0.04, need + 0.14, stone.a) * smoothstep(0.01, 0.05, light.a);
	ALBEDO = mix(sand.rgb, stone.rgb, over) * light.rgb * 2.0;
}
