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

// 棋盤格（平塗舊場景，多米 2026-12-17 深夜：戰鬥地板也要是格子，跟方塊草叢對齊）：一格多寬（公尺，0 = 不畫）、
// 格子從哪裡開始對齊（世界座標，場地左上角）、相鄰格子亮暗差多少（亮的格子乘 1 + checker_strength，暗的乘 1 − checker_strength）。
uniform float checker_size = 0.0;
uniform vec2 checker_origin = vec2(0.0);
uniform float checker_strength : hint_range(0.0, 0.5) = 0.04;

// 中間挖掉一個正方形不畫（世界座標，以原點為中心，半邊長這麼多公尺；0 = 不挖）。
// 平塗舊場景的場外地面用：場內是一塊塊地板磚，磚掉下去要看得到洞底，場外地面不能墊在下面。
uniform float cutout_half = 0.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (cutout_half > 0.0 && abs(world_position.x) < cutout_half && abs(world_position.z) < cutout_half) {
		discard;
	}
	vec2 uv = world_position.xz / texture_world_size;
	vec3 color = texture(ground_texture, uv).rgb;
	color = mix(average_color, color, contrast);
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color = mix(color, vec3(luma), desaturate);
	if (checker_size > 0.0) {
		vec2 cell = floor((world_position.xz - checker_origin) / checker_size);
		float parity = mod(cell.x + cell.y, 2.0);
		color *= parity < 0.5 ? 1.0 + checker_strength : 1.0 - checker_strength;
	}
	ALBEDO = color * brightness;
}
