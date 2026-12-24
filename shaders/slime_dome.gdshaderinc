// 水燈夜／木版畫／果凍玩具的史萊姆共用：深度與圖的座標（身體、配件、護盾都 include）。
// 身體是一顆往後仰、正面朝鏡頭的饅頭（SlimeVisual 把仰角乘進 Yaw），畫面上跟設計稿一樣是正面看的樣子。
// 網格是立體的（殘影照它畫），但畫本體時壓平到「過身體中心、平行於畫面」的平面上，輪廓跟圖才永遠對得起來。
//
// 深度：往後仰的身體頂端其實在腳後面一公尺多，照實寫會插進牆裡、該擋住的東西也擋錯。
// 所以只把深度換掉：以腳底為準，畫面上比腳高多少就往鏡頭靠多少（像直直站著）；比腳低的那一點點也往鏡頭靠，才不會被地板吃掉。
// 畫面上的位置不變，也不在 fragment 寫 DEPTH（early-z 照常）。

// xyz：腳底的世界座標；w：深度再往鏡頭多靠幾公尺（跳在空中時，才不會被自己的拖尾蓋住臉）。SlimeVisual 每幀給。
instance uniform vec4 foot = vec4(0.0);
// 畫面上比腳高 1 公尺，深度往鏡頭靠幾公尺（sin 55 度＝鏡頭俯角）；比腳低 1 公尺靠幾公尺（地板在畫面下方每公尺近 0.7）。
const float DOME_UPRIGHT = 0.82;
const float DOME_BELOW = 0.75;

vec4 dome_clip(vec3 view_position, mat4 view, mat4 projection, float lift) {
	vec3 base = (view * vec4(foot.xyz, 1.0)).xyz;
	float up = view_position.y * base.z / view_position.z - base.y;
	float z = base.z + lift + foot.w + max(up * DOME_UPRIGHT, -up * DOME_BELOW);
	vec4 clip = projection * vec4(view_position, 1.0);
	vec4 depth = projection * vec4(0.0, 0.0, z, 1.0);
	clip.z = depth.z / depth.w * clip.w;
	return clip;
}

// 視線方向上的偏移投到「身體中心那個平行於畫面的平面」上。
vec2 dome_flat(vec3 direction, vec3 center) {
	return direction.xy - center.xy * (direction.z / center.z);
}

// 身體的「橫」與「上」在畫面上的方向與長度（模型座標 1 公尺在畫面平面上走多少）。
// 上＝身體自己的軸，朝鏡頭或背鏡頭倒的時候只壓短一點（饅頭從哪邊看都差不多一樣高）。
// side_local 是「橫」在模型座標裡的方向。
void dome_axes(mat4 model_view, out vec3 center, out vec3 side_local, out vec2 side, out vec2 up) {
	center = (model_view * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	mat3 turn = mat3(model_view);
	vec3 up_view = turn * vec3(0.0, 1.0, 0.0);
	vec3 to_eye = -(inverse(turn) * center);
	side_local = vec3(to_eye.z, 0.0, -to_eye.x);
	float side_length = length(side_local);
	side_local = side_length > 0.0001 * length(to_eye) ? side_local / side_length : vec3(1.0, 0.0, 0.0);
	vec3 side_view = turn * side_local;
	side = dome_flat(side_view, center);
	float slant = length(cross(normalize(up_view), normalize(center)));
	float thick = 0.9 * length(side_view) / length(up_view);
	up = dome_flat(up_view, center) / max(slant, 0.02) * sqrt(slant * slant + thick * thick * (1.0 - slant * slant));
}
