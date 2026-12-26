extends Node
## 圓形場地的固定場面截圖與畫面檢查（開發用，正常遊玩不會載入）。四種直徑各拍：開場、站中央、站四個邊、縮圈。
## 用法：godot --path . --resolution 1280x720 res://scenes/debug/ArenaShot.tscn -- --autotest-arena-shot
## 加 --sizes=16,28 只拍那幾種。存到 .autotest/arena/<直徑>_<名字>.png。
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-arena-shot"
const SIZES_FLAG := "--sizes="
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/arena/"
## 聯賽四個場地：直徑 → 人數。
const FIGHTERS := {16: 4, 20: 6, 24: 8, 28: 10}
const SIDES := {
	"left": Vector3(-1, 0, 0), "right": Vector3(1, 0, 0), "top": Vector3(0, 0, -1), "bottom": Vector3(0, 0, 1),
}

var _gm: GameManager


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("場地截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var sizes: Array = FIGHTERS.keys()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(SIZES_FLAG):
			sizes = Array(argument.trim_prefix(SIZES_FLAG).split(",", false)).map(func(text: String) -> int: return text.to_int())
	for diameter: int in sizes:
		await _shoot_size(diameter, FIGHTERS.get(diameter, 4))
	get_tree().quit()


func _shoot_size(diameter: int, fighters: int) -> void:
	seed(7)
	MatchRules.next = MatchRules.create(fighters, 6, diameter)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(0.2)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	_gm = get_tree().current_scene as GameManager
	for character in _gm.characters:
		character.move_input = Vector2.ZERO
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [_gm.match_manager, _gm.book_spawner, _gm.item_spawner, _gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	await _wait(0.8)
	await _shot("%d_1_start" % diameter)
	_gm.hud._notice_left = 0.0

	_place(Vector3.ZERO)
	await _shot("%d_2_center" % diameter)
	# 跳滿射程的最高點：人與名字要還在畫面裡。
	_gm.player.visual_height = Cfg.data.slash_jump_height_base + Cfg.data.slash_max_range * Cfg.data.slash_jump_height_per_unit
	await _shot("%d_2_jump" % diameter)
	_gm.player.visual_height = 0.0
	await _measure_height(diameter)
	for side: String in SIDES:
		_place(SIDES[side] * ArenaBounds.reach(Cfg.data.body_radius))
		await _shot("%d_3_%s" % [diameter, side])

	# 自己在左上邊，圈縮到第二圈預告：場外要看得出往哪走。
	_place(Vector3(-0.9, 0, -0.4).normalized() * ArenaBounds.reach(Cfg.data.body_radius))
	_gm.match_manager.time_left = Cfg.data.match_duration - Cfg.data.zone_round_announce_at[1] - 1.0
	await _shot("%d_4_zone" % diameter)


## 自己站在畫面中央有多高：同一個畫面有他、沒他各拍一張，比哪幾排像素不一樣。換算成 1170 像素高的螢幕。
func _measure_height(diameter: int) -> void:
	for character in _gm.characters:
		character.visual.visible = character == _gm.player
	_gm.hud.hide()
	_gm.player.facing = Vector3.BACK
	_gm.player.visual.foot_ring().visible = false
	_gm.player.visual._shadow.visible = false
	await _wait(0.3)
	get_tree().paused = true
	await DrawnFrame.wait(get_tree())
	var with := get_viewport().get_texture().get_image()
	_gm.player.visual.visible = false
	await DrawnFrame.wait(get_tree())
	await DrawnFrame.wait(get_tree())
	var without := get_viewport().get_texture().get_image()
	get_tree().paused = false
	var top := with.get_height()
	var bottom := -1
	for y in with.get_height():
		for x in with.get_width():
			if not with.get_pixel(x, y).is_equal_approx(without.get_pixel(x, y)):
				top = mini(top, y)
				bottom = y
				break
	var to_phone := 1170.0 / with.get_height()
	var camera := _gm.camera_rig.camera
	var here := _gm.player.global_position
	var upright := camera.unproject_position(here).y - camera.unproject_position(here + Vector3.UP * Cfg.data.body_height).y
	print("[arenashot] %d 公尺：角色高 %.0f 像素（腳底到頭頂的垂直線 %.0f 像素），以 1170 像素高的螢幕算" % [
		diameter, (bottom - top + 1) * to_phone, upright * 1170.0 / get_viewport().get_visible_rect().size.y,
	])
	for character in _gm.characters:
		character.visual.visible = true
	_gm.player.visual.foot_ring().visible = GladiatorVisual.SHOW_OWN_FOOT_RING
	_gm.player.visual._shadow.visible = true
	_gm.hud.show()


func _place(point: Vector3) -> void:
	_gm.player.global_position = point
	_gm.player.velocity = Vector3.ZERO
	_gm.camera_rig.snap_to_target()


func _shot(shot_name: String) -> void:
	await _wait(0.35)
	await DrawnFrame.wait(get_tree())
	var path := ProjectSettings.globalize_path(SHOT_DIR + shot_name + ".png")
	var error := get_viewport().get_texture().get_image().save_png(path)
	assert(error == OK, "[arenashot] 存不了 %s" % path)
	print("[arenashot] %s　箭頭 %d 個" % [path, _arrow_count()])


func _arrow_count() -> int:
	return (_gm.hud.find_child("EdgeArrows", true, false) as EdgeArrows).arrows.size()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
