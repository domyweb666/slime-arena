// 必殺球的球身：斜斜的彩色條紋（球自己轉，條紋就跟著轉），跟金色問號箱、扁扁的技能書一眼分得開。
// flat_style：一顆會發光的水晶球——深藍的球心、裡面金白色的光一直捲、邊緣一圈青白的亮邊；不加外框。
// 卡通：平滑的彩虹色＋邊緣一圈白光＋亮點，外框用 outline.gdshader。
// flash：被打中時閃白（0～1）。
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform bool flat_style = false;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// 條紋幾圈（經度方向分幾組四色）。
uniform float stripe_sets = 2.0;

varying vec3 local_normal;

void vertex() {
	local_normal = NORMAL;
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
		// 兩股光在球裡面互相捲，球轉的時候跟著轉。
		vec3 q = n * 3.0 + vec3(0.0, TIME * 0.5, 0.0);
		q += sin(q.yzx * 1.7 + TIME * 0.9) * 0.7;
		q += sin(q.zxy * 2.9 - TIME * 0.7) * 0.35;
		float vein = pow(1.0 - abs(sin(q.x + q.y * 0.7 + q.z)), 5.0);
		float cloud = 0.5 + 0.5 * sin(q.x * 1.3 - q.z * 1.1);
		float edge = pow(1.0 - clamp(view_normal.z, 0.0, 1.0), 2.2);
		color = mix(vec3(0.006, 0.030, 0.13), vec3(0.03, 0.26, 0.70), cloud * cloud);
		color += vec3(1.0, 0.72, 0.26) * vein * 1.1;
		color += vec3(0.30, 0.80, 1.0) * edge * 1.3;
		color += vec3(1.0, 0.98, 0.9) * pow(clamp(lit, 0.0, 1.0), 40.0) * 0.9;
	} else {
		color = rainbow(fract(t * 0.5 + TIME * 0.08));
		color *= 0.78 + 0.3 * clamp(lit, 0.0, 1.0);
		float rim = pow(1.0 - clamp(view_normal.z, 0.0, 1.0), 2.5);
		color += vec3(rim * 0.55);
		color += vec3(pow(clamp(lit, 0.0, 1.0), 24.0) * 0.8);
	}
	ALBEDO = mix(color, vec3(1.0), flash);
}
