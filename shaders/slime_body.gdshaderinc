// 史萊姆身體的共用部分：slime.gdshader（平常）與 slime_ghost.gdshader（躲草半透明）都 include 這份。
uniform vec3 albedo : source_color = vec3(0.4, 0.85, 0.45);
uniform vec3 light_dir_world = vec3(-0.45, 1.0, 0.55);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 1.0, 1.0);
// 殘血變紅：0 = 本色，1 = 整隻換成 hurt_color（明暗照舊）。
uniform float hurt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hurt_color : source_color = vec3(0.85, 0.06, 0.05);
// 暗面亮度（乘在本色上）。
uniform float shadow_level : hint_range(0.0, 1.0) = 0.62;
// 亮面反光的大小（越大越小塊）與強度。
uniform float gloss_power = 40.0;
uniform float gloss_strength : hint_range(0.0, 1.0) = 0.85;
// 邊緣透光：寬度與強度。
uniform float rim_width : hint_range(0.0, 1.0) = 0.35;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.45;
#ifdef SLIME_GHOST
// 半透明程度：1 = 實心，越小越透明。
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// 邊緣亮色描邊（像英雄聯盟躲草）：寬度、描邊顏色往白色推幾成、描邊本身的不透明度。
uniform float ghost_edge_width : hint_range(0.0, 1.0) = 0.45;
uniform float ghost_edge_lighten : hint_range(0.0, 1.0) = 0.55;
uniform float ghost_edge_alpha : hint_range(0.0, 1.0) = 0.95;
#endif

// ── HD-2D 畫法（Art.is_hd2d() 時由 SlimeVisual 打開；卡通模式關著，走下面原本的果凍畫法）──
// 跟 HD-2D 像素貼圖同一套：明暗切成六階色帶（冷暗 → 本色 → 暖亮），階與階之間用 4x4 有序抖色，
// 螢幕上每 hd2d_pixel 格算一次顏色，看起來是一顆一顆的像素。光從畫面左上來，跟貼圖一致。
uniform bool hd2d = false;
// 720p 畫面下一格像素佔幾個螢幕像素（畫面變大會跟著放大）。
uniform float hd2d_pixel_720 : hint_range(1.0, 6.0) = 2.5;
// 暗部往哪個顏色偏（冷紫藍）、亮部往哪個顏色偏（暖奶油）。
uniform vec3 hd2d_cool : source_color = vec3(0.14, 0.12, 0.27);
uniform vec3 hd2d_warm : source_color = vec3(1.0, 0.95, 0.74);
// 光的方向寫在畫面座標（x 往右、y 往上、z 朝鏡頭）：左上前方，跟 tools/art 畫貼圖用的光一樣，鏡頭怎麼轉都從左上來。
uniform vec3 hd2d_light_view = vec3(-0.55, 0.65, 0.52);
// 整體偏亮或偏暗（加在 0～1 的明暗值上），讓球的正中央落在本色那一階。
uniform float hd2d_bias : hint_range(-0.5, 0.5) = -0.05;
// 兩階交界抖色帶的寬度（0 = 硬切，1 = 整階都抖）。
uniform float hd2d_dither_width : hint_range(0.0, 1.0) = 0.35;
// 背光那側邊緣的反光（果凍透光）要提亮多少階的比例。
uniform float hd2d_bounce : hint_range(0.0, 0.5) = 0.4;
// 左上那塊亮點的大小（越大越小塊）與顏色。
uniform float hd2d_gloss_power = 22.0;
uniform vec3 hd2d_gloss_color : source_color = vec3(1.0, 0.99, 0.92);

// 六階色帶，第 i 階（0 最暗，3 是本色，5 最亮）：本色乘上亮度、再往冷色／暖色推。在 sRGB 裡調比較好控制。
const float HD2D_MUL[6] = { 0.26, 0.47, 0.72, 1.0, 1.0, 1.0 };
const float HD2D_COOL[6] = { 0.5, 0.3, 0.12, 0.0, 0.0, 0.0 };
const float HD2D_WARM[6] = { 0.0, 0.0, 0.0, 0.0, 0.3, 0.6 };
const int HD2D_BAYER[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };

vec3 hd2d_to_srgb(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
}

