// 必殺球的球身：斜斜的彩色條紋（球自己轉，條紋就跟著轉），跟金色問號箱、扁扁的技能書一眼分得開。
// flat_style（平塗）：四色硬邊條紋（色票 AMBER／PINK／PURPLE／TEAL）、左上光、暗面壓一階描邊色、左上一個奶油色亮點；
// 外框另外用 outline_flat.gdshader（next_pass）。
// 卡通：平滑的彩虹色＋邊緣一圈白光＋亮點，外框用 outline.gdshader。
// flash：被打中時閃白（0～1）。
shader_type spatial;
render_mode unshaded;

uniform bool flat_style = false;
uniform vec3 color_0 : source_color = vec3(0.9765, 0.6392, 0.1059);
uniform vec3 color_1 : source_color = vec3(0.7373, 0.2902, 0.6078);
uniform vec3 color_2 : source_color = vec3(0.4745, 0.2275, 0.5020);
uniform vec3 color_3 : source_color = vec3(0.1255, 0.8392, 0.7804);
uniform vec3 ink_color : source_color = vec3(0.1333, 0.1098, 0.1020);
uniform vec3 highlight_color : source_color = vec3(0.9961, 0.9529, 0.7529);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// 條紋幾圈（經度方向分幾組四色）。
uniform float stripe_sets = 2.0;

varying vec3 local_normal;

void vertex() {
	local_normal = NORMAL;
}

vec3 hard_band(float t) {
	float slot = floor(fract(t) * 4.0);
	if (slot < 0.5) {
		return color_0;
	} else if (slot < 1.5) {
		return color_1;
	} else if (slot < 2.5) {
		return color_2;
	}
	return color_3;
}

vec3 rainbow(float hue) {
	vec3 k = clamp(abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	return mix(vec3(1.0), k, 0.6);
}

void fragment() {
	vec3 n = normalize(local_normal);
	// 經度加一點緯度：條紋是斜的，轉起來像在捲。
	float t = (atan(n.z, n.x) / TAU + 0.5) * stripe_sets + n.y * 0.35;
	// NORMAL 在 fragment 是鏡頭座標：+Z 朝鏡頭。光固定從畫面左上來。
	vec3 view_normal = normalize(NORMAL);
	float lit = dot(view_normal, normalize(vec3(-0.45, 0.6, 0.65)));
	vec3 color;
	if (flat_style) {
		color = hard_band(t);
		if (lit < -0.05) {
			color = mix(color, ink_color, 0.3);
		}
		if (lit > 0.9) {
			color = highlight_color;
		}
	} else {
		color = rainbow(fract(t * 0.5 + TIME * 0.08));
		color *= 0.78 + 0.3 * clamp(lit, 0.0, 1.0);
		float rim = pow(1.0 - clamp(view_normal.z, 0.0, 1.0), 2.5);
		color += vec3(rim * 0.55);
		color += vec3(pow(clamp(lit, 0.0, 1.0), 24.0) * 0.8);
	}
	ALBEDO = mix(color, vec3(1.0), flash);
}
