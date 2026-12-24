shader_type spatial;
// 護盾、必殺球外面的光罩：邊緣亮、中間幾乎透明，表面有慢慢流動的六角光紋。亮度相加，看得到裡面的人。
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec4 albedo : source_color = vec4(0.22, 0.72, 1.0, 1.0);

varying vec3 local;

void vertex() {
	local = normalize(VERTEX);
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.6);
	vec2 p = vec2(atan(local.z, local.x) * 3.2, local.y * 5.0) + vec2(TIME * 0.25, -TIME * 0.4);
	vec2 cell = abs(fract(vec2(p.x + 0.5 * floor(p.y), p.y)) - 0.5);
	float web = smoothstep(0.40, 0.50, max(cell.x, cell.y));
	float sweep = 0.5 + 0.5 * sin(local.y * 6.0 - TIME * 4.0);
	vec3 light = albedo.rgb * (rim * 1.25 + web * 0.20 * sweep + 0.05) + vec3(1.0, 1.0, 0.95) * pow(rim, 3.0) * 0.8;
	ALBEDO = light * albedo.a;
}
