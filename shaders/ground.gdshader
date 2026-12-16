// 競技場地面：兩色棋盤格（移動時看得出速度）。
// 顏色刻意偏深、偏灰，讓白色的瞄準圈、震波與彩色史萊姆跳出來。
shader_type spatial;
render_mode unshaded;

uniform vec3 color_a : source_color = vec3(0.44, 0.52, 0.58);
uniform vec3 color_b : source_color = vec3(0.40, 0.48, 0.54);
uniform float cell_size = 2.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = floor(world_position.xz / cell_size);
	float checker = mod(cell.x + cell.y, 2.0);
	ALBEDO = mix(color_a, color_b, checker);
}
