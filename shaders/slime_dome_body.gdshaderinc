// 新三個風格的史萊姆身體：slime_dome.gdshader（平常）與 slime_dome_ghost.gdshader（躲草半透明）共用。
// 一次畫完：身體圖（含描邊）→ 肚子裡的果凍 → 殘血、閃白 → 腮紅 → 臉。圖都是從設計稿截的（tools/art/looks/slime.py）。
// 混色照設計稿在 sRGB 裡混，最後才轉成線性。
#include "res://shaders/slime_dome.gdshaderinc"

uniform sampler2D body_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D face_art : filter_linear_mipmap, repeat_disable;
uniform sampler2D belly_art : filter_linear_mipmap, repeat_disable;
// 設計稿 1 單位是幾公尺（身體寬 100 單位）、身體中心在腳上面幾單位。
uniform float unit = 0.0143;
uniform float center_height = 39.5;
// 描邊往右下多出來的份（木版畫的粗墨邊是歪的）：整個網格往右挪幾單位。
uniform float outline_shift = 0.0;
// 臉往左右、上下挪幾單位，左右壓窄幾成。
uniform vec2 face_shift = vec2(0.0);
uniform float face_squeeze = 1.0;
// 腮紅：顏色（alpha 是濃度）、離中線多遠、多高、半徑。
uniform vec4 blush_color = vec4(0.0);
uniform vec2 blush_center = vec2(33.0, 21.0);
uniform vec2 blush_radius = vec2(7.5, 4.4);
// 肚子裡的果凍：露出幾塊（0～6）、顏色與濃度、反光濃度、跟著身體晃多少（單位）。
uniform float jelly_count = 0.0;
uniform vec4 jelly_color = vec4(1.0, 1.0, 1.0, 0.6);
uniform float jelly_shine = 1.0;
uniform vec2 jelly_sway = vec2(0.0);
// 跟原本的身體同名的參數，SlimeVisual 一起設。
uniform float flash = 0.0;
uniform vec3 flash_color = vec3(1.0);
uniform float hurt = 0.0;
uniform vec3 hurt_color = vec3(0.92, 0.08, 0.12);
#ifdef SLIME_GHOST
uniform float opacity = 1.0;
const float GHOST_EDGE_ALPHA = 0.95;
#endif

// 這一點在設計稿座標的哪裡（往下是正、腳底 y = 0）。
varying vec2 art;

vec3 to_linear(vec3 color) {
	return mix(pow((color + 0.055) / 1.055, vec3(2.4)), color / 12.92, lessThan(color, vec3(0.04045)));
}

void vertex() {
	vec3 center;
	vec3 side_local;
	vec2 side;
	vec2 up;
	dome_axes(MODELVIEW_MATRIX, center, side_local, side, up);
	vec2 flat_point = vec2(dot(VERTEX, side_local) + outline_shift * unit, VERTEX.y);
	art = vec2(flat_point.x / unit, -flat_point.y / unit - center_height);
	VERTEX = center + vec3(side * flat_point.x + up * flat_point.y, 0.0);
	POSITION = dome_clip(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, 0.4);
}

void fragment() {
	vec2 body_uv = (art + vec2(60.0, 100.0)) / 120.0;
	vec4 body = texture(body_art, body_uv);
	vec3 color = body.rgb;
	float inside = body.a;

	vec3 bits = texture(belly_art, body_uv - jelly_sway / 120.0).rgb;
	float shown = clamp(jelly_count - floor(bits.b * 255.0 / 42.0), 0.0, 1.0) * inside;
	color = mix(color, jelly_color.rgb, bits.r * jelly_color.a * shown);
	color = mix(color, vec3(1.0), bits.g * jelly_shine * shown);

	// 殘血變紅：照原本的亮暗換成紅的，亮的地方（反光）留著。
	float light = dot(color, vec3(0.3, 0.59, 0.11));
	vec3 red = mix(hurt_color * (0.35 + 0.95 * light), vec3(1.0), smoothstep(0.75, 1.0, light) * 0.75);
	// 線性地混、混得比原本的數字多一點：綠的混紅才不會變成泥巴色。
	color = sqrt(mix(color * color, red * red, sqrt(hurt)));
	// 閃白只閃描邊裡面，輪廓留著才看得出是誰。
	color = mix(color, flash_color, flash * inside);

	vec2 on_face = art - face_shift;
	on_face.x /= face_squeeze;
	vec2 cheek = (vec2(abs(on_face.x), on_face.y) - vec2(blush_center.x, -blush_center.y)) / blush_radius;
	float cheek_distance = length(cheek);
	float cheek_edge = fwidth(on_face.y) / blush_radius.y;
	color = mix(color, blush_color.rgb, blush_color.a * inside * (1.0 - smoothstep(1.0 - cheek_edge, 1.0 + cheek_edge, cheek_distance)));
	vec4 mark = texture(face_art, (on_face + vec2(40.0, 70.0)) / 80.0);
	color = mix(color, mark.rgb, mark.a);

	ALBEDO = to_linear(color);
#ifdef SLIME_GHOST
	// 躲在草裡：中間半透明，邊緣一圈亮的（跟原本的一樣，拿糊掉的遮罩當離輪廓多近），臉與描邊留著。
	float rim = smoothstep(0.08, 0.4, 1.0 - textureLod(body_art, body_uv, 5.0).a) * clamp((1.0 - opacity) * 2.0, 0.0, 1.0);
	ALBEDO = mix(ALBEDO, vec3(1.0), rim * inside * 0.5);
	ALPHA = mix(opacity, max(opacity, GHOST_EDGE_ALPHA), max(max(1.0 - inside, rim), mark.a * 0.7));
#endif
}
