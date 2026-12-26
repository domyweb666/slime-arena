shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform float pixels_720 = 2.0;
uniform vec3 ink : source_color = vec3(0.10, 0.06, 0.05);
void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec4 clip = PROJECTION_MATRIX * vec4(p, 1.0);
	float px = 2.0 * clip.w / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y) * VIEWPORT_SIZE.y / 720.0;
	VERTEX = p + n * px * pixels_720 + normalize(p) * px * 1.5;
	NORMAL = n;
}
void fragment() { ALBEDO = ink; }
