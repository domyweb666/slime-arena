extends Node
## 結算與成就頁的截圖（開發用，正常遊玩不會載入）。存到 .autotest/result/<風格>_<19x9 或 16x9>_<名字>.png。
## 用法：godot --path . res://scenes/debug/ResultShot.tscn --resolution 1559x720 -- --resultshot --look=night --safe-area=108,0,108,38
##       後面加 --shots=win,page 只拍那幾張（名字見 SHOTS），--mode=classic 拍原本的 11 殺。
## 成就存檔用測試那一份（AchievementProgress.TEST_PATH），不會動到真的。

const FLAG := "--resultshot"
const DIR := "res://.autotest/result/"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
const SHOTS: Array[String] = ["win", "lose", "long", "four", "none", "page", "start"]
const NAMES: Array[String] = ["米粉湯", "一刀999", "暴走蛋餅", "夜市之王"]
const LONG_NAME := "阿嬤的拖鞋最厲害"
const GOT: Array[String] = ["crown", "hold", "clock", "eat", "crash", "spill", "fly"]

var _wanted: Array[String] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("結算截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_wanted.assign(SHOTS)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_wanted.assign(Array(argument.trim_prefix("--shots=").split(",", false)))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if "win" in _wanted:
		await _end_match([33, 12, 21, 4], NAMES, true, ["thief", "two"], true)
		await _shot("win")
	if "lose" in _wanted:
		await _end_match([21, 34, 24, 6], NAMES, false, ["spill"], false)
		await _shot("lose")
	if "long" in _wanted:
		await _end_match([131, 112, 121, 104], [LONG_NAME, LONG_NAME, LONG_NAME, LONG_NAME], true, ["miss"], false)
		await _shot("long")
	if "four" in _wanted:
		await _end_match([33, 12, 21, 4], NAMES, true, ["miss", "thief", "two", "alive"], false)
		await _shot("four")
	if "none" in _wanted:
		await _end_match([12, 34, 24, 6], NAMES, false, [], false)
		await _shot("none")
	if "page" in _wanted:
		var gm := await _end_match([33, 12, 21, 4], NAMES, true, ["thief", "two"], false)
		gm.hud._result.achievements_button.pressed.emit()
		gm.hud._result.page.picked = 8
		await _wait(0.3)
		await _shot("page")
	if "start" in _wanted:
		get_tree().change_scene_to_file(START_SCENE_PATH)
		await _wait(1.0)
		await _shot("start")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AchievementProgress.TEST_PATH))
	print("[resultshot] 拍完：%s" % "、".join(_wanted))
	get_tree().quit()


## 開一場新的、擺好分數直接分出勝負，等結算全部出來。moving：多拍兩張出場途中的。
func _end_match(scores: Array[int], names: Array[String], won: bool, fresh: Array[String], moving: bool) -> GameManager:
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(1.5)
	var gm := get_tree().current_scene as GameManager
	var progress := gm.achievements.progress
	progress._got.clear()
	progress._unseen.clear()
	for id in GOT:
		progress._got[id] = true
	progress.plays = 45
	progress.win_streak = 1 if won else 0
	progress.total_eaten = 2820
	for i in gm.characters.size():
		var character := gm.characters[i]
		character.display_name = names[i]
		if Cfg.data.jelly_mode:
			character.jelly = scores[i]
		else:
			@warning_ignore("integer_division")
			character.kills = scores[i] / 3
	var winner := gm.player if won else gm.characters[1]
	if gm.jelly != null:
		gm.jelly.crown_holder = winner
		gm.jelly.crown_left = 0.0
	gm.match_manager._finish(winner)
	var entries: Array[Dictionary] = []
	for id in fresh:
		progress.unlock(id)
		entries.append(Achievements.find(id))
	gm.achievements.fresh = entries
	while not gm.hud._result.visible:
		await get_tree().process_frame
	if moving:
		await _wait(0.4)
		await _shot("win_a")
		await _wait(0.5)
		await _shot("win_b")
	await _wait(3.0)
	return gm


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var ratio := "19x9" if SafeArea.canvas_size.x > 1400.0 else "16x9"
	var mode := "" if Cfg.data.jelly_mode else "_classicmode"
	var path := "%s%s_%s%s_%s.png" % [DIR, Art.skin().id, ratio, mode, shot_name]
	var error := get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	if error != OK:
		push_error("[resultshot] 截圖失敗：%s" % path)
