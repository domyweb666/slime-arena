shader_type spatial;
// 大劍客掉進地洞時用的材質：地板是一整片平的，洞只是貼在上面的一張圖，低於地面的身體本來會整個被地板擋掉。
// 這裡把整個人沿著視線往鏡頭拉近一點（畫面上的位置不變），蓋過地板；低於地面又不在洞口裡看得到的地方就不畫，
// 所以近的那一側洞緣會擋住身體，越深越黑。顏色跟 assets/gladiator/gladiator_team.gdshader 一樣。
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.86, 0.10, 0.07);
// 洞的中心（世界）、半寬、多深之後全黑（公尺）、洞的顏色。
uniform vec3 pit_center;
uniform float pit_half = 0.6;
uniform float dark_depth = 1.7;
uniform vec3 hole_color : source_color = vec3(0.08, 0.05, 0.06);
// 最低的地方離地面多深：往鏡頭拉多少照這個算。
uniform float lowest = 2.8;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float above = CAMERA_POSITION_WORLD.y;
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	seen.xyz *= (above - 0.12) / (above + lowest);
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float deep = -at.y;
	if (deep > 0.0) {
		vec3 eye = CAMERA_POSITION_WORLD;
		vec2 mouth = eye.xz + (at.xz - eye.xz) * (eye.y / (eye.y + deep)) - pit_center.xz;
		if (max(abs(mouth.x), abs(mouth.y)) > pit_half) {
			discard;
		}
	}
	vec3 base = texture(base_tex, UV).rgb;
	float mask = texture(mask_tex, UV).r;
	float dark = clamp(deep / dark_depth, 0.0, 1.0);
	ALBEDO = base * mix(vec3(1.0), team_color, mask) * (1.0 - dark);
	EMISSION = hole_color * dark;
	ROUGHNESS = 0.9;
}
