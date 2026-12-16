// 低多邊形玩具感：每個三角面一個顏色（幾何切面），三段明暗，不吃場景燈光。
shader_type spatial;
render_mode unshaded;

uniform vec3 albedo : source_color = vec3(0.4, 0.85, 0.45);
uniform vec3 light_dir_world = vec3(-0.45, 1.0, 0.55);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 1.0, 1.0);

void fragment() {
	// 用螢幕空間導數算出「這個面」的法線，做出切面感。
	vec3 face_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (face_normal.z < 0.0) {
		face_normal = -face_normal;
	}
	vec3 light_dir = normalize((VIEW_MATRIX * vec4(light_dir_world, 0.0)).xyz);
	float lit = dot(face_normal, light_dir);
	float band = 0.6;
	if (lit > 0.3) {
		band = 1.0;
	} else if (lit > -0.15) {
		band = 0.8;
	}
	vec3 color = albedo * band;
	if (lit > 0.88) {
		color = mix(color, vec3(1.0), 0.28);
	}
	ALBEDO = mix(color, flash_color, flash);
}
