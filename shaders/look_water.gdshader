// 整體風格（水燈夜、木版畫、果凍玩具）的場外水面，LookScenery 用；原本的風格照舊用 ground.gdshader。
// 底色是照世界 Z（畫面上下）走的四段漸層，上面疊兩張灰階圖：水紋（四邊可接、慢慢晃）、石基外圈的浪花（微微漲縮）。
// 圖是 tools/art/looks/draw_arena.py 畫的，只存濃淡，顏色由這裡給，一種風格兩張單色圖就夠，省記憶體。
// 混色在 sRGB 做（跟設計稿的瀏覽器一樣），最後才換成線性；所以顏色參數不寫 source_color。
// 手機效能：不透明、兩次取樣、幾個 sin，沒有 discard（場內那塊直接不鋪網格）。
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec3 color_0 = vec3(0.0);
uniform vec3 color_1 = vec3(0.0);
uniform vec3 color_2 = vec3(0.0);
uniform vec3 color_3 = vec3(0.0);
// 四個顏色各在哪個 Z（公尺，由小到大）。
uniform vec4 stops = vec4(-10.8, -2.3, 5.3, 9.0);
uniform sampler2D lines_mask : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lines_meters = 20.0;
uniform vec3 lines_color = vec3(1.0);
// 水紋晃動的幅度（公尺）、整片慢慢漂的速度（公尺／秒）。
uniform float sway = 0.05;
uniform vec2 drift = vec2(0.0);
// 畫面下半（搖桿、按鈕那一帶）的水紋淡到幾成。
uniform float calm = 0.7;
uniform sampler2D shore_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float shore_meters = 22.0;
uniform vec3 shore_color = vec3(1.0);
// 浪花漲縮幾成。
uniform float shore_breath = 0.004;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float z = ground.y;
	vec3 color = mix(color_0, color_1, clamp((z - stops.x) / (stops.y - stops.x), 0.0, 1.0));
	color = mix(color, color_2, clamp((z - stops.y) / (stops.z - stops.y), 0.0, 1.0));
	color = mix(color, color_3, clamp((z - stops.z) / (stops.w - stops.z), 0.0, 1.0));
	vec2 wave = vec2(sin(ground.y * 1.3 + TIME * 0.9), sin(ground.x * 0.9 + TIME * 0.7));
	float line = texture(lines_mask, (ground + wave * sway + drift * TIME) / lines_meters).r;
	color = mix(color, lines_color, line * mix(1.0, calm, smoothstep(1.0, 7.0, z)));
	float breath = 1.0 + shore_breath * sin(TIME * 1.1 + (ground.x + ground.y) * 0.35);
	float foam = texture(shore_mask, ground * breath / shore_meters + 0.5).r;
	color = mix(color, shore_color, foam);
	ALBEDO = mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), step(0.04045, color));
}
