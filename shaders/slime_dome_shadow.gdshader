// 新三個風格貼地的影子（史萊姆、果凍、書、木箱共用），一片板子畫完：
// 光暈（水燈夜身體發的光）→ 影子（實心橢圓，或木版畫的一排刻線）→ 影子中間透出來的身體色（果凍玩具）。
// 貼在 2×2 的 PlaneMesh 上，大小由 scale 決定（LookSlime.place_shadow）。
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.5);
// 影子橢圓在板子上的中心與半徑（板子是 -1～1）。
uniform vec2 shadow_center = vec2(0.0);
uniform vec2 shadow_radius = vec2(1.0);
// 大於 0：改成幾條橫的刻線，與線半粗（占行距的比例）、刻線兩頭圓角用的寬高比。
uniform float hatch_rows = 0.0;
uniform float hatch_weight = 0.3;
uniform float hatch_aspect = 5.0;
// 光暈蓋滿整片板子；tint 是影子中間的身體色與它的中心、半徑。
uniform vec4 halo_color : source_color = vec4(0.0);
uniform float halo_strength = 1.0;
uniform vec4 tint_color : source_color = vec4(0.0);
uniform vec2 tint_center = vec2(0.0);
uniform vec2 tint_radius = vec2(0.5);
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void over(inout vec4 under, vec3 color, float amount) {
	float alpha = amount + under.a * (1.0 - amount);
	under = vec4(mix(under.rgb, color, alpha > 0.0 ? amount / alpha : 0.0), alpha);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 s = (p - shadow_center) / shadow_radius;
	float shape;
	if (hatch_rows > 0.5) {
		float row = clamp(floor((s.y * 0.5 + 0.5) * hatch_rows), 0.0, hatch_rows - 1.0);
		float middle = (row + 0.5) * 2.0 / hatch_rows - 1.0;
		vec2 gap = vec2(max(abs(s.x) - sqrt(1.0 - middle * middle), 0.0) * hatch_aspect, (s.y - middle) * hatch_rows * 0.5);
		float d = length(gap);
		float e = fwidth(s.y) * hatch_rows * 0.5;
		shape = 1.0 - smoothstep(hatch_weight - e * 0.5, hatch_weight + e * 0.5, d);
	} else {
		float d = length(s);
		float e = fwidth(d) * 1.5;
		shape = 1.0 - smoothstep(1.0 - e, 1.0, d);
	}
	float r = length(p);
	// 照設計稿的漸層：中心 0.72、半徑一半 0.24、邊緣 0。
	float halo = r < 0.5 ? mix(1.0, 0.333, r * 2.0) : mix(0.333, 0.0, min(r * 2.0 - 1.0, 1.0));
	vec4 paint = vec4(halo_color.rgb, halo_color.a * halo * halo_strength);
	over(paint, shadow_color.rgb, shadow_color.a * shape);
	float tint = 1.0 - smoothstep(0.35, 1.35, length((p - tint_center) / tint_radius));
	over(paint, tint_color.rgb, tint_color.a * tint);
	ALBEDO = paint.rgb;
	ALPHA = paint.a * opacity;
}
