extends Node
## 「打進羅馬」畫面截圖（開發用，正常遊玩不會載入）。存到 .autotest/run_ui/<16x9 或 19x9>_<名字>.png。
## 順便檢查：字有沒有被切到或超出安全區、按鈕夠不夠大，有問題印 FAIL、回傳 1。
## 用法：godot --path . res://scenes/debug/RunUiShot.tscn --resolution 1280x720 -- --autotest-runui
##       godot --path . res://scenes/debug/RunUiShot.tscn --resolution 1559x720 -- --autotest-runui --safe-area=108,0,108,38
##       後面加 --shots=map_new,pick 只拍那幾張。用測試的存檔，不會動到真的。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-runui"
const DIR := "res://.autotest/run_ui/"
const RUN := "res://scenes/main/Run.tscn"
const SHOTS: Array[String] = [
	"map_new", "map_two", "map_spikes", "map_pit", "map_three", "map_hard", "map_rest", "map_boss", "map_again", "map_broken",
	"pick", "pick_on", "pick_wall", "pick_crash", "rest", "rest_full", "result_win", "result_lose", "result_first", "result_broken",
	"m8_1", "m8_1_hidden", "m8_1_event", "m8_1_last", "m8_4", "m8_5", "m8_5_brazier", "m8_5_log", "m8_5_ring", "m8_5_event",
	"m8_6_shop", "m8_6_pen", "m8_6_bounty", "m8_7_siege", "m8_7_spikepit", "m8_7_rest", "m8_8", "m8_8_broken", "pick_many",
]
## 八站版路線圖的每一張：step 是走到第幾站；lanes 是前面哪幾站走下面那條（沒寫的走上面）；want 是第 5～7 站上面那條要抽到哪幾站；
## tap 是點哪一站（第幾站、上面 0 或下面 1），沒寫就不點；beaten 是以前打倒過哪些頭目。
const ROUTE_SHOTS := {
	"m8_1": {"step": 1},
	"m8_1_hidden": {"step": 1, "tap": [6, 0]},
	"m8_1_event": {"step": 1, "tap": [5, 1]},
	"m8_1_last": {"step": 1, "tap": [8, 0]},
	"m8_4": {"step": 4, "beaten": [&"bull"]},
	"m8_5": {"step": 5, "want": [&"brazier"]},
	"m8_5_brazier": {"step": 5, "want": [&"brazier"], "tap": [5, 0]},
	"m8_5_log": {"step": 5, "want": [&"log"], "tap": [5, 0]},
	"m8_5_ring": {"step": 5, "want": [&"ring"], "tap": [5, 0]},
	"m8_5_event": {"step": 5, "tap": [5, 1]},
	"m8_6_shop": {"step": 6, "lanes": {5: 1}, "tap": [6, 1]},
	"m8_6_pen": {"step": 6, "want": [&"pen"], "tap": [6, 0]},
	"m8_6_bounty": {"step": 6, "want": [&"bounty"], "tap": [6, 0]},
	"m8_7_siege": {"step": 7, "want": [&"siege"], "lanes": {5: 1, 6: 1}, "tap": [7, 0]},
	"m8_7_spikepit": {"step": 7, "want": [&"spikepit"], "tap": [7, 0]},
	"m8_7_rest": {"step": 7, "lanes": {3: 1}, "tap": [7, 1]},
	"m8_8": {"step": 8, "lanes": {2: 1, 3: 1, 5: 1, 6: 1, 7: 1}, "beaten": [&"bull", &"wall"]},
	"m8_8_broken": {"step": 8, "want": [&"log", &"bounty", &"siege"]},
}
## 八站版每走一站多一張牌，照這個順序拿（做好的八張）。
const ROUTE_PERKS: Array[StringName] = [
	&"wall_hurt", &"wall_blast", &"crash_far", &"wall_triple", &"crash_chain", &"wall_daze", &"crash_hurt", &"crash_quake",
]

var _wanted: Array[String] = []
var _failures := 0


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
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
		get_tree().change_scene_to_file(RUN)
		await _wait(0.4)
		await _act(shot)
		await _wait(1.5)
		_check_layout(shot)
		await DrawnFrame.wait(get_tree())
		var ratio := "19x9" if SafeArea.canvas_size.x > 1400.0 else "16x9"
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%s_%s.png" % [DIR, ratio, shot]))
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[runui] ===== 拍完 %d 張，%d 個問題 =====" % [_wanted.size(), _failures])
	get_tree().quit(mini(_failures, 1))


