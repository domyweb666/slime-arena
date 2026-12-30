extends Node
## 「打進羅馬」畫面截圖（開發用，正常遊玩不會載入）：選牌、休息、商人、怪事、結算。存到 .autotest/run_ui/<16x9 或 19x9>_<名字>.png。
## 路線圖不在這裡拍，看 act_map_shot.gd（三大關版，2026-12-30）。
## 商人、怪事、帶強化的那幾張（UIUX_NAMES）另外存一份到 .uiux/介面重做-2026-12-27/實機/<中文名>-窄 或 -寬.png；
## 三大關版的結算（ACT_NAMES）另外存一份到 .uiux/回饋-1230/三大關/。
## 順便檢查：字有沒有被切到或超出安全區、按鈕夠不夠大，有問題印 FAIL、回傳 1。
## 用法：godot --path . res://scenes/debug/RunUiShot.tscn --resolution 1280x720 -- --autotest-runui
##       godot --path . res://scenes/debug/RunUiShot.tscn --resolution 1559x720 -- --autotest-runui --safe-area=108,0,108,38
##       後面加 --shots=pick,shop 只拍那幾張。用測試的存檔，不會動到真的。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-runui"
const DIR := "res://.autotest/run_ui/"
const RUN := "res://scenes/main/Run.tscn"
## 每一張怎麼擺：order 是整趟走到第幾站（1 起算，前面的都走過了）；lanes 是前面哪幾站走下面那條（沒寫的走上面）；
## cards 是手上幾張牌（沒寫就是走過幾站幾張，最多 10）、boons 帶幾個強化（沒寫就是過了幾個大關幾個）；
## hp 血、total 手上可以花的頭盔、beaten 以前打倒過哪些頭目；
## enter 是直接走進眼前的哪一張（0 上、1 下），商人與怪事用；tap 是在路線圖上點哪一張再按進場（休息用）；
## event 是這一大關要抽到哪一件怪事；offer 是擺出來選的三張牌（選牌頁：order 那一站剛打完）；
## result 是結算頁（"win" 通關、"lose" 倒在 order 那一站）；notice 存檔提醒；fresh 剛拿到的成就（Achievements.LIST 的 id）。
const OFFER: Array[StringName] = [&"trap_pull", &"risk_feast", &"trap_fire"]
const SETUPS := {
	"pick": {"order": 9, "cards": 5, "offer": OFFER, "hp": 70},
	"pick_on": {"order": 9, "cards": 5, "offer": OFFER, "hp": 70},
	"pick_first": {"order": 1, "cards": 0, "offer": OFFER},
	"pick_many": {"order": 16, "cards": 12, "offer": OFFER, "hp": 95},
	"pick_fresh": {"order": 1, "cards": 0, "offer": OFFER, "fresh": ["hold"]},
	"pick_fresh_many": {"order": 1, "cards": 0, "offer": OFFER, "fresh": ["four", "again", "hold"]},
	"rest": {"order": 3, "hp": 42, "tap": 1},
	"rest_full": {"order": 3, "tap": 1},
	"shop": {"order": 9, "enter": 1, "total": 9, "hp": 118},
	"shop_bought": {"order": 9, "enter": 1, "total": 9, "hp": 118},
	"shop_poor": {"order": 9, "enter": 1, "cards": 2, "total": 2},
	"shop_many": {"order": 9, "enter": 1, "cards": 12, "boons": 2, "total": 9, "hp": 118},
	"event_veteran": {"order": 4, "lanes": {3: 1}, "event": &"veteran", "enter": 1, "boons": 1, "hp": 96},
	"event_veteran_after": {"order": 4, "lanes": {3: 1}, "event": &"veteran", "enter": 1, "boons": 1, "hp": 96},
	"event_veteran_weak": {"order": 4, "lanes": {3: 1}, "event": &"veteran", "enter": 1, "hp": 24},
	"event_gambler": {"order": 4, "event": &"gambler", "enter": 1, "total": 6},
	"event_gambler_after": {"order": 4, "event": &"gambler", "enter": 1, "total": 6},
	"event_gift": {"order": 4, "event": &"gift", "enter": 1, "hp": 61},
	"event_gift_after": {"order": 4, "event": &"gift", "enter": 1, "hp": 61},
	"event_trader": {"order": 4, "event": &"trader", "enter": 1},
	"event_trader_on": {"order": 4, "event": &"trader", "enter": 1, "cards": 7},
	"event_trader_after": {"order": 4, "event": &"trader", "enter": 1},
	"event_trader_no": {"order": 4, "event": &"trader", "enter": 1, "cards": 0},
	"result_first": {"order": 1, "result": "lose", "cards": 0},
	"result_lose": {"order": 9, "lanes": {3: 1}, "result": "lose", "cards": 6},
	"result_lose_boss": {"order": 12, "result": "lose", "cards": 9},
	"result_lose_last": {"order": 16, "lanes": {15: 1}, "result": "lose", "cards": 14},
	"result_broken": {"order": 9, "result": "lose", "cards": 6, "notice": RunProgress.NOTICE_SAVE_FAILED},
	"result_win": {"order": 18, "lanes": {16: 1, 17: 1}, "result": "win", "cards": 14, "boons": 2, "beaten": [&"bull", &"wall", &"champion"]},
}
## 另外存一份到 UIUX_DIR 的那幾張：拍哪一張 → 中文檔名。
const UIUX_DIR := "res://.uiux/介面重做-2026-12-27/實機/"
const UIUX_NAMES := {
	"shop": "商人", "shop_bought": "商人-買了雞腿和一張牌", "shop_poor": "商人-頭盔不夠",
	"event_veteran": "怪事-老兵", "event_veteran_after": "怪事-老兵-選了之後", "event_veteran_weak": "怪事-老兵-血不夠",
	"event_gambler": "怪事-賭徒", "event_gambler_after": "怪事-賭徒-選了之後",
	"event_gift": "怪事-貴族的禮物", "event_gift_after": "怪事-貴族的禮物-選了之後",
	"event_trader": "怪事-換牌的人", "event_trader_on": "怪事-換牌的人-點了一張", "event_trader_after": "怪事-換牌的人-選了之後",
	"event_trader_no": "怪事-換牌的人-不換",
	"pick_fresh": "選牌-剛拿到成就", "pick_fresh_many": "選牌-剛拿到三個成就",
}
## 三大關版另外存一份到 ACT_DIR 的那幾張。
const ACT_DIR := "res://.uiux/回饋-1230/三大關/"
const ACT_NAMES := {
	"result_lose": "結算-倒在第二大關", "result_lose_boss": "結算-倒在第二大關頭目", "result_lose_last": "結算-倒在第三大關",
	"result_win": "結算-通關", "result_first": "結算-倒在第一站",
	"pick": "選牌-第二大關第3站", "pick_many": "選牌-手上12張", "shop_many": "商人-手上12張",
}
## 每走一站多一張牌，照這個順序拿。
const PERKS: Array[StringName] = [
	&"wall_hurt", &"wall_blast", &"crash_far", &"wall_triple", &"crash_chain", &"wall_daze", &"crash_hurt", &"crash_quake",
	&"combo_four", &"combo_quick", &"combo_store", &"combo_streak", &"trap_decoy", &"trap_echo",
]
const BOONS: Array[StringName] = [&"boon_double", &"boon_shock"]

