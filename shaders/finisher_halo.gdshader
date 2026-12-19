// 必殺球與「三連斬」光環：永遠面向鏡頭的一張方形，畫一圈彩色光環加幾道轉動的光芒。
// 擺在球（或角色身體）的正中間，不透明的球身會擋住中間，看起來就是一圈光從後面透出來。
// flat_style（平塗）：硬邊——外圈四色分段環（色票）夾兩條描邊色細邊、裡面幾道奶油色尖光芒。
// 卡通：柔邊——彩虹光暈加柔和的光芒。
// intensity：整體不透明度（閃爍、淡出用）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform bool flat_style = false;
uniform vec3 color_0 : source_color = vec3(0.9765, 0.6392, 0.1059);
uniform vec3 color_1 : source_color = vec3(0.7373, 0.2902, 0.6078);
uniform vec3 color_2 : source_color = vec3(0.4745, 0.2275, 0.5020);
uniform vec3 color_3 : source_color = vec3(0.1255, 0.8392, 0.7804);
uniform vec3 ink_color : source_color = vec3(0.1333, 0.1098, 0.1020);
uniform vec3 core_color : source_color = vec3(0.9961, 0.9529, 0.7529);
// 每秒轉幾弧度。
uniform float spin_speed = 1.2;
// 幾道光芒。
uniform float rays = 8.0;
// 光芒從半徑的幾成開始畫（裡面被球身擋住）。
uniform float inner = 0.4;
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// 面向鏡頭（跟 StandardMaterial3D 的 BILLBOARD_ENABLED 一樣），保留節點本身的縮放。
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec3 band(float t, bool hard) {
	float x = fract(t) * 4.0;
	if (hard) {
		x = floor(x);
	}
	vec3 a = color_0;
	vec3 b = color_1;
	float f = fract(x);
	if (x >= 3.0) {
		a = color_3;
		b = color_0;
	} else if (x >= 2.0) {
		a = color_2;
		b = color_3;
	} else if (x >= 1.0) {
		a = color_1;
		b = color_2;
	}
	return hard ? a : mix(a, b, smoothstep(0.0, 1.0, f));
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float d = length(point);
	if (d > 1.0) {
		discard;
	}
	float around = atan(point.y, point.x) / TAU + 0.5;
	float turn = TIME * spin_speed / TAU;
	// 光芒：繞一圈 rays 道，越往外越細。
	float ray_phase = fract((around + turn) * rays);
	float ray_width = 0.16 * (1.0 - smoothstep(inner, 0.78, d));
	vec3 color;
	float alpha;
	if (flat_style) {
		float ring = step(0.76, d) * step(d, 0.9);
		float edge = (step(0.72, d) * step(d, 0.76)) + (step(0.9, d) * step(d, 0.94));
		float ray = step(abs(ray_phase - 0.5), ray_width) * step(inner, d) * step(d, 0.76);
		color = core_color;
		alpha = ray * 0.9;
		if (ring > 0.5) {
			color = band(around - turn * 0.5, true);
			alpha = 1.0;
		}
		if (edge > 0.5) {
			color = ink_color;
			alpha = 1.0;
		}
	} else {
		float ring_glow = exp(-pow((d - 0.8) / 0.09, 2.0));
		float soft = 1.0 - smoothstep(inner, 1.0, d);
		float ray = pow(max(cos((ray_phase - 0.5) * PI), 0.0), 18.0) * soft;
		color = mix(band(around - turn * 0.5, false), core_color, 0.25 + ray * 0.5);
		alpha = clamp(ring_glow * 0.95 + ray * 0.6 + soft * 0.22, 0.0, 1.0);
	}
	ALBEDO = color;
	ALPHA = alpha * intensity;
}