func _set_up(shot: String) -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	run.notice = ""
	if ROUTE_SHOTS.has(shot):
		_give_route(run, ROUTE_SHOTS[shot])
		if shot == "m8_8_broken":
			run.notice = RunProgress.NOTICE_SAVE_FAILED
		return
	match shot:
		"pick_many":
			_give(run, [&"sand", &"pit", &"hard", &"boss"], [&"wall_hurt", &"wall_blast", &"crash_far", &"wall_triple", &"crash_chain"], 95, 9)
			_offer(run, [&"crash_hurt", &"wall_daze", &"crash_quake"])
		"map_two", "map_spikes", "map_pit":
			_give(run, [&"sand"], [&"wall_hurt"], 85, 2)
		"map_three", "map_hard", "map_rest", "rest", "rest_full":
			_give(run, [&"sand", &"pit"], [&"wall_hurt", &"wall_blast"], 100 if shot == "rest_full" else 42, 6)
		"map_boss":
			_give(run, [&"sand", &"spikes", &"hard"], [&"wall_hurt", &"wall_blast", &"wall_triple"], 30, 9)
		"map_again":
			_give(run, [&"sand"], [&"crash_far"], 85, 2)
			run.enter(&"spikes")
		"map_broken":
			run.notice = RunProgress.NOTICE_BLOCKED
		"pick", "pick_on":
			_give(run, [&"sand", &"pit"], [&"wall_hurt"], 70, 6)
			_offer(run, [&"wall_daze", &"wall_blast", &"crash_quake"])
		"pick_wall":
			_give(run, [&"sand"], [], 95, 2)
			_offer(run, [&"wall_hurt", &"wall_triple", &"crash_hurt"])
		"pick_crash":
			_give(run, [&"sand", &"spikes", &"hard"], [&"wall_hurt", &"wall_blast"], 95, 9)
			_offer(run, [&"crash_far", &"crash_chain", &"wall_daze"])
		"result_win":
			_give(run, [&"sand", &"pit", &"hard", &"boss"], [&"wall_hurt", &"crash_chain", &"crash_quake"], 20, 14)
			run.won = true
			run.state = RunProgress.State.RESULT
		"result_lose", "result_broken":
			_give(run, [&"sand", &"pit"], [&"wall_hurt", &"crash_chain"], 20, 6)
			run.state = RunProgress.State.RESULT
			if shot == "result_broken":
				run.notice = RunProgress.NOTICE_SAVE_FAILED
		"result_first":
			_give(run, [&"sand"], [&"wall_hurt"], 20, 1)
			run.state = RunProgress.State.RESULT


func _give(run: RunProgress, path: Array[StringName], perks: Array[StringName], hp: int, helmets: int) -> void:
	run.path = path
	run.perks = perks
	run.hp = hp
	run.helmets = helmets
	run.helmets_total = helmets + 23
	run.takedowns = helmets


## 八站版：種子換到第 5～7 站上面那條抽得到 want 的那幾站，再照 lanes 走到第 step 站。
func _give_route(run: RunProgress, shot: Dictionary) -> void:
	var want: Array = shot.get("want", [])
	for candidate in range(1, 500):
		run.run_seed = candidate
		var drawn := range(5, RunData.STEPS).map(func(at: int) -> StringName: return run.lineup(at)[0]["id"])
		if want.all(func(id: StringName) -> bool: return id in drawn):
			break
	var lanes: Dictionary = shot.get("lanes", {})
	var path: Array[StringName] = []
	for at in range(1, shot["step"]):
		var open := run.lineup(at)
		path.append(open[mini(lanes.get(at, 0), open.size() - 1)]["id"])
	var perks: Array[StringName] = []
	perks.assign(ROUTE_PERKS.slice(0, path.size()))
	_give(run, path, perks, [150, 120, 96, 61, 150, 118, 84, 47][path.size()], path.size() * 2)
	run.bosses_beaten.assign(shot.get("beaten", []))


func _offer(run: RunProgress, offer: Array[StringName]) -> void:
	run.offer = offer
	run.healed = 15
	run.state = RunProgress.State.PICK


func _act(shot: String) -> void:
	var screen := get_tree().current_scene as RunScreen
	if ROUTE_SHOTS.has(shot) and ROUTE_SHOTS[shot].has("tap"):
		var map := screen.page as RunMap
		var tap: Array = ROUTE_SHOTS[shot]["tap"]
		var id: StringName = map.progress.lineup(tap[0])[tap[1]]["id"]
		(map.buttons[id] if id in map.buttons else map.peeks[id]).pressed.emit()
	match shot:
		"map_spikes", "map_pit", "map_hard", "map_rest":
			(screen.page as RunMap).buttons[StringName(shot.trim_prefix("map_"))].pressed.emit()
		"rest", "rest_full":
			var map := screen.page as RunMap
			map.buttons[&"rest"].pressed.emit()
			map.enter_button.pressed.emit()
		"pick_on":
			(screen.page as RunPick).buttons[&"wall_blast"].pressed.emit()
		"pick_wall":
			(screen.page as RunPick).buttons[&"wall_triple"].pressed.emit()
	await get_tree().process_frame


## 每一行字都要整個在安全區裡、沒被切到、彼此不重疊；每顆按鈕點得到的範圍夠大。
func _check_layout(shot: String) -> void:
	var page := (get_tree().current_scene as RunScreen).page
	var safe := SafeArea.rect().grow(0.5)
	var words: Array[Label] = []
	for node in page.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if control is TouchButton:
			var area := (control as TouchButton).touch_rect()
			if area.size.y < TouchButton.MIN_TOUCH_SIZE - 0.5 or not safe.encloses(control.get_global_rect()):
				_fail(shot, "按鈕太小或出界：%s %s" % [control.name, area])
		elif control is Label and not (control as Label).text.is_empty():
			var label := control as Label
			words.append(label)
			if not safe.encloses(label.get_global_rect()):
				_fail(shot, "字出界：%s %s" % [label.text, label.get_global_rect()])
			if label.get_visible_line_count() < label.get_line_count():
				_fail(shot, "字被切到：%s" % label.text)
	for i in words.size():
		for j in range(i + 1, words.size()):
			var both := words[i].get_global_rect().intersection(words[j].get_global_rect())
			if both.size.x > 2.0 and both.size.y > 2.0:
				_fail(shot, "字重疊：%s、%s" % [words[i].text, words[j].text])


func _fail(shot: String, what: String) -> void:
	_failures += 1
	print("[runui] FAIL: %s：%s" % [shot, what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