var _wanted: Array[String] = []
var _failures := 0


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_wanted.assign(SETUPS.keys())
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
		var wide := SafeArea.canvas_size.x > 1400.0
		var image := get_viewport().get_texture().get_image()
		image.save_png(ProjectSettings.globalize_path("%s%s_%s.png" % [DIR, "19x9" if wide else "16x9", shot]))
		for copy_to: Array in [[UIUX_DIR, UIUX_NAMES], [ACT_DIR, ACT_NAMES]]:
			if not (copy_to[1] as Dictionary).has(shot):
				continue
			var copy := ProjectSettings.globalize_path("%s%s-%s.png" % [copy_to[0], copy_to[1][shot], "寬" if wide else "窄"])
			var error := image.save_png(copy)
			if error != OK:
				_fail(shot, "存不了 %s（%d）" % [copy, error])
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[runui] ===== 拍完 %d 張，%d 個問題 =====" % [_wanted.size(), _failures])
	get_tree().quit(mini(_failures, 1))


func _set_up(shot: String) -> void:
	RunProgress.forget()
	# 上一張走進商人、怪事時存過檔（測試用的那一份），先拿掉，這一張才是從頭擺。
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	var run := RunProgress.current()
	run.start_again()
	if not SETUPS.has(shot):
		_fail(shot, "沒有這一張")
		return
	var setup: Dictionary = SETUPS[shot]
	var order: int = setup["order"]
	# 種子換到這一大關抽得到 event 那件怪事。
	run.run_seed = 7
	if setup.has("event"):
		var found := false
		for candidate in range(1, 500):
			if RunData.draw_event(candidate, RunData.act_at(order)) == setup["event"]:
				run.run_seed = candidate
				found = true
				break
		if not found:
			_fail(shot, "找不到抽得到這件怪事的種子")
	var lanes: Dictionary = setup.get("lanes", {})
	var walked := order if setup.has("offer") or setup.get("result", "") == "win" else order - 1
	var path: Array[StringName] = []
	for at in range(1, walked + 1):
		var open := run.lineup(at)
		path.append(open[mini(lanes.get(at, 0), open.size() - 1)]["id"])
	run.path = path
	var perks: Array[StringName] = []
	perks.assign(PERKS.slice(0, setup.get("cards", mini(path.size(), 10))))
	run.perks = perks
	var boons: Array[StringName] = []
	boons.assign(BOONS.slice(0, setup.get("boons", RunData.act_at(order))))
	run.boons = boons
	run.hp = setup.get("hp", run.max_hp())
	run.helmets = path.size() * 2
	run.takedowns = path.size() * 2
	run.helmets_total = setup.get("total", path.size() * 2 + 23)
	run.bosses_beaten.assign(setup.get("beaten", []))
	run.notice = setup.get("notice", "")
	run.state = RunProgress.State.MAP
	if setup.has("enter"):
		if not run.enter(run.lineup(order)[setup["enter"]]["id"]):
			_fail(shot, "走不進第 %d 站" % order)
	if setup.has("offer"):
		var offer: Array[StringName] = []
		offer.assign(setup["offer"])
		run.offer = offer
		run.healed = 15
		run.state = RunProgress.State.PICK
	if setup.has("result"):
		run.hp = 0 if setup["result"] == "lose" else run.hp
		run.won = setup["result"] == "win"
		run.state = RunProgress.State.RESULT
	if setup.has("fresh"):
		RunScreen.fresh_achievements.assign((setup["fresh"] as Array).map(func(id: String) -> Dictionary: return Achievements.find(id)))


