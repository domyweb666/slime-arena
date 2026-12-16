// 史萊姆身體：果凍感。圓滑的兩段明暗＋大塊亮面反光＋邊緣透光，不吃場景燈光。
// flash／flash_color 跟 toon.gdshader 一樣，受擊閃白與復活閃爍照舊能用。
// 本體寫在 slime_body.gdshaderinc，跟躲草的半透明版共用。
shader_type spatial;
render_mode unshaded;

#include "res://shaders/slime_body.gdshaderinc"
