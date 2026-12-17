// 擊殺閃一下：整個 3D 畫面（HUD 底下）先反相一瞬間，再蓋一層奶油白淡掉。
// 兩個數字都是 0 的時候 ScreenFlash 會把整層藏起來，平常不花效能。
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
// 反相多少（0 = 原色，1 = 完全反相）。
uniform float invert : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.949, 0.863, 1.0);
// 蓋多少閃光色（0 = 不蓋）。
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 color = texture(screen_texture, SCREEN_UV).rgb;
	color = mix(color, vec3(1.0) - color, invert);
	color = mix(color, flash_color.rgb, flash);
	COLOR = vec4(color, 1.0);
}
