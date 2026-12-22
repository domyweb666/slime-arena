// 平塗共用的光、明暗、描邊（多米 2026-12-17：角色、木箱、圍牆、樹、石頭、花草要同一套）。
// 平塗畫風的 3D 東西都 include 這支：史萊姆（slime_body）、貼圖方塊（textured_box：圍牆、角柱、木箱、問號箱）、
// 自然物件（nature_toon：樹、石頭、花草蘑菇）、堆疊草叢（grass_clump），外框（outline_flat、nature_outline）。
// 改這裡全場一起變；卡通畫風不用這支。
//
// 規則（docs/畫風規格-第三版.md「立體的東西」）：
// - 一顆光，固定從畫面左上來（世界座標：畫面往右是 +X、往下是 +Z），所以暗面在右邊與朝鏡頭的這一面，
//   落影朝畫面右下（地上的方向 +X、+Z，比例 1 : 0.6，scripts/effects/drop_shadow.gd 的 DIRECTION 要跟這裡一致）。
// - 明暗只有兩階：面朝光就是本色，背光的面暗一階（乘 FLAT_SHADOW）。不做中間階，低多邊形才不會一面一個顏色碎成一片。
//   史萊姆用自己的三階色票（本色／暗面／亮面），暗面的範圍照這顆光切，跟場景同一條明暗交界。
// - 描邊：同一個深色、畫面上同樣粗（720p 下 FLAT_OUTLINE_PX_720 像素，視窗變大照比例變粗）。

const vec3 FLAT_LIGHT_DIR = vec3(-0.61, 1.0, -0.37);
// 面朝光的程度（法線跟光的夾角 cos）大於這個數就是亮面。
const float FLAT_LIT_THRESHOLD = 0.12;
// 背光面乘上的亮度（線性色彩）。
const float FLAT_SHADOW = 0.66;
// 描邊色 #221c1a（AAP-64，sRGB，跟 FlatPalette.INK 一樣）。
const vec3 FLAT_INK_SRGB = vec3(0.1333, 0.1098, 0.1020);
const float FLAT_OUTLINE_PX_720 = 3.0;

// 面朝光的程度（-1 背光 ～ 1 正對光）。world_normal 是世界座標的法線。
float flat_lit(vec3 world_normal) {
	return dot(normalize(world_normal), normalize(FLAT_LIGHT_DIR));
}

// 這個面的亮度：亮面 1、背光面 FLAT_SHADOW。
float flat_band(vec3 world_normal) {
	return flat_lit(world_normal) > FLAT_LIT_THRESHOLD ? 1.0 : FLAT_SHADOW;
}

// 描邊色（線性色彩，直接當 ALBEDO）。
vec3 flat_ink() {
	return pow(FLAT_INK_SRGB, vec3(2.2));
}

// 描邊外殼：鏡頭座標的頂點位置往 push_dir（鏡頭座標、單位長）推出畫面上 pixels_720 像素。
// 透視鏡頭 clip.w 是深度、正交鏡頭是 1，兩種都適用；投影矩陣 [1][1] 在 Vulkan 是負的，取絕對值。
vec3 flat_outline_vertex(vec3 view_position, vec3 push_dir, mat4 projection, vec2 viewport_size, float pixels_720) {
	vec4 clip = projection * vec4(view_position, 1.0);
	float pixel_length = 2.0 * clip.w / (abs(projection[1][1]) * viewport_size.y);
	float pixels = pixels_720 * viewport_size.y / 720.0;
	return view_position + push_dir * pixel_length * pixels;
}
