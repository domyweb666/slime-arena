// 史萊姆身體的共用部分：slime.gdshader（平常）與 slime_ghost.gdshader（躲草半透明）都 include 這份。
uniform vec3 albedo : source_color = vec3(0.4, 0.85, 0.45);
uniform vec3 light_dir_world = vec3(-0.61, 1.0, -0.37);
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

// ── 平塗畫法（Art.is_flat() 時由 SlimeVisual 打開 flat_style；卡通模式關著，走下面原本的果凍畫法）──
// 第三版畫風（docs/畫風規格-第三版.md）：本色、暗面、亮面三階，硬邊、不抖色、不漸層，再點一顆奶油白小反光。
// 光固定從畫面左上來：用畫面座標的法線（x 往右、y 往上）當成畫面上那顆圓裡的位置來切形狀，鏡頭怎麼轉都一樣。
//   暗面：照 flat_common 那顆光切，背光的右下那一彎（跟木箱、樹石同一個光向，門檻另外設，見 flat_dark_below）。
//   亮面：左上一塊斜放的橢圓。
//   反光：亮面再左邊一點的小圓點。
// 位置與大小照 tools/art/draw_style_samples.py 畫樣板史萊姆的比例（以圓半徑為 1）。
uniform bool flat_style = false;
// 平塗的暗面照共用的那顆光切（flat_common），跟木箱、樹石同一個光向。
#include "res://shaders/flat_common.gdshaderinc"
// 面朝光的程度小於這個數才算暗面。光從畫面左上、鏡頭對面來，照場景的門檻（FLAT_LIT_THRESHOLD）切的話
// 朝鏡頭的這半顆幾乎都是暗面；圓的身體只留右下一彎。
uniform float flat_dark_below = -0.3;
// 三階顏色：SlimeVisual 依角色色設定（色票在 tools/art/flat_palette.py）。
uniform vec3 flat_base : source_color = vec3(0.6118, 0.8588, 0.2627);
uniform vec3 flat_dark : source_color = vec3(0.3490, 0.7569, 0.2078);
uniform vec3 flat_light : source_color = vec3(0.8392, 0.9490, 0.3922);
uniform vec3 flat_spark_color : source_color = vec3(0.9961, 0.9529, 0.7529);
uniform vec2 flat_light_center = vec2(-0.42, 0.54);
uniform vec2 flat_light_radius = vec2(0.3, 0.19);
// 亮面橢圓長軸的角度（弧度，逆時針），讓它順著左上的圓弧斜放。
uniform float flat_light_angle = 0.52;
uniform vec2 flat_spark_center = vec2(-0.66, 0.32);
uniform float flat_spark_radius = 0.08;

void fragment() {
	vec3 base = mix(albedo, hurt_color, hurt);
	vec3 n = normalize(NORMAL);
	vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
	vec3 view_dir = normalize(VIEW);
	vec3 up_dir = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 color;
	float fresnel;

	if (flat_style) {
		vec2 p = n.xy;
		fresnel = 1.0 - clamp(dot(n, view_dir), 0.0, 1.0);
		// 殘血變紅：三階各自往紅色那三階靠（暗面、亮面照卡通的暗面倍率與提亮比例算）。
		vec3 base_tone = mix(flat_base, hurt_color, hurt);
		vec3 dark_tone = mix(flat_dark, hurt_color * shadow_level, hurt);
		vec3 light_tone = mix(flat_light, mix(hurt_color, vec3(1.0), 0.45), hurt);
		color = base_tone;
		vec3 world_n = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
		if (flat_lit(world_n) <= flat_dark_below) {
			color = dark_tone;
		}
		vec2 q = p - flat_light_center;
		float ca = cos(flat_light_angle);
		float sa = sin(flat_light_angle);
		vec2 qr = vec2(ca * q.x + sa * q.y, -sa * q.x + ca * q.y) / flat_light_radius;
		if (dot(qr, qr) < 1.0) {
			color = light_tone;
		}
		if (length(p - flat_spark_center) < flat_spark_radius) {
			color = flat_spark_color;
		}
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
	if (flat_style) {
		// 平塗：描邊硬邊，不要柔邊。
		edge_shape = step(0.5, edge_shape);
	}
	float edge = edge_shape * ghost;
	vec3 edge_color = mix(base, vec3(1.0), ghost_edge_lighten);
	ALBEDO = mix(ALBEDO, edge_color, edge);
	ALPHA = mix(opacity, ghost_edge_alpha, edge);
#endif
}
