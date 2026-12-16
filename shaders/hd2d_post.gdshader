shader_type canvas_item;
// HD-2D 模式的全畫面後製（掛在 Art 建的 CanvasLayer 上，比 HUD 低一層，所以只處理 3D 畫面，
// 文字、血條、名牌都在上一層，保持清楚）。順序：
// 1. 移軸景深：畫面中間一條橫帶清楚，往上越來越糊（遠處，糊得多），往下也糊（近處，糊得少）。
// 2. 泛光：亮的地方往外暈一點光。
// 3. 調色：亮部偏暖、暗部偏青、柔和的 S 曲線加對比、飽和度稍微拉高。
// 4. 光束：從左上斜照下來幾道很淡的暖色光，非常慢地飄。
// 5. 暗角：四個角壓暗。
// 所有強度的預設值都在下面的 uniform，Art 不另外設定。
// 長度單位：螢幕位置用 SCREEN_UV（0 是上／左、1 是下／右）；模糊半徑用「螢幕高度的幾分之一」，視窗大小變了效果一樣。

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

// ── 移軸景深 ──
// 清楚橫帶的正中間在畫面哪個高度（0 頂、1 底）。主角大約在畫面中間。
uniform float focus_center : hint_range(0.0, 1.0) = 0.52;
// 清楚橫帶的半高：中心上下這麼多都完全不糊。
uniform float focus_half_height : hint_range(0.0, 0.5) = 0.07;
// 從清楚橫帶邊緣往上、往下，各要多遠才糊到最大（越大過渡越緩）。
uniform float ramp_top : hint_range(0.01, 1.0) = 0.30;
uniform float ramp_bottom : hint_range(0.01, 1.0) = 0.38;
// 最上面、最下面的模糊半徑（螢幕高度的比例，0.01 在 720p 約 7 像素）。
uniform float blur_top : hint_range(0.0, 0.05) = 0.016;
uniform float blur_bottom : hint_range(0.0, 0.05) = 0.009;

// ── 泛光 ──
// 比這個亮度高的地方才會發光（0～1）。
uniform float bloom_threshold : hint_range(0.0, 1.0) = 0.55;
// 光暈強度。
uniform float bloom_strength : hint_range(0.0, 2.0) = 0.4;
// 光暈半徑（螢幕高度的比例）。
uniform float bloom_radius : hint_range(0.0, 0.2) = 0.03;

// ── 調色 ──
// 亮部染的顏色（乘上去，1 是不變）。
uniform vec3 highlight_tint : source_color = vec3(1.0, 0.95, 0.86);
// 暗部加的顏色（加上去，越亮染越多）。
uniform vec3 shadow_tint : source_color = vec3(0.0, 0.045, 0.06);
// S 曲線加對比：0 是原樣，1 是整條 smoothstep。
uniform float contrast : hint_range(0.0, 1.0) = 0.22;
// 飽和度倍率：1 是原樣。
uniform float saturation : hint_range(0.0, 2.0) = 1.12;

// ── 光束 ──
// 光束的顏色（加上去的光）。
uniform vec3 shaft_color : source_color = vec3(1.0, 0.86, 0.6);
// 光束整體強度。
uniform float shaft_strength : hint_range(0.0, 1.0) = 0.16;
// 光束的方向（從左上往右下照，螢幕座標，會自動正規化）。
uniform vec2 shaft_direction = vec2(0.55, 1.0);
// 光束飄動的速度（越小越慢）。
uniform float shaft_speed : hint_range(0.0, 1.0) = 0.03;
// 光束往下多遠就淡掉（螢幕高度的比例）。
uniform float shaft_length : hint_range(0.1, 2.0) = 0.95;

// ── 暗角 ──
// 角落最多壓暗幾成。
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.45;
// 從中心多遠開始暗（以螢幕高度為 1 的距離）。
uniform float vignette_start : hint_range(0.0, 2.0) = 0.45;
// 到多遠暗到最深。
uniform float vignette_end : hint_range(0.0, 2.0) = 1.05;

const float GOLDEN_ANGLE = 2.39996;
// 景深的取樣點數（黃金角螺旋排成一個圓盤，加上中心點）。
const int BLUR_TAPS = 12;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

