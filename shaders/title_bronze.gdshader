shader_type canvas_item;
// 開始畫面的遊戲名：青銅鑄的字。上亮下暗、中間一道反光，表面有敲打過的細斑。
// 只換亮的字面，描邊（深色）照原樣畫。

uniform float top = 0.0;
uniform float bottom = 200.0;
uniform vec3 light : source_color = vec3(1.0, 0.93, 0.68);
uniform vec3 gold : source_color = vec3(0.91, 0.65, 0.29);
uniform vec3 deep : source_color = vec3(0.55, 0.30, 0.13);

varying vec2 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float y = clamp((at.y - top) / (bottom - top), 0.0, 1.0);
	vec3 metal = mix(light, gold, smoothstep(0.0, 0.42, y));
	metal = mix(metal, deep, smoothstep(0.42, 0.52, y) * 0.55);
	metal = mix(metal, gold, smoothstep(0.52, 0.72, y));
	metal = mix(metal, deep, smoothstep(0.72, 1.0, y) * 0.8);
	float dents = noise(at * 0.09) * 0.6 + noise(at * 0.35) * 0.4;
	metal *= 0.84 + 0.3 * dents;
	COLOR.rgb = mix(COLOR.rgb, metal, step(0.5, COLOR.r));
}
