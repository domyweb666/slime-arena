// 角色的光：暖主光從畫面左上後方來，冷環境光，左上緣一圈亮邊。全部在這裡算，不吃場景的燈（少三盞即時燈）。
// normal、view 都是鏡頭座標；place 是 INV_VIEW_MATRIX，換回世界方向用。
const vec3 S2_TO_SUN = vec3(-0.55, 0.79, -0.27);

// 厚塗畫風（多米 2026-12-26）：角色彩度、亮度往上推一點，左上緣一道畫上去的亮邊，跟變淡的場地分開。
const float S2_SATURATION = 1.12;
const float S2_LIFT = 1.26;

// 沒有貼圖的零件（Sculta 做的）只有一片純色：壓暗一點、朝下的面再暗，才不會像塑膠。
vec3 plain_part(vec3 color, vec3 normal, mat4 place) {
	float up = normalize(mat3(place) * normal).y * 0.5 + 0.5;
	return color * mix(0.34, 0.66, smoothstep(0.15, 0.95, up));
}

vec3 hero_light(vec3 albedo, float gloss, vec3 normal, vec3 view, mat4 place) {
	albedo = max(mix(vec3(dot(albedo, vec3(0.299, 0.587, 0.114))), albedo, S2_SATURATION), vec3(0.0)) * S2_LIFT;
	vec3 n = normalize(mat3(place) * normal);
	vec3 v = normalize(mat3(place) * view);
	float key = clamp(dot(n, S2_TO_SUN) * 0.62 + 0.38, 0.0, 1.0);
	key = smoothstep(0.08, 0.92, key);
	vec3 sky = mix(vec3(0.26, 0.21, 0.27), vec3(0.42, 0.50, 0.72), n.y * 0.5 + 0.5);
	float front = clamp(n.z * 0.8 + 0.2, 0.0, 1.0);
	vec3 lit = albedo * (sky + vec3(1.22, 1.03, 0.74) * key + vec3(0.16, 0.11, 0.09) * front);
	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0) * clamp(dot(n, S2_TO_SUN) + 0.35, 0.0, 1.0);
	lit += (albedo * 0.7 + 0.18) * vec3(1.0, 0.88, 0.62) * rim * 0.95;
	vec3 h = normalize(S2_TO_SUN + v);
	lit += gloss * (vec3(1.0, 0.95, 0.80) * pow(clamp(dot(n, h), 0.0, 1.0), 22.0) * 0.60 + albedo * vec3(0.05, 0.10, 0.18));
	// 最亮的地方收一下，青銅和刃才不會整片發白。
	lit = lit / (1.0 + 0.22 * lit);
	float edge = smoothstep(0.50, 0.72, 1.0 - clamp(dot(n, v), 0.0, 1.0)) * smoothstep(-0.25, 0.35, dot(n, S2_TO_SUN));
	return lit + (albedo * 0.62 + 0.16) * vec3(1.0, 0.86, 0.58) * edge * 0.85;
}

// 臉（多米 2026-12-28 選的「臉更明顯」）：只把臉打亮，幾乎不分向光背光；眼白更白、眉毛和眼線更深。albedo 是臉的貼圖顏色。
vec3 face_light(vec3 albedo, vec3 normal, vec3 view, mat4 place) {
	float top = max(albedo.r, max(albedo.g, albedo.b));
	float low = min(albedo.r, min(albedo.g, albedo.b));
	float grey = dot(albedo, vec3(0.299, 0.587, 0.114));
	float white = smoothstep(0.34, 0.18, (top - low) / max(top, 0.001)) * smoothstep(0.16, 0.34, grey);
	float dark = 1.0 - smoothstep(0.03, 0.13, grey);
	// 皮膚：亮的更亮，皺紋、鼻影留深一點。
	vec3 skin = albedo * mix(0.70, 1.28, smoothstep(0.10, 0.42, grey));
	vec3 paint = mix(mix(skin, vec3(1.02, 1.12, 1.22), white), albedo * 0.30, dark);
	vec3 even = paint * vec3(1.58, 1.38, 1.24);
	even = even / (1.0 + 0.22 * even);
	return mix(hero_light(paint, 0.0, normal, view, place), even, 0.65);
}
