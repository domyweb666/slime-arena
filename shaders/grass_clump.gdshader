// 新場景的堆疊草叢（GrassClump 長出來的網格）：顏色是頂點色（根深尖亮），三階明暗跟 nature_toon 同一套，兩面都畫。
// 葉子越高搖得越多（微風），每叢照自己在世界的位置錯開，不會整片一起擺。
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 light_dir_world = vec3(-0.45, 1.0, 0.55);
uniform float mid_band = 0.88;
uniform float shadow_band = 0.74;
uniform float sway_amount = 0.035;
uniform float sway_speed = 1.6;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = origin.x * 0.7 + origin.z * 0.5;
	float bend = VERTEX.y * VERTEX.y;
	VERTEX.x += sin(TIME * sway_speed + phase) * sway_amount * bend;
	VERTEX.z += cos(TIME * sway_speed * 0.8 + phase) * sway_amount * 0.5 * bend;
}

vec3 srgb_to_linear(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

void fragment() {
	vec3 base = srgb_to_linear(COLOR.rgb);
	vec3 normal = FRONT_FACING ? world_normal : -world_normal;
	float lit = dot(normalize(normal), normalize(light_dir_world));
	float band = shadow_band;
	if (lit > 0.3) {
		band = 1.0;
	} else if (lit > -0.15) {
		band = mid_band;
	}
	ALBEDO = base * band;
}
