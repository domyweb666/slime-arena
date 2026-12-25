extends Node
## 聯賽畫面截圖（開發用，正常遊玩不會載入）。存到 .autotest/polish/<19x9 或 16x9>_<名字>.png。
## 用法：godot --path . res://scenes/debug/LeagueShot.tscn --resolution 1559x720 -- --menutest-leagueshot --safe-area=108,0,108,38
##       後面加 --shots=map_mid,pick 只拍那幾張（名字見 SHOTS）。用測試的存檔，不會動到真的。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--menutest-leagueshot"
const DIR := "res://.autotest/polish/"
const LEAGUE := "res://scenes/main/League.tscn"
const START := "res://scenes/main/Start.tscn"
const MAIN := "res://scenes/main/Main.tscn"
const SHOTS: Array[String] = [
	"start", "practice", "story_start", "story_wood", "story_stone", "story_rome", "story_end", "map_new", "map_mid", "map_end", "map_broken", "confirm",
	"pick", "pick_on", "gear_sword", "gear_helmet", "gear_armor", "battle", "result_win", "result_up", "result_lose", "result_end", "result_practice", "result_ten",
]
const MANY: Array[String] = ["hp", "hp", "slash_damage", "slash_range", "slash_wait", "speed", "double"]

var _wanted: Array[String] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("聯賽截圖要加 %s，不然會寫到真的存檔" % FLAG)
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
	for shot in _wanted:
		_set_up(shot)
		await _open(shot)
		await DrawnFrame.wait(get_tree())
		var ratio := "19x9" if SafeArea.canvas_size.x > 1400.0 else "16x9"
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%s_%s.png" % [DIR, ratio, shot]))
	DirAccess.remove_absolute(LeagueProgress.TEST_PATH)
	DirAccess.remove_absolute(AchievementProgress.TEST_PATH)
	print("[leagueshot] 拍完：%s" % "、".join(_wanted))
	get_tree().quit()


func _set_up(shot: String) -> void:
	LeagueProgress.forget()
	var progress := LeagueProgress.current()
	progress.restart()
	progress.notice = ""
	progress.seen.assign([LeagueProgress.STORY_START, "wood", "stone", "rome", LeagueProgress.STORY_END])
	match shot:
		"story_start":
			progress.seen.clear()
		"story_wood":
			_give(progress, 1, 0, [], ["sword_heavy"])
			progress.seen.erase("wood")
		"story_stone":
			_give(progress, 2, 0, [], ["sword_heavy", "helmet_wing"])
			progress.seen.erase("stone")
		"story_rome":
			_give(progress, 3, 0, [], ["sword_heavy", "helmet_wing", "armor_plate"])
			progress.seen.erase("rome")
		"story_end":
			_give(progress, 3, 1, MANY, ["sword_heavy", "helmet_wing", "armor_plate"])
			progress.finished = true
			progress.seen.erase(LeagueProgress.STORY_END)
		"map_mid", "confirm", "battle", "result_win":
			_give(progress, 2, 1, MANY.slice(0, 5) if shot != "battle" else MANY, ["sword_heavy", "helmet_wing"])
		"map_end":
			_give(progress, 3, 1, MANY, ["sword_heavy", "helmet_wing", "armor_plate"])
			progress.finished = true
		"map_broken":
			progress.notice = LeagueProgress.NOTICE_BROKEN
		"pick", "pick_on":
			_give(progress, 1, 1, ["hp", "slash_wait"], ["sword_heavy"])
			progress.offered.assign(["slash_wait", "double", "hp"])
		"gear_sword":
			_give(progress, 0, 2, ["hp", "heal"], [])
		"gear_helmet":
			_give(progress, 1, 2, ["hp", "heal"], ["sword_heavy"])
		"gear_armor":
			_give(progress, 2, 3, ["hp", "heal"], ["sword_heavy", "helmet_wing"])
		"result_up":
			_give(progress, 0, 1, ["hp"], [])
		"result_end":
			_give(progress, 3, 0, MANY, ["sword_heavy", "helmet_wing", "armor_plate"])


func _give(progress: LeagueProgress, venue: int, wins: int, cards: Array, gear: Array) -> void:
	progress.venue = venue
	progress.wins = wins
	progress.cards.assign(cards)
	progress.gear.assign(gear)


func _open(shot: String) -> void:
	if shot == "battle" or shot.begins_with("result"):
		LeagueProgress.playing = not shot in ["result_practice", "result_ten"]
		MatchRules.next = LeagueProgress.current().match_rules() if shot != "result_ten" else MatchRules.create(10, 0, 28.0, 1)
		get_tree().change_scene_to_file(MAIN)
		await _wait(4.0 if shot == "battle" else 1.2)
		if shot == "battle":
			return
		var gm := get_tree().current_scene as GameManager
		if shot in ["result_lose", "result_ten"]:
			# 輸：自己倒下，這場當下結束，等倒地那一段過了才有結算。
			gm.player.invuln_left = 0.0
			gm.player.receive_hit(gm.characters[1], gm.player.health.max_hp, Vector3.RIGHT)
			await _wait(GameHUD.PLAYER_DOWN_RESULT_DELAY)
		else:
			# 贏：別人都倒下，只剩自己。
			for foe in gm.characters.slice(1):
				foe.invuln_left = 0.0
				foe.die_in_zone()
		await _wait(2.0)
		gm.hud._result.skip()
		await _wait(1.0)
		return
	get_tree().change_scene_to_file(START if shot in ["start", "practice"] else LEAGUE)
	await _wait(0.8)
	var scene := get_tree().current_scene
	match shot:
		"practice":
			(scene as StartScreen).practice_button.pressed.emit()
		"confirm":
			((scene as LeagueScreen).page as LeagueMap).restart_button.pressed.emit()
		"pick_on":
			((scene as LeagueScreen).page as LeaguePick).option_buttons["double"].pressed.emit()
		"gear_helmet":
			((scene as LeagueScreen).page as LeaguePick).option_buttons["helmet_wing"].pressed.emit()
	await _wait(0.3)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
