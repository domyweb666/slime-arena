// 整體風格的水面小東西（水燈、荷葉、魚、浪花捲、光暈）：平貼在水面的一組平面，一個 MultiMesh 一次畫完，LookScenery 用。
// 圖是一張 2x2 格的合輯（assets/looks/<風格>/env/decor.png，tools/art/looks/draw_arena.py 畫的）。
//   INSTANCE_CUSTOM.x = 第幾格（0～3）
//   INSTANCE_CUSTOM.y = 漂多遠（公尺，0 = 不動）
//   INSTANCE_CUSTOM.z = 自己的節奏（弧度）
//   INSTANCE_CUSTOM.w = 不透明度
shader_type spatial;
render_mode unshaded, world_vertex_coords, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;

varying float opacity;

void vertex() {
	float cell = INSTANCE_CUSTOM.x;
	UV = (UV + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
	float phase = INSTANCE_CUSTOM.z;
	VERTEX.x += INSTANCE_CUSTOM.y * sin(TIME * 0.45 + phase);
	VERTEX.z += INSTANCE_CUSTOM.y * 0.7 * sin(TIME * 0.62 + phase * 1.7);
	opacity = INSTANCE_CUSTOM.w;
	// 圖是照「畫面上直直立著」畫的。平貼在水面的東西離畫面中間越遠，透視會讓它越往中間歪，
	// 這裡往外推回來：沿著畫面的直線往遠處走，X 要跟著深度等比例變大。
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	float depth = max(dot(CAMERA_POSITION_WORLD - center, back), 1.0);
	VERTEX.x -= (VERTEX.z - center.z) * (center.x - CAMERA_POSITION_WORLD.x) * back.z / depth;
}

void fragment() {
	vec4 color = texture(atlas, UV);
	ALBEDO = color.rgb;
	ALPHA = color.a * opacity;
}
