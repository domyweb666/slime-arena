extends Node
## 第二段收尾的截圖（開發用，正常遊玩不會載入）：對戰中帶著八張牌加強化、暫停看牌、頭目站慶祝（瘋牛、最後一站）、成就頁。
## 存到 .uiux/介面重做-2026-12-27/實機/，檔名最後是「窄」（16:9）或「寬」（19.5:9 加瀏海）。用測試的存檔，不會動到真的。
## hand 那一組是三大關版牌很多的時候（12 張牌加 2 個強化）：對戰中左上那一列、暫停那一塊，存到 .uiux/回饋-1230/三大關/。
## 用法：godot --path . res://scenes/debug/RoadWrapShot.tscn --resolution 1280x720 -- --autotest-roadwrapshot
##       godot --path . res://scenes/debug/RoadWrapShot.tscn --resolution 1559x720 -- --autotest-roadwrapshot --safe-area=108,0,108,38
##       後面加 --shots=fight,hand,boss,final,page 只拍那幾組。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-roadwrapshot"
const DIR := "res://.uiux/介面重做-2026-12-27/實機/"
const MATCH := "res://scenes/main/Main.tscn"
const State := RunProgress.State
const PERKS: Array[StringName] = [&"wall_hurt", &"wall_daze", &"wall_blast", &"crash_hurt", &"crash_far", &"combo_quick", &"trap_echo", &"risk_feast"]
const BOON := &"boon_double"
const ACT_DIR := "res://.uiux/回饋-1230/三大關/"
const MANY_PERKS: Array[StringName] = [
	&"wall_hurt", &"wall_blast", &"crash_far", &"wall_triple", &"crash_chain", &"wall_daze", &"crash_hurt", &"crash_quake",
	&"combo_four", &"combo_quick", &"combo_store", &"combo_streak",
]
const MANY_BOONS: Array[StringName] = [&"boon_double", &"boon_shock"]

