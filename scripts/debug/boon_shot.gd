extends Node
## 跳斬強化的截圖（開發用，正常遊玩不會載入）：選強化那一頁、帶著強化的小牌子、對戰中腳下的圈與落地多的那一圈。
## 存到 .uiux/介面重做-2026-12-27/實機/，檔名最後是「窄」（16:9）或「寬」（19.5:9 加瀏海）。用測試的存檔，不會動到真的。
## 用法：godot --path . res://scenes/debug/BoonShot.tscn --resolution 1280x720 -- --autotest-boonshot
##       godot --path . res://scenes/debug/BoonShot.tscn --resolution 1559x720 -- --autotest-boonshot --safe-area=108,0,108,38
##       後面加 --shots=page,chip,fight 只拍那幾張。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-boonshot"
const DIR := "res://.uiux/介面重做-2026-12-27/實機/"
const RUN := "res://scenes/main/Run.tscn"
const MATCH := "res://scenes/main/Main.tscn"
const FIGHT_BOONS: Array[StringName] = [&"boon_double", &"boon_lethal"]

var _wanted: Array[String] = ["page", "chip", "fight"]


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_wanted.assign(Array(argument.trim_prefix("--shots=").split(",", false)))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	if "page" in _wanted or "chip" in _wanted:
		var run := _at_boon_page()
		get_tree().change_scene_to_file(RUN)
		await _wait(1.6)
		if "page" in _wanted:
			await _save("選強化")
		if "chip" in _wanted:
			var screen := get_tree().current_scene as RunScreen
			var page := screen.page as RunBoon
			page.buttons[run.boon_offer()[0]].pressed.emit()
			await _wait(1.2)
			# 路線圖還沒有放小牌子的位置（那一頁不歸這一塊）：先疊在「回主畫面」右邊，看它在這個背景上的樣子。
			var chip := RunBoon.chip(run.boon)
			screen.page.add_child(chip)
			chip.position = SafeArea.rect().position + Vector2(222.0, 16.0)
			await _wait(0.3)
			await _save("強化小牌子")
	if "fight" in _wanted:
		for id in FIGHT_BOONS:
			await _shoot_fight(id)
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[boonshot] ===== 拍完 =====")
	get_tree().quit(0)


## 走到剛打贏瘋牛、要選強化的那一刻。
func _at_boon_page() -> RunProgress:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	run.notice = ""
	for id: StringName in [&"sand", &"pit", &"hard", &"boss"]:
		run.enter(id)
		if run.state == RunProgress.State.FIGHT:
			run.finish_fight(true, 100, 1, 1)
		if run.state == RunProgress.State.PICK:
			run.pick(run.offer[0])
	assert(run.state == RunProgress.State.BOON, "沒走到選強化")
	return run


## 帶著強化打第 5 站：拍「下一跳有強化」腳下那一圈，再拍強化發動那一跳落地多的那一圈。
func _shoot_fight(id: StringName) -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	var entry := RunData.station(&"ring")
	run.station = entry["id"]
	run.boon = id
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(entry)
	get_tree().change_scene_to_file(MATCH)
	await _wait(1.0)
	var gm := get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	var me := gm.player
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.move_input = Vector2.ZERO
		character.controls_locked = false
		character.invuln_left = 0.0
	me.stand_at(Vector3(-2.5, 0, 1), Vector3.ZERO)
	var foes := gm.characters.slice(1)
	for i in foes.size():
		foes[i].stand_at(Vector3(1.2 + 2.2 * i, 0, 1.0 - 2.4 * (i % 2)), Vector3.ZERO)
		foes[i].health.setup(400)
	await _wait(2.5)
	me.controls_locked = false
	me.invuln_left = 0.0
	var name := Boons.display_name(id)
	if id == &"boon_double":
		# 先空跳一下，落地後手上有送的那一跳：腳下亮圈。
		me.slash.release_toward(Vector3(-1.5, 0, 0))
		await _wait(1.1)
	await _save("戰鬥-強化-%s-腳下的圈" % name)
	me.invuln_left = 0.0
	me.slash.release_toward(foes[0].global_position - me.global_position)
	while me.state != SlimeCharacter.State.RECOVERY and me.is_alive():
		await get_tree().process_frame
	await _wait(0.12)
	await _save("戰鬥-強化-%s-落地" % name)
	await _wait(0.6)


func _save(shot: String) -> void:
	await DrawnFrame.wait(get_tree())
	var ratio := "寬" if SafeArea.canvas_size.x > 1400.0 else "窄"
	var path := ProjectSettings.globalize_path("%s%s-%s.png" % [DIR, shot, ratio])
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("[boonshot] 存不了：%s（%d）" % [path, error])
	print("[boonshot] %s" % path)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
