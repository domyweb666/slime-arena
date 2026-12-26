// 地上標記共用的手繪感：不發光，像用顏料刷在泥地上（多米 2026-12-26：圈要跟場地的畫風合）。

float paint_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float paint_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(paint_hash(i), paint_hash(i + vec2(1.0, 0.0)), f.x),
		mix(paint_hash(i + vec2(0.0, 1.0)), paint_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 把太亮太純的顏色壓到跟場地同一組色調。
vec3 paint_tone(vec3 color) {
	return mix(vec3(dot(color, vec3(0.299, 0.587, 0.114))), color, 0.93) * vec3(0.74, 0.70, 0.64);
}