var _wanted: Array[String] = ["fight", "hand", "boss", "final", "page"]


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_wanted.assign(Array(argument.trim_prefix("--shots=").split(",", false)))
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for path: String in [RunProgress.TEST_PATH, AchievementProgress.TEST_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	for shot in _wanted:
		await call("_take_" + shot)
	for path: String in [RunProgress.TEST_PATH, AchievementProgress.TEST_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("[roadwrapshot] ===== 拍完 =====")
	get_tree().quit(0)


## 第 5 站帶著八張牌加一個強化：對戰中、暫停。
func _take_fight() -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	var entry := RunData.station(&"ring")
	run.station = entry["id"]
	run.state = State.FIGHT
	run.perks = PERKS.duplicate()
	run.boon = BOON
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(entry)
	var gm := await _open_match()
	gm.player.stand_at(Vector3(-1.5, 0, 1.5), Vector3.ZERO)
	var foes := gm.characters.slice(1)
	for i in foes.size():
		foes[i].stand_at(Vector3(1.5 + 2.0 * i, 0, 0.5 - 2.2 * (i % 2)), Vector3.ZERO)
	await _wait(2.5)
	await _save("戰鬥-帶著的牌")
	# 有人走到那一列底下：名牌往下讓、那一列變淡。
	var camera := gm.camera_rig.camera
	var under := gm.hud.hand_row.get_global_rect().get_center() + Vector2(0.0, 70.0)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(under), camera.project_ray_normal(under))
	if hit != null:
		foes[0].stand_at(hit, Vector3.ZERO)
		await _wait(0.8)
		await _save("戰鬥-帶著的牌-底下有人")
	gm.pause_match()
	await _wait(0.4)
	await _save("暫停-帶著的牌")
	gm.resume_match()


## 三大關版牌很多的時候：12 張牌加 2 個強化，對戰中左上那一列、暫停那一塊。
func _take_hand() -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	var entry := RunData.station(&"ring")
	run.station = entry["id"]
	run.state = State.FIGHT
	run.perks = MANY_PERKS.duplicate()
	run.boons = MANY_BOONS.duplicate()
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(entry)
	var gm := await _open_match()
	gm.player.stand_at(Vector3(-1.5, 0, 1.5), Vector3.ZERO)
	var foes := gm.characters.slice(1)
	for i in foes.size():
		foes[i].stand_at(Vector3(1.5 + 2.0 * i, 0, 0.5 - 2.2 * (i % 2)), Vector3.ZERO)
	await _wait(2.5)
	var row := gm.hud.hand_row
	print("[roadwrapshot] 對戰中那一列：%d 格，每格 %s，整列 %s" % [row.get_child_count(), (row.get_child(0) as Control).size, row.get_global_rect()])
	await _save("手牌-戰鬥中-12張", ACT_DIR)
	gm.pause_match()
	await _wait(0.4)
	var area := gm.pause_menu.hand_list.get_global_rect()
	var fits := SafeArea.rect().encloses(area) and not gm.pause_menu.resume_button.get_global_rect().intersects(area)
	print("[roadwrapshot] 暫停那一塊：%s %s" % [area, "在畫面裡、沒擋到按鈕" if fits else "FAIL: 超出畫面或擋到按鈕"])
	await _save("手牌-暫停-12張", ACT_DIR)
	gm.resume_match()


## 打贏第一大關頭目瘋牛的場上慶祝。
func _take_boss() -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	_walk_to(run, RunData.STEPS_PER_ACT)
	var gm := await _open_match()
	await _win_and_settle(gm)
	await _save("頭目站慶祝-瘋牛")


## 打贏最後一站頭目的場上慶祝（這一場拿到好幾個成就）。
func _take_final() -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	_walk_to(run, RunData.STEPS)
	var gm := await _open_match()
	await _win_and_settle(gm)
	await _save("頭目站慶祝-最後一站")


## 成就頁：新的三個，兩個拿到了、「四個都打倒」打到一半。
func _take_page() -> void:
	get_tree().change_scene_to_file("res://scenes/debug/RoadWrapShot.tscn")
	await _wait(0.4)
	var progress := AchievementProgress.load_saved()
	for id: String in ["hold", "rome", "free", "two"]:
		progress.unlock(id)
	progress.mark_all_seen()
	progress.bosses = 2
	var page := AchievementPage.new()
	add_child(page)
	page.open(progress)
	page.picked = Achievements.LIST.find(Achievements.find("four"))
	page._board.queue_redraw()
	await _wait(0.4)
	await _save("成就頁-新的三個")
	for id: String in ["four", "three", "crash"]:
		progress.unlock(id)
	progress.mark_all_seen()
	page.open(progress)
	page.picked = Achievements.LIST.find(Achievements.find("free"))
	page._board.queue_redraw()
	await _wait(0.4)
	await _save("成就頁-新的三個都拿到")
	page.queue_free()


func _walk_to(run: RunProgress, step: int) -> void:
	while run.step() < step:
		var entry: Dictionary = run.lineup(run.step())[0]
		run.enter(entry["id"])
		match run.state:
			State.FIGHT:
				run.finish_fight(true, 100, 1, 1)
			State.SHOP:
				run.leave_shop()
			State.EVENT:
				run.choose_event(1)
		if run.state == State.PICK:
			run.pick(run.offer[0])
		if run.state == State.BOON:
			run.pick_boon(run.boon_offer()[0])
	run.enter(run.lineup(step)[0]["id"])


func _open_match() -> GameManager:
	get_tree().paused = false
	get_tree().change_scene_to_file(MATCH)
	await _wait(1.0)
	var gm := get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.move_input = Vector2.ZERO
		character.controls_locked = false
		character.invuln_left = 0.0
	return gm


func _win_and_settle(gm: GameManager) -> void:
	await _wait(1.5)
	for foe in gm.characters.slice(1):
		foe.invuln_left = 0.0
		foe.receive_hit(gm.player, foe.health.max_hp, Vector3.RIGHT)
	var result: GameResult = gm.hud._result
	var deadline := Time.get_ticks_msec() + 20000
	while not (result.visible and result.is_settled()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await _wait(1.2)


func _save(shot: String, dir := DIR) -> void:
	await DrawnFrame.wait(get_tree())
	var ratio := "寬" if SafeArea.canvas_size.x > 1400.0 else "窄"
	var path := ProjectSettings.globalize_path("%s%s-%s.png" % [dir, shot, ratio])
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("[roadwrapshot] 存不了：%s（%d）" % [path, error])
	print("[roadwrapshot] %s" % path)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
