// 新整體風格（水燈夜、木版畫、果凍玩具）場上的小東西：果凍、技能書、問號箱。一張正對鏡頭的板子，圖是設計稿截下來的。
// 大小、壓扁拉長照節點的縮放（X 是寬、Y 是高），歪幾度照節點繞直立軸轉的角度，所以同一種東西全場共用一份材質。
// 板子的下緣會插進地板：只把深度往鏡頭挪（畫面上的位置不動），就不會被地板吃掉，站在前面的史萊姆照樣擋得住它。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
// 節點原點下面多長還在地面上（公尺）：放在地上的是 0，浮在半空的（書、問號箱）大約是離地高度除以 0.57。
uniform float clearance = 0.0;
// 深度固定往鏡頭多挪多少（公尺），與低於地面的部分每公尺再挪多少（俯角 55 度：tan 35 度 = 0.7）。
const float LIFT = 0.06;
const float SINK = 0.72;

void vertex() {
	vec3 across = MODEL_MATRIX[0].xyz;
	float roll = atan(-across.z, across.x);
	vec2 point = VERTEX.xy * vec2(length(across), length(MODEL_MATRIX[1].xyz));
	point = vec2(point.x * cos(roll) - point.y * sin(roll), point.x * sin(roll) + point.y * cos(roll));
	vec4 view = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	view.xy += point;
	POSITION = PROJECTION_MATRIX * view;
	vec4 nearer = PROJECTION_MATRIX * (view + vec4(0.0, 0.0, LIFT + SINK * max(-point.y - clearance, 0.0), 0.0));
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

void fragment() {
	vec4 color = texture(picture, UV);
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
