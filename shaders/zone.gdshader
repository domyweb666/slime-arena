// 安全區（縮圈）的毒圈：圈外蓋一層完全不透明的深紅（多米 2026-12-19：純色、看不到裡面，讓玩家只專注在還能活動的範圍）。
// 貼在一張剛好蓋住場地地板的平面上（牆外不蓋），平面架在地面標記之上（SafeZone.PLANE_HEIGHT），
// 圈外地上的東西（腳下圈、落點圈、地雷、碎箱）都被蓋住；立著的木箱另外用 zone_clip 裁掉圈外的部分。
// 圈內整個不畫（discard）。圈邊的亮線與下一圈的白線在 zone_lines.gdshader（另一張半透明的平面）。
// 座標以平面中心為原點，圓心與半徑由程式每幀寫進來（單位：公尺）。
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec2 zone_center = vec2(0.0);
uniform float zone_radius = 10.0;
// 橢圓場地：圈的橫、直半徑是 zone_radius 的幾倍（ArenaBounds.axes_of(1.0)，圓形是 1、1）。
uniform vec2 stretch = vec2(1.0);
uniform vec3 outside_color : source_color = vec3(0.451, 0.09, 0.176);

varying vec2 flat_position;

void vertex() {
	flat_position = VERTEX.xz;
}

void fragment() {
	if (length((flat_position - zone_center) / stretch) < zone_radius) {
		discard;
	}
	ALBEDO = outside_color;
}
