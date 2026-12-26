// 毒圈裁切（多米 2026-12-19：圈外一片純深紅，不能有東西從紅色裡凸出來）。
// 立在地上的東西（木箱）include 這支、把材質的 zone_clip_on 打開，圈外的部分就不畫（跨在圈線上的沿著圈線切掉）。
// 圈的位置是全域參數 zone_clip（project.godot 的 shader_globals，SafeZone 每幀寫）：
//   xy = 圓心（世界 XZ）、z = 半徑（公尺）、w = 有沒有在畫毒圈（0 = 沒有，不裁）。
// 沒打開 zone_clip_on 的材質（史萊姆、圍牆、場外的樹）完全不受影響：被打飛到圈外、還在空中的人照樣看得到。
// 用法（fragment 裡）：if (zone_clipped((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) { discard; }

global uniform vec4 zone_clip;
// 圈的橫、直半徑是 zone_clip.z 的幾倍（圓形場地是 1、1）。
global uniform vec2 zone_clip_stretch;
uniform bool zone_clip_on = false;

// world_position 這一點（世界座標）在不在毒圈裡（該裁掉）。
bool zone_clipped(vec3 world_position) {
	return zone_clip_on && zone_clip.w > 0.5 && length((world_position.xz - zone_clip.xy) / zone_clip_stretch) > zone_clip.z;
}
