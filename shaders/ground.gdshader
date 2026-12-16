// 競技場地面：像素泥土圖磚，依世界座標重複鋪（移動時看得出速度）。
// 圖磚來自 Viking Fjord Village（作者 bubbabba），授權見 assets/tiles/ 裡的 LICENSE。
// 顏色稍微壓暗、降對比、降飽和，讓白色的瞄準圈、震波與彩色史萊姆跳出來。
shader_type spatial;
render_mode unshaded;

// 32x32 像素的泥土小區塊（2x2 張 16 像素圖磚拼成）。最近點取樣，像素不能糊。
uniform sampler2D ground_texture : source_color, filter_nearest, repeat_enable;
// 整張貼圖在世界裡的邊長（公尺）。4 公尺 = 每張 16 像素圖磚 2 公尺見方。
uniform float texture_world_size = 4.0;
// 整體亮度倍率（小於 1 是壓暗）。
uniform float brightness : hint_range(0.0, 2.0) = 0.85;
// 對比：1 是原圖，越小越往平均色靠，碎石與斑點就不會太搶眼。
uniform float contrast : hint_range(0.0, 1.0) = 0.45;
// 降飽和：0 是原色，1 是全灰。
uniform float desaturate : hint_range(0.0, 1.0) = 0.2;
// 這張貼圖的平均色，降對比時往這個顏色靠。
uniform vec3 average_color : source_color = vec3(0.425, 0.301, 0.197);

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
