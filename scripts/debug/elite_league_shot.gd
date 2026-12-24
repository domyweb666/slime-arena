extends Node
## 聯賽菁英與單場練習選項的截圖（開發用，正常遊玩不會載入）。存到 .autotest/elite_league/<寬x高>_<名字>.png。
## 用法：godot --path . res://scenes/debug/EliteLeagueShot.tscn --resolution 1280x720 -- --menutest-eliteleague
## 用測試的存檔，不會動到真的。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--menutest-eliteleague"
const DIR := "res://.autotest/elite_league/"
const LEAGUE := "res://scenes/main/League.tscn"
const START := "res://scenes/main/Start.tscn"
## 名字 → [第幾個場地, 打倒過誰, 破關了沒, 頭像換成替代圖]
const MAPS: Dictionary[String, Array] = {
	"none": [0, [], false, false],
	"part": [2, ["bull", "spin", "triple"], false, false],
	"rome": [3, ["bull", "net", "spin", "wall", "triple", "spear"], false, false],
	"all": [3, ["bull", "net", "spin", "wall", "triple", "crack", "spear", "champion"], true, false],
	"fallback": [1, ["bull"], false, true],
}
const CARDS: Array[String] = ["heal", "heal", "slash_wait", "slash_wait", "slash_damage", "attack_damage", "double"]
const GEAR: Array[String] = ["sword_heavy", "helmet_wing", "armor_plate"]


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for shot in MAPS:
		_set_up(MAPS[shot])
		await _open(LEAGUE)
		await _save("map_" + shot)
	EliteBadge._textures.clear()
	for on: bool in [true, false]:
		MatchSetup.save_elites(on)
		await _open(START)
		(get_tree().current_scene as StartScreen).practice_button.pressed.emit()
		await _save("practice_" + ("on" if on else "off"))
	for path: String in [LeagueProgress.TEST_PATH, AchievementProgress.TEST_PATH, MatchSetup.TEST_PATH]:
		DirAccess.remove_absolute(path)
	print("[eliteleagueshot] 拍完")
	get_tree().quit()


func _set_up(wanted: Array) -> void:
	LeagueProgress.forget()
	var progress := LeagueProgress.current()
	progress.restart()
	progress.venue = wanted[0]
	progress.beaten.assign(wanted[1])
	progress.finished = wanted[2]
	progress.wins = 1 if wanted[2] or wanted[0] in [1, 2] else 0
	progress.cards.assign(CARDS.slice(0, [0, 3, 5, 7][wanted[0]]))
	progress.gear.assign(GEAR.slice(0, wanted[0]))
	progress.seen.assign([LeagueProgress.STORY_START, "wood", "stone", "rome", LeagueProgress.STORY_END])
	EliteBadge._textures.clear()
	if wanted[3]:
		for elite in EliteData.ELITES:
			EliteBadge._textures[elite["id"]] = LeagueStyle.texture(EliteBadge.FALLBACK_ICON)


func _open(path: String) -> void:
	get_tree().change_scene_to_file(path)
	await get_tree().create_timer(0.8, true, false, true).timeout


func _save(shot: String) -> void:
	await get_tree().create_timer(0.3, true, false, true).timeout
	await DrawnFrame.wait(get_tree())
	var image := get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("%s%dx%d_%s.png" % [DIR, image.get_width(), image.get_height(), shot]))
