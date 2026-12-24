// 角色的光：暖主光從畫面左上後方來，冷環境光，左上緣一圈亮邊。全部在這裡算，不吃場景的燈（少三盞即時燈）。
// normal、view 都是鏡頭座標；place 是 INV_VIEW_MATRIX，換回世界方向用。
const vec3 S2_TO_SUN = vec3(-0.55, 0.79, -0.27);

vec3 hero_light(vec3 albedo, float gloss, vec3 normal, vec3 view, mat4 place) {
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
	return lit / (1.0 + 0.22 * lit);
}
