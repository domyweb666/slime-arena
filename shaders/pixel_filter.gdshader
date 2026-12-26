shader_type canvas_item;
// 像素風濾鏡（多米 2026-12-26）：把底下畫好的 3D 畫面併成一格一格、顏色收成幾階。介面在上面一層，不受影響。
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
// 畫面由上到下切成幾格；每格一定是整數個螢幕像素，格子才會一樣大。
uniform float rows = 270.0;
// 每個顏色分幾階、階與階之間交錯點的強度（0 = 不交錯）、色彩加濃、格子邊緣加銳利。
uniform float steps = 12.0;
uniform float dither = 0.25;
uniform float saturation = 1.12;
uniform float sharpen = 0.25;
// 跟旁邊差不到這麼多的當成雜點抹平（泥地、草皮變成一塊一塊），差更多的是輪廓，留著。
uniform float smooth_below = 0.16;

const mat4 BAYER = mat4(
	vec4(0.0, 8.0, 2.0, 10.0), vec4(12.0, 4.0, 14.0, 6.0),
	vec4(3.0, 11.0, 1.0, 9.0), vec4(15.0, 7.0, 13.0, 5.0));

vec3 at_cell(vec2 cell, float block, vec2 texel) {
	return textureLod(screen, (cell + 0.5) * block * texel, 0.0).rgb;
}

void fragment() {
	float block = max(1.0, round(1.0 / SCREEN_PIXEL_SIZE.y / rows));
	vec2 cell = floor(FRAGCOORD.xy / block);
	// 一格取四點平均，細的東西（劍、繩子）走動時才不會一閃一閃。
	vec3 color = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 offset = vec2(float(i % 2), float(i / 2)) * 0.5 + 0.25;
		color += textureLod(screen, (cell + offset) * block * SCREEN_PIXEL_SIZE, 0.0).rgb * 0.25;
	}
	vec3 around = (at_cell(cell + vec2(1.0, 0.0), block, SCREEN_PIXEL_SIZE) + at_cell(cell - vec2(1.0, 0.0), block, SCREEN_PIXEL_SIZE)
		+ at_cell(cell + vec2(0.0, 1.0), block, SCREEN_PIXEL_SIZE) + at_cell(cell - vec2(0.0, 1.0), block, SCREEN_PIXEL_SIZE)) * 0.25;
	float edge = smoothstep(smooth_below * 0.4, smooth_below, length(color - around));
	color = max(mix(mix(color, around, 0.8), color + (color - around) * sharpen, edge), vec3(0.0));
	color = max(mix(vec3(dot(color, vec3(0.299, 0.587, 0.114))), color, saturation), vec3(0.0));
	ivec2 spot = ivec2(cell) % 4;
	float shift = ((BAYER[spot.x][spot.y] + 0.5) / 16.0 - 0.5) * dither;
	COLOR = vec4(clamp(floor(color * steps + 0.5 + shift) / steps, 0.0, 1.0), 1.0);
}
