shader_type spatial;
// 看台上的觀眾：顏色跟原本的不打光材質一樣（貼圖 × 頂點色）。cheer 0～1，越大跳得越高。
// 頂點色的 alpha 是每個人自己的亂數（assets/arena/README.md），拿來錯開，才不會整片一起上下。
render_mode unshaded;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cheer : hint_range(0.0, 1.0) = 0.0;
uniform float jump_height = 0.6;

void vertex() {
	float who = COLOR.a;
	float beat = TIME * mix(6.5, 9.0, fract(who * 7.0)) + who * 40.0;
	VERTEX.y += cheer * jump_height * mix(0.55, 1.0, fract(who * 13.0)) * abs(sin(beat));
}

void fragment() {
	ALBEDO = texture(atlas, UV).rgb * COLOR.rgb;
}
