// 平塗畫風的外框（docs/畫風規格-第三版.md）：描邊色 #2D1F25，粗細用螢幕像素算，遠近、縮放、鏡頭怎麼拉都一樣粗。
// 只在 Art.is_flat() 時用；卡通模式照舊用 outline.gdshader（世界單位的粗細）。
// 做法跟 outline.gdshader 一樣：把模型撐大一圈、只畫背面。差別是撐多大：先換到鏡頭座標，
// 算出「一個螢幕像素在這個深度是幾公尺」，再乘上要的像素數。
// box_mode：方塊（BoxMesh）每個面的法線是分開的，沿法線撐開轉角會裂開；
// 改成每個角往外推（三個軸各看頂點在哪一側），撐出來還是一個完整的方塊，每個面都往外長同樣的像素數。
// 用 box_mode 的方塊要以自己的中心為原點（BoxMesh 本來就是）。
shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform;

uniform vec3 outline_color : source_color = vec3(0.1765, 0.1216, 0.1451);
// 720p 畫面下外框幾個螢幕像素（視窗變大會照比例變粗，跟整個畫面一起縮放）。
uniform float pixels_720 = 3.0;
uniform bool box_mode = false;

void vertex() {
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 push;
	if (box_mode) {
		mat3 model_view = mat3(MODELVIEW_MATRIX);
		vec3 side = sign(VERTEX);
		push = normalize(model_view[0]) * side.x + normalize(model_view[1]) * side.y + normalize(model_view[2]) * side.z;
	} else {
		push = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	}
	// 一個螢幕像素在這個深度的長度：透視鏡頭 clip.w 是深度，正交鏡頭是 1，兩種都適用。
	// 投影矩陣的 [1][1] 在 Vulkan 是負的（上下翻轉），取絕對值，不然會往內縮、外框整個不見。
	vec4 clip = PROJECTION_MATRIX * vec4(view_position, 1.0);
	float pixel_length = 2.0 * clip.w / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float pixels = pixels_720 * VIEWPORT_SIZE.y / 720.0;
	VERTEX = view_position + push * pixel_length * pixels;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ALBEDO = outline_color;
}
