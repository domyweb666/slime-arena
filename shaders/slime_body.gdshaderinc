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

void fragment() {
	vec3 base = mix(albedo, hurt_color, hurt);
	vec3 n = normalize(NORMAL);
	vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
	vec3 view_dir = normalize(VIEW);

	// 兩段明暗，交界留一點柔邊，看起來是圓的不是切面。
	float lit = dot(n, light_dir);
	float band = mix(shadow_level, 1.0, smoothstep(-0.12, 0.05, lit));
	vec3 color = base * band;

	// 下半身偏深一點，像果凍底部比較厚。
	float up = dot(n, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz));
	color *= mix(0.85, 1.0, smoothstep(-0.8, 0.2, up));

	// 邊緣透光：往本色的亮色推。
	float fresnel = 1.0 - clamp(dot(n, view_dir), 0.0, 1.0);
	float rim = smoothstep(1.0 - rim_width, 1.0, fresnel) * step(0.0, lit + 0.4);
	color = mix(color, min(base * 1.45 + vec3(0.12), vec3(1.0)), rim * rim_strength);

	// 硬邊的大塊反光（卡通果凍的那塊白）。
	vec3 half_dir = normalize(light_dir + view_dir);
	float spec = pow(clamp(dot(n, half_dir), 0.0, 1.0), gloss_power);
	color = mix(color, vec3(1.0), step(0.5, spec) * gloss_strength);

	ALBEDO = mix(color, flash_color, flash);
#ifdef SLIME_GHOST
	// 躲在草裡：中間半透明，邊緣一圈亮色描邊（半透明時不畫黑外框那一層，背面會透出來）。
	// 描邊跟著半透明程度出現，實心時（opacity = 1）看不到。
	float ghost = clamp((1.0 - opacity) * 2.0, 0.0, 1.0);
	float edge = smoothstep(1.0 - ghost_edge_width, 1.0 - ghost_edge_width * 0.45, fresnel) * ghost;
	vec3 edge_color = mix(base, vec3(1.0), ghost_edge_lighten);
	ALBEDO = mix(ALBEDO, edge_color, edge);
	ALPHA = mix(opacity, ghost_edge_alpha, edge);
#endif
}
