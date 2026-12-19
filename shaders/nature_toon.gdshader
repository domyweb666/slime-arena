// 場景的 3D 低多邊形自然物件：石頭圍欄（Rocks 包，有色票圖）、草叢與場外的樹（EEE 葉子包，原檔沒顏色，用純色上色）。
// 平塗畫風用：不吃場景燈光，固定左上光，三階明暗（跟史萊姆、牆塊同一套語言），外框另外一層 nature_outline。
// 顏色有兩種來源：
// - use_atlas 開著：照模型的色票圖（UV 指到哪格就是哪個顏色，Rocks 包是這樣）。綠色的部分可以拉向色票的草綠，
//   免得亮黃綠跟玩家的綠史萊姆混在一起；石頭的灰可以帶一點暖色，跟地板、木箱同一個色系。
// - use_atlas 關著：整塊用 base_color 一個顏色（EEE 葉子包沒貼圖，NatureKit 照材質槽指定葉子綠、樹幹棕）。
// 兩面都畫：EEE 的草葉是單面薄片，從背面看也要看得到（背面的法線翻過來算明暗）。
shader_type spatial;
render_mode unshaded, cull_disabled;

// 光與明暗照平塗共用的 flat_common（兩階：亮面本色、背光面暗一階）。
#include "res://shaders/flat_common.gdshaderinc"
// 毒圈裁切：材質把 zone_clip_on 打開，圈外的部分就不畫（見 zone_clip.gdshaderinc）。
#include "res://shaders/zone_clip.gdshaderinc"

// 開著用色票圖、關著用 base_color 純色。
uniform bool use_atlas = true;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 base_color : source_color = vec3(1.0);
// 綠色部分要換成的顏色（亮度照原圖），以及換多少。
uniform vec3 foliage_color : source_color = vec3(0.1961, 0.5176, 0.3922);
uniform float foliage_mix : hint_range(0.0, 1.0) = 0.0;
// 灰色部分（石頭）要帶的顏色，以及帶多少。
uniform vec3 stone_color : source_color = vec3(0.8941, 0.8235, 0.6667);
uniform float stone_mix : hint_range(0.0, 1.0) = 0.0;
// 整體亮度（遠處的樹可以壓暗一點，讓場內跳出來）。
uniform float brightness = 1.0;
// 飽和度（1 = 原圖；新場景的花草蘑菇包原色偏灰綠，拉高才乾淨）。
uniform float saturation = 1.0;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) {
		discard;
	}
	vec3 base = use_atlas ? texture(atlas, UV).rgb : base_color;
	float l = luma(base);
	// 綠的程度：G 比 R、B 都高越多越綠。
	float green = clamp((base.g - max(base.r, base.b)) * 4.0, 0.0, 1.0);
	vec3 foliage = foliage_color * (l / max(luma(foliage_color), 0.05)) * 0.8;
	base = mix(base, foliage, green * foliage_mix);
	// 灰的程度：三個通道越接近越灰。
	float spread = max(max(base.r, base.g), base.b) - min(min(base.r, base.g), base.b);
	float grey = 1.0 - clamp(spread * 6.0, 0.0, 1.0);
	vec3 stone = stone_color * (l / max(luma(stone_color), 0.05));
	base = mix(base, stone, grey * stone_mix);

	float gray = luma(base);
	base = max(mix(vec3(gray), base, saturation), vec3(0.0));

	vec3 normal = FRONT_FACING ? world_normal : -world_normal;
	ALBEDO = clamp(base * flat_band(normal) * brightness, 0.0, 1.0);
}
