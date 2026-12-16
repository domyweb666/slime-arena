// 競技場地面：卡通石板地圖磚，依世界座標重複鋪（移動時看得出速度）。
// 圖磚是 2026-12-17 用 Codex（ChatGPT 生圖）生的，原圖在 素材原圖/floor.png。
// 顏色稍微壓暗、降對比、降飽和，讓白色的瞄準圈、震波與彩色史萊姆跳出來。
shader_type spatial;
render_mode unshaded;

// 512x512 可無縫拼接的圖磚。線性取樣加 mipmap，遠處不閃。
uniform sampler2D ground_texture : source_color, filter_linear_mipmap, repeat_enable;
// 整張貼圖在世界裡的邊長（公尺）。
uniform float texture_world_size = 4.0;
// 整體亮度倍率（小於 1 是壓暗）。
uniform float brightness : hint_range(0.0, 2.0) = 0.8;
// 對比：1 是原圖，越小越往平均色靠，石板的邊就不會太搶眼。
uniform float contrast : hint_range(0.0, 1.0) = 0.75;
// 降飽和：0 是原色，1 是全灰。這張原圖偏橘，壓多一點。
uniform float desaturate : hint_range(0.0, 1.0) = 0.3;
// 這張貼圖的平均色，降對比時往這個顏色靠。
uniform vec3 average_color : source_color = vec3(0.768, 0.459, 0.22);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_position.xz / texture_world_size;
	vec3 color = texture(ground_texture, uv).rgb;
	color = mix(average_color, color, contrast);
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color = mix(color, vec3(luma), desaturate);
	ALBEDO = color * brightness;
}
