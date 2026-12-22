// 史萊姆頭上的配件（小芽、王冠）：一張畫好的圖貼在一片小板子上，板子的底邊中點（模型原點）插在頭頂。
// 板子永遠正對鏡頭，但「往上」跟著身體的頭頂方向在畫面上轉：身體翻滾、前傾、被打歪，配件就跟著倒，
// 擠壓拉伸、變大也照模型的縮放走。鏡頭從哪個角度看都是一張完整的圖，不會轉成側面一條線。
// 躲草半透明用 opacity（SlimeVisual 準備實心、半透明兩份材質，全場共用）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// 鏡頭座標：原點、頭頂方向、橫向（長度就是模型在那個方向的縮放）。
	vec3 origin = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 up_axis = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 side_axis = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	// 頭頂方向在畫面上的方向；剛好正對或背對鏡頭（翻滾中的一瞬間）就先朝畫面上方。
	vec2 up = up_axis.xy;
	up = length(up) > 0.001 * length(up_axis) ? normalize(up) : vec2(0.0, 1.0);
	vec2 side = vec2(up.y, -up.x);
	VERTEX = origin + vec3(side * VERTEX.x * length(side_axis) + up * VERTEX.y * length(up_axis), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 texel = texture(art, UV);
	ALBEDO = texel.rgb;
	ALPHA = texel.a * opacity;
}
