// 擊殺閃一下：整個 3D 畫面（HUD 底下）先反相一瞬間，再蓋一層奶油白淡掉。
// 兩個數字都是 0 的時候 ScreenFlash 會把整層藏起來，平常不花效能。
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
// 反相多少（0 = 原色，1 = 完全反相）。
uniform float invert : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.949, 0.863, 1.0);
// 蓋多少閃光色（0 = 不蓋）。
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// 平塗（手繪特效風）：閃光不是整片半透明淡掉，而是一圈實心的閃光色從畫面四周蓋進來、
// 中間留一個邊緣參差帶尖的洞，洞一拍一拍變大、把閃光色撕到畫面外。
uniform bool hard_edge = false;
// 洞的半徑（畫面高 = 1；1.1 左右整個畫面都在洞裡）。
uniform float hole = 0.0;
// 這一拍的編號：每拍把洞邊的尖角重抽一次。
uniform float redraw = 0.0;
// 洞邊一圈有幾個尖角。
const float HOLE_TIPS = 13.0;

float hash_1(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

void fragment() {
	vec3 color = texture(screen_texture, SCREEN_UV).rgb;
	color = mix(color, vec3(1.0) - color, invert);
	if (hard_edge) {
		if (flash > 0.0) {
			vec2 point = (SCREEN_UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
			float around = atan(point.y, point.x) / TAU + 0.5;
			// 每個尖角佔的角度不等寬、長短也不一樣。
			float cell = around * HOLE_TIPS + redraw * 0.37;
			float index = floor(cell);
			float peak = 0.3 + 0.4 * hash_1(index + redraw * 17.0);
			float f = fract(cell);
			float tooth = f < peak ? f / peak : (1.0 - f) / (1.0 - peak);
			float tip = hash_1(mod(index, HOLE_TIPS) * 3.1 + redraw * 5.0);
			float edge = hole * (0.72 + 0.55 * tip * pow(tooth, 1.6));
			if (length(point) > edge) {
				color = flash_color.rgb;
			}
		}
	} else {
		color = mix(color, flash_color.rgb, flash);
	}
	COLOR = vec4(color, 1.0);
}
