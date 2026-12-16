// 史萊姆躲在草裡的半透明版身體（像英雄聯盟進草叢）。只在半透明時換上，平常用 slime.gdshader。
shader_type spatial;
render_mode unshaded;

#define SLIME_GHOST
#include "res://shaders/slime_body.gdshaderinc"