// 以 uv 為中心、半徑 radius_px（像素）的圓盤模糊。
// 每個取樣點讀「已經糊過一點」的 mipmap 層，點跟點之間的縫被填平，就不會看到一格一格的方塊。
vec3 disk_blur(vec2 uv, float radius_px, vec2 pixel_size) {
	vec3 center = textureLod(screen_texture, uv, 0.0).rgb;
	if (radius_px < 0.35) {
		return center;
	}
	float lod = max(log2(radius_px) - 0.6, 0.0);
	vec3 sum = textureLod(screen_texture, uv, lod).rgb;
	for (int i = 0; i < BLUR_TAPS; i++) {
		float fi = float(i) + 0.5;
		float r = sqrt(fi / float(BLUR_TAPS)) * radius_px;
		float a = fi * GOLDEN_ANGLE;
		vec2 offset = vec2(cos(a), sin(a)) * r * pixel_size;
		sum += textureLod(screen_texture, uv + offset, lod).rgb;
	}
	vec3 blurred = sum / float(BLUR_TAPS + 1);
	// 半徑很小時跟原圖平滑接起來，清楚橫帶的邊緣看不出界線。
	return mix(center, blurred, smoothstep(0.35, 1.5, radius_px));
}

// 一道道柔邊光束的亮度（0～1）：幾組不同寬度的正弦帶疊起來，再壓成柔和的峰。
float shaft_bands(float x, float t) {
	float b = 0.0;
	b += pow(0.5 + 0.5 * sin(x * 5.3 + t * 1.0), 6.0);
	b += 0.7 * pow(0.5 + 0.5 * sin(x * 8.9 - t * 0.7 + 1.7), 8.0);
	b += 0.5 * pow(0.5 + 0.5 * sin(x * 3.1 + t * 0.45 + 4.1), 4.0);
	return b / 2.2;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 pixel_size = SCREEN_PIXEL_SIZE;
	float screen_height_px = 1.0 / pixel_size.y;
	float aspect = pixel_size.y / pixel_size.x;

	// 1. 移軸景深
	float above = (focus_center - focus_half_height) - uv.y;
	float below = uv.y - (focus_center + focus_half_height);
	float blur_amount;
	if (above > 0.0) {
		blur_amount = smoothstep(0.0, 1.0, clamp(above / ramp_top, 0.0, 1.0)) * blur_top;
	} else {
		blur_amount = smoothstep(0.0, 1.0, clamp(below / ramp_bottom, 0.0, 1.0)) * blur_bottom;
	}
	vec3 color = disk_blur(uv, blur_amount * screen_height_px, pixel_size);

	// 2. 泛光：取兩層很糊的 mipmap，只留比門檻亮的部分加回去。
	float bloom_lod = log2(max(bloom_radius * screen_height_px, 1.0));
	vec3 glow = textureLod(screen_texture, uv, bloom_lod).rgb * 0.6
		+ textureLod(screen_texture, uv, bloom_lod + 1.5).rgb * 0.4;
	float glow_luma = dot(glow, LUMA);
	float glow_mask = smoothstep(bloom_threshold, 1.0, glow_luma);
	color += glow * glow_mask * bloom_strength;

	// 3. 調色
	color = clamp(color, 0.0, 1.0);
	float luma = dot(color, LUMA);
	color = mix(color, color * highlight_tint, luma * luma);
	color += shadow_tint * (1.0 - luma) * (1.0 - luma);
	color = mix(color, color * color * (3.0 - 2.0 * color), contrast);
	luma = dot(color, LUMA);
	color = mix(vec3(luma), color, saturation);

	// 4. 光束：沿著光的方向是同一道光，所以用「垂直於光的方向」那個座標決定在哪一道。
	vec2 p = vec2(uv.x * aspect, uv.y);
	vec2 dir = normalize(shaft_direction);
	vec2 across = vec2(-dir.y, dir.x);
	float band = shaft_bands(dot(p, across), TIME * shaft_speed);
	// 從左上角沿著光走多遠：越遠越淡。
	float along = dot(p, dir);
	float fade = 1.0 - smoothstep(0.0, shaft_length, along);
	color += shaft_color * band * fade * shaft_strength;

	// 5. 暗角
	float d = length((uv - 0.5) * vec2(aspect, 1.0));
	color *= 1.0 - smoothstep(vignette_start, vignette_end, d) * vignette_strength;

	COLOR = vec4(clamp(color, 0.0, 1.0), 1.0);
}