vec3 hd2d_to_linear(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec3 hd2d_tone(vec3 base_srgb, int i) {
	vec3 c = base_srgb * HD2D_MUL[i];
	c = mix(c, hd2d_to_srgb(hd2d_cool), HD2D_COOL[i]);
	c = mix(c, hd2d_to_srgb(hd2d_warm), HD2D_WARM[i]);
	return hd2d_to_linear(c);
}

// v 在 0～1：挑一階，交界那一小段用 4x4 有序抖色（cell 是像素格座標）。
vec3 hd2d_ramp(vec3 base, float v, vec2 cell) {
	float t = clamp(v, 0.0, 1.0) * 5.0;
	float i = min(floor(t), 4.0);
	float f = t - i;
	f = clamp((f - 0.5) / max(hd2d_dither_width, 0.001) + 0.5, 0.0, 1.0);
	ivec2 q = ivec2(mod(cell, 4.0));
	float threshold = (float(HD2D_BAYER[q.y * 4 + q.x]) + 0.5) / 16.0;
	if (f > threshold) {
		i += 1.0;
	}
	return hd2d_tone(hd2d_to_srgb(base), int(i));
}

void fragment() {
	vec3 base = mix(albedo, hurt_color, hurt);
	vec3 n = normalize(NORMAL);
	vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
	vec3 view_dir = normalize(VIEW);
	vec3 up_dir = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 color;
	float fresnel;

	if (hd2d) {
		// 把法線推到所在像素格的中心再算，整格同一個顏色，邊界才會是一階一階的像素。
		float pixel = max(1.0, floor(VIEWPORT_SIZE.y / 720.0 * hd2d_pixel_720 + 0.5));
		vec2 cell = floor(FRAGCOORD.xy / pixel);
		vec2 to_center = (cell + 0.5) * pixel - FRAGCOORD.xy;
		vec3 nc = normalize(n + dFdx(n) * to_center.x + dFdy(n) * to_center.y);

		vec3 hd_light = normalize(hd2d_light_view);
		float lit = dot(nc, hd_light);
		fresnel = 1.0 - clamp(dot(nc, view_dir), 0.0, 1.0);
		// 半蘭伯特：受光面滿階、背光面一路暗下去；下半身再暗一點，像果凍底部比較厚。
		float v = lit * 0.5 + 0.5 + hd2d_bias;
		v *= mix(0.72, 1.0, smoothstep(-0.8, 0.25, dot(nc, up_dir)));
		// 背光那側最外圈提亮一點（果凍透光的反光），不要整圈死黑。
		v += hd2d_bounce * smoothstep(0.72, 0.88, fresnel) * (1.0 - smoothstep(-0.25, 0.15, lit));
		color = hd2d_ramp(base, v, cell);

		// 左上一塊硬邊亮點，外面一圈最亮那階。
		vec3 half_dir = normalize(hd_light + view_dir);
		float spec = pow(clamp(dot(nc, half_dir), 0.0, 1.0), hd2d_gloss_power);
		color = mix(color, hd2d_tone(hd2d_to_srgb(base), 5), step(0.3, spec));
		color = mix(color, hd2d_gloss_color, step(0.6, spec));
	} else {
		float lit = dot(n, light_dir);
		// 兩段明暗，交界留一點柔邊，看起來是圓的不是切面。
		float band = mix(shadow_level, 1.0, smoothstep(-0.12, 0.05, lit));
		color = base * band;

		// 下半身偏深一點，像果凍底部比較厚。
		float up = dot(n, up_dir);
		color *= mix(0.85, 1.0, smoothstep(-0.8, 0.2, up));

		// 邊緣透光：往本色的亮色推。
		fresnel = 1.0 - clamp(dot(n, view_dir), 0.0, 1.0);
		float rim = smoothstep(1.0 - rim_width, 1.0, fresnel) * step(0.0, lit + 0.4);
		color = mix(color, min(base * 1.45 + vec3(0.12), vec3(1.0)), rim * rim_strength);

		// 硬邊的大塊反光（卡通果凍的那塊白）。
		vec3 half_dir = normalize(light_dir + view_dir);
		float spec = pow(clamp(dot(n, half_dir), 0.0, 1.0), gloss_power);
		color = mix(color, vec3(1.0), step(0.5, spec) * gloss_strength);
	}

	ALBEDO = mix(color, flash_color, flash);
#ifdef SLIME_GHOST
	// 躲在草裡：中間半透明，邊緣一圈亮色描邊（半透明時不畫黑外框那一層，背面會透出來）。
	// 描邊跟著半透明程度出現，實心時（opacity = 1）看不到。
	float ghost = clamp((1.0 - opacity) * 2.0, 0.0, 1.0);
	float edge_shape = smoothstep(1.0 - ghost_edge_width, 1.0 - ghost_edge_width * 0.45, fresnel);
	if (hd2d) {
		// HD-2D：描邊硬切成一圈像素，不要柔邊。
		edge_shape = step(0.5, edge_shape);
	}
	float edge = edge_shape * ghost;
	vec3 edge_color = mix(base, vec3(1.0), ghost_edge_lighten);
	ALBEDO = mix(ALBEDO, edge_color, edge);
	ALPHA = mix(opacity, ghost_edge_alpha, edge);
#endif
}
