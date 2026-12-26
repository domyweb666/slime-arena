extends Node
## 試玩版「打上去」的截圖（開發用，正常遊玩不會載入）。存到 .autotest/career/<寬>_<名字>.png。
## 用法：godot --path . --resolution 1688x780 res://scenes/debug/CareerShot.tscn -- --menutest-careershot
##       後面加 --shots=shop_skill,result_win 只拍那幾張（名字見 SHOTS）。用測試的存檔，不會動到真的。
## 每張順便查版面：按鈕與字都在安全區裡、按鈕不互相重疊、字沒有比放它的格子寬。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--menutest-careershot"
const DIR := "res://.autotest/career/"
const START := "res://scenes/main/Start.tscn"
const MAIN := "res://scenes/main/Main.tscn"
const SHOTS: Array[String] = [
	"start", "shop_empty", "shop_skill", "shop_gear", "shop_ability", "shop_buy", "shop_poor", "shop_cleared", "shop_broken", "confirm",
	"battle", "battle_loot", "battle_boss", "result_win", "result_lose", "result_clear",
]

var _wanted: Array[String] = []
var _problems := 0


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("試玩版截圖要加 %s，不然會寫到真的存檔" % FLAG)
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
		_check_layout(shot)
		await DrawnFrame.wait(get_tree())
		var width := get_window().size.x
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%d_%s.png" % [DIR, width, shot]))
	DirAccess.remove_absolute(CareerProgress.TEST_PATH)
	print("[careershot] 拍完：%s；版面問題 %d 個" % ["、".join(_wanted), _problems])
	get_tree().quit(1 if _problems > 0 else 0)


func _set_up(shot: String) -> void:
	CareerProgress.forget()
	var progress := CareerProgress.current()
	progress.restart()
	progress.notice = ""
	progress.fights = 3
	if shot == "shop_empty":
		progress.helmets = 1
		return
	progress.stage = 2
	progress.helmets = 6
	progress.owned.assign(["whirl", "shield", "shock", "sword_heavy", "sword_swift", "helmet_wing"])
	progress.skill = "whirl"
	progress.worn = {"sword": "sword_heavy", "helmet": "helmet_wing"}
	progress.levels = {"hp": 2, "slash_damage": 1}
	if shot in ["shop_cleared", "confirm"]:
		progress.stage = 4
		progress.cleared = true
		progress.helmets = 128
		progress.levels = {"hp": 5, "slash_damage": 3, "speed": 2}
	elif shot in ["battle_boss", "result_clear"]:
		progress.stage = 4
	elif shot == "shop_broken":
		progress.notice = CareerProgress.NOTICE_BROKEN


func _open(shot: String) -> void:
	if shot.begins_with("battle") or shot.begins_with("result"):
		await _open_match(shot)
		return
	get_tree().change_scene_to_file(START if shot == "start" else GameManager.CAREER_SCENE_PATH)
	await _wait(0.9)
	if shot == "start":
		# 第一個畫面要等大劍客的模型載好、版面排好。
		await _wait(2.0)
		return
	var shop := (get_tree().current_scene as CareerScreen).shop
	match shot:
		"shop_gear":
			shop.show_tab(CareerShop.Tab.GEAR)
		"shop_ability", "shop_cleared":
			shop.show_tab(CareerShop.Tab.ABILITY)
		"shop_buy":
			shop.show_tab(CareerShop.Tab.GEAR)
			await _wait(0.2)
			shop.cards["armor_light"].button.pressed.emit()
			await _wait(0.12)
			return
		"shop_poor":
			shop.cards["chain"].button.pressed.emit()
			await _wait(0.1)
			return
		"confirm":
			shop.restart_button.pressed.emit()
	await _wait(0.4)


func _open_match(shot: String) -> void:
	CareerProgress.current().start_match()
	get_tree().change_scene_to_file(MAIN)
	await _wait(1.2)
	var gm := get_tree().current_scene as GameManager
	if shot in ["battle", "battle_boss"]:
		await _wait(1.2)
		return
	var last := gm.characters[1]
	_down(gm.characters[2], gm.player)
	if shot == "battle_loot":
		await _wait(0.45)
		return
	await _wait(0.8)
	if shot == "result_lose":
		_down(gm.player, last)
		await _wait(GameHUD.PLAYER_DOWN_RESULT_DELAY)
	else:
		for foe in gm.characters.slice(2):
			if foe.is_alive():
				_down(foe, last)
		_down(last, gm.player)
		while not gm.hud._result.visible:
			await get_tree().process_frame
	await _wait(1.0)
	gm.hud._result.skip()
	await _wait(1.0)


func _down(victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)


func _check_layout(shot: String) -> void:
	var area := SafeArea.rect().grow(0.5)
	var buttons: Array[TouchButton] = []
	var scene := get_tree().current_scene
	var scope: Node = scene.hud._result if scene is GameManager and scene.hud._result.visible else scene
	for node in scope.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or not (control is Label or control is TouchButton) or control.get_parent() is StartTitle:
			continue
		var box := control.get_global_rect()
		if not area.encloses(box):
			_report(shot, "%s 超出安全區 %s" % [control.name, box])
		var card := control.find_parent("Card_*") as Control
		if card != null and not card.get_global_rect().grow(-10.0).encloses(box):
			_report(shot, "%s 超出 %s：%s 在 %s 裡" % [control.name, card.name, box, card.get_global_rect()])
		if control is TouchButton:
			for other in buttons:
				if other.get_global_rect().intersects(box):
					_report(shot, "%s 跟 %s 重疊" % [control.name, other.name])
			buttons.append(control)


func _report(shot: String, what: String) -> void:
	_problems += 1
	print("[careershot] FAIL: %s：%s" % [shot, what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
