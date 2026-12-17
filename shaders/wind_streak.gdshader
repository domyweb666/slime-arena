// 場地事件「強風」的一條風線（WindLines 用）：貼著地面上方的細長平面，UV.x 沿著風向。
// 兩端淡掉（頭細尾粗：順風那一頭比較亮），上下邊也淡掉；fade 控制整批淡入淡出。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 streak_color : source_color = vec4(1.0, 0.95, 0.86, 0.8);
uniform float fade = 1.0;

void fragment() {
	// 順風那一頭（UV.x = 1）最亮，往後拖長變淡。
	float along = smoothstep(0.0, 0.75, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));
	float across = 1.0 - smoothstep(0.25, 0.5, abs(UV.y - 0.5));
	ALBEDO = streak_color.rgb;
	ALPHA = streak_color.a * along * across * fade;
}
