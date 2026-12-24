// 水燈夜的暖光點：石燈的光暈、慢慢飄的螢火蟲。永遠正對鏡頭的一組方片，一個 MultiMesh 一次畫完，LookScenery 用。
// 不用貼圖也不用 glow 後製：光暈是算出來的放射漸層（照設計稿 battle.py 的 warm），中間可以有一顆實心的亮點。
//   INSTANCE_CUSTOM.x = 光暈半徑（公尺）
//   INSTANCE_CUSTOM.y = 亮點半徑占光暈的比例（0 = 沒有亮點）
//   INSTANCE_CUSTOM.z = 自己的節奏（弧度）
//   INSTANCE_CUSTOM.w = 飄多遠（公尺，0 = 不動、也不閃）
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 inner_color : source_color = vec3(1.0, 0.698, 0.302);
uniform vec3 outer_color : source_color = vec3(1.0, 0.49, 0.2);
uniform vec3 core_color : source_color = vec3(1.0, 0.914, 0.659);
uniform float strength = 0.85;

varying vec2 spot;
varying float core;
varying float light;

void vertex() {
	float phase = INSTANCE_CUSTOM.z;
	float reach = INSTANCE_CUSTOM.w;
	vec3 center = MODEL_MATRIX[3].xyz + reach * vec3(
		sin(TIME * 0.31 + phase) + 0.4 * sin(TIME * 0.83 + phase * 2.3),
		0.35 * sin(TIME * 0.57 + phase * 1.9),
		sin(TIME * 0.27 + phase * 3.1));
	spot = UV * 2.0 - 1.0;
	core = INSTANCE_CUSTOM.y;
	light = reach > 0.0 ? 0.65 + 0.35 * sin(TIME * 1.7 + phase * 5.0) : 1.0;
	vec3 view = (VIEW_MATRIX * vec4(center, 1.0)).xyz;
	view.xy += vec2(spot.x, -spot.y) * INSTANCE_CUSTOM.x;
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	float d = length(spot);
	// 稿子的漸層：中心 0.95、35% 處 0.42、邊緣 0。線性混色下同樣的不透明度會太亮，用次方壓回來。
	float a = d < 0.35 ? mix(0.95, 0.42, d / 0.35) : mix(0.42, 0.0, clamp((d - 0.35) / 0.65, 0.0, 1.0));
	a = pow(a * strength, 1.6) * light;
	float dot_edge = core > 0.0 ? 1.0 - smoothstep(core * 0.75, core * 1.1, d) : 0.0;
	ALBEDO = mix(mix(inner_color, outer_color, clamp(d * 2.0, 0.0, 1.0)), core_color, dot_edge);
	ALPHA = max(a, dot_edge * light);
}