func _act(shot: String) -> void:
	var screen := get_tree().current_scene as RunScreen
	var setup: Dictionary = SETUPS.get(shot, {})
	if setup.has("tap"):
		var map := screen.page as RunMap
		var id: StringName = map.progress.lineup(setup["order"])[setup["tap"]]["id"]
		if id in map.buttons:
			map.buttons[id].pressed.emit()
			map.enter_button.pressed.emit()
		else:
			_fail(shot, "這一站不能點：%s" % id)
	match shot:
		"pick_on":
			(screen.page as RunPick).buttons[OFFER[1]].pressed.emit()
		"pick_fresh_many":
			# 最右邊那張放大時離右上的成就最近。
			(screen.page as RunPick).buttons[OFFER[2]].pressed.emit()
		"shop_bought":
			var shop := screen.page as RunShop
			shop.buy_buttons[&"chicken"].pressed.emit()
			await _wait(0.5)
			shop.buy_buttons[&"card_common"].pressed.emit()
		"event_veteran_after", "event_gambler_after", "event_gift_after":
			(screen.page as RunEvent).option_buttons[0].pressed.emit()
		"event_trader_on", "event_trader_after":
			var trade := screen.page as RunEvent
			trade.card_buttons[trade.card_buttons.keys()[1]].pressed.emit()
			if shot == "event_trader_after":
				await get_tree().process_frame
				trade.option_buttons[0].pressed.emit()
		"event_trader_no":
			(screen.page as RunEvent).option_buttons[1].pressed.emit()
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
