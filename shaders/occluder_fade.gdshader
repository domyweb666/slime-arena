shader_type spatial;
// 擋到玩家的看台、觀眾、牆頭裝飾：顏色跟場地原本的不打光材質一樣（貼圖 × 頂點色），觀眾歡呼時照 crowd_cheer 那樣跳。
// 只有「比玩家靠近鏡頭、畫面上又在玩家附近」的那一小塊會淡掉：用網點丟掉像素（不是真的半透明），
// 不用排序、不會破圖，也不會留下實心的框。OccluderFade 只在玩家靠近下牆時才換上這個材質。
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cheer : hint_range(0.0, 1.0) = 0.0;
uniform float jump_height = 0.6;
// 玩家身體中間（世界座標）；現在淡幾成（0 = 不淡）；淡掉的圈多大、邊緣多寬（公尺，量在玩家那個深度）；圈的高是寬的幾倍；最淡剩幾成。
uniform vec3 fade_center = vec3(0.0);
uniform float fade_strength : hint_range(0.0, 1.0) = 0.0;
uniform float fade_radius = 1.4;
uniform float fade_soft = 0.8;
uniform float fade_tall = 1.3;
uniform float fade_keep : hint_range(0.0, 1.0) = 0.3;

void vertex() {
	float who = COLOR.a;
	float beat = TIME * mix(6.5, 9.0, fract(who * 7.0)) + who * 40.0;
	VERTEX.y += cheer * jump_height * mix(0.55, 1.0, fract(who * 13.0)) * abs(sin(beat));
}

void fragment() {
	ALBEDO = texture(atlas, UV).rgb * COLOR.rgb;
	vec3 center = (VIEW_MATRIX * vec4(fade_center, 1.0)).xyz;
	// 鏡頭往 -Z 看：z 比較大的離鏡頭近。差不到 0.3 公尺的不算擋到。
	float front = smoothstep(0.3, 1.0, VERTEX.z - center.z);
	vec2 gap = (VERTEX.xy / -VERTEX.z - center.xy / -center.z) * -center.z;
	gap.y /= fade_tall;
	float near = 1.0 - smoothstep(fade_radius, fade_radius + fade_soft, length(gap));
	float opacity = mix(1.0, fade_keep, fade_strength * front * near);
	// 每個像素固定的網點（interleaved gradient noise），鏡頭不動時不會閃。
	float dot_level = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (opacity < dot_level) {
		discard;
	}
}
