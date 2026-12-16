shader_type canvas_item;
// 像素模式的全畫面後製（掛在 Art 建的 CanvasLayer 上，比 HUD 低一層，所以只處理 3D 畫面）。
// 1. 像素化：把畫面切成 grain×grain 的方格，每格只取正中間那一點的顏色。
// 2. 換色：把那個顏色換成調色盤裡最接近的一色（redmean 加權距離），不抖色、不混色。
// grain 與調色盤都由 scripts/autoload/art.gd 設定（調色盤唯一的來源是 Art.PALETTE）。

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// 一格像素佔幾個「真實視窗像素」（FRAGCOORD 的單位）。
uniform float grain = 3.0;
const int PALETTE_SIZE = 54;
uniform vec3 palette[54];

void fragment() {
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 block_center = (floor(FRAGCOORD.xy / grain) + 0.5) * grain;
	// 最右、最下那排方格可能不完整，中心點不能跑出畫面。
	block_center = min(block_center, screen_size - 0.5);
	vec3 source = texture(screen_texture, block_center * SCREEN_PIXEL_SIZE).rgb;

	vec3 best = palette[0];
	float best_distance = 1e9;
	for (int i = 0; i < PALETTE_SIZE; i++) {
		vec3 candidate = palette[i];
		vec3 diff = source - candidate;
		// redmean：紅色平均越高，紅的差距越重要、藍的越不重要（0～1 版本的係數）。
		float red_mean = (source.r + candidate.r) * 0.5;
		float distance = (2.0 + red_mean) * diff.r * diff.r
			+ 4.0 * diff.g * diff.g
			+ (3.0 - red_mean) * diff.b * diff.b;
		if (distance < best_distance) {
			best_distance = distance;
			best = candidate;
		}
	}
	COLOR = vec4(best, 1.0);
}
