extends Node
## 三大關版路線圖（排法三：只看眼前這一站）的截圖（開發用，正常遊玩不會載入）。
## 存到 .uiux/回饋-1230/三大關/<名字>-窄.png（1280×720）或 -寬.png（1559×720 加瀏海）。
## 進度直接在記憶體裡擺好，路線圖直接掛上來拍（後面不載場地，底是實心的深紫）。用測試的存檔，不會動到真的。
## 順便檢查：字有沒有被切到、超出安全區、疊在一起，按鈕夠不夠大，大牌的內容有沒有超出牌身；有問題印 FAIL、回傳 1。
## 用法：godot --path . res://scenes/debug/ActMapShot.tscn --resolution 1280x720 -- --autotest-actmap
##       godot --path . res://scenes/debug/ActMapShot.tscn --resolution 1559x720 -- --autotest-actmap --safe-area=108,0,108,38
##       後面加 --shots=名字,名字 只拍那幾張（名字是 SHOTS 的鍵）。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-actmap"
const DIR := "res://.uiux/回饋-1230/三大關/"
## 每一張：order 是整趟走到第幾站（1 起算）；lanes 是前面哪幾站走下面那條（沒寫的走上面）；tap 是點眼前的哪一張（0 上、1 下，沒寫不點）；
## hp 血、total 手上可以花的頭盔、cards 手上幾張牌（沒寫就是走過幾站幾張，最多 10）、beaten 以前打倒過哪些頭目、notice 存檔提醒。
const SHOTS := {
	"第一大關-第1步-沙坑-單一站": {"order": 1},
	"第一大關-第3步-硬仗或休息-還沒點": {"order": 3, "hp": 61},
	"第一大關-第3步-點了休息": {"order": 3, "hp": 61, "tap": 1},
	"第一大關-第4步-火盆或怪事-還沒點": {"order": 4, "lanes": {3: 1}, "hp": 121},
	"第一大關-第4步-點了怪事": {"order": 4, "lanes": {3: 1}, "hp": 121, "tap": 1},
	"第一大關-第6步-頭目瘋牛": {"order": 6, "lanes": {4: 1}, "hp": 96},
	"第二大關-第1步-滾木-單一站": {"order": 7, "hp": 150},
	"第二大關-第2步-牛欄或懸賞-還沒點": {"order": 8, "hp": 118, "total": 8},
	"第二大關-第2步-點了牛欄": {"order": 8, "hp": 118, "total": 8, "tap": 0},
	"第二大關-第3步-亂鬥或商人-還沒點": {"order": 9, "hp": 118, "total": 8},
	"第二大關-第3步-點了亂鬥": {"order": 9, "hp": 118, "total": 8, "tap": 0},
	"第二大關-第3步-點了商人": {"order": 9, "hp": 118, "total": 8, "tap": 1},
	"第二大關-第3步-存檔提醒": {"order": 9, "hp": 118, "total": 8, "notice": RunProgress.NOTICE_SAVE_FAILED},
	"第二大關-第6步-頭目-打倒過": {"order": 12, "lanes": {9: 1, 10: 1}, "hp": 84, "beaten": [&"bull", &"wall", &"spear"]},
	"第三大關-第1步-圍攻-六種對手": {"order": 13, "hp": 150, "cards": 12},
	"第三大關-第2步-兩行規則-還沒點": {"order": 14, "hp": 47, "cards": 12},
	"第三大關-第2步-點了滾木懸賞": {"order": 14, "hp": 47, "cards": 12, "tap": 1},
	"第三大關-第4步-大亂鬥或怪事": {"order": 16, "lanes": {15: 1}, "hp": 102, "cards": 14},
	"第三大關-第6步-頭目冠軍": {"order": 18, "lanes": {16: 1, 17: 1}, "hp": 133, "cards": 14},
	# 手上的牌很多：放不下的收成「+N」，不互相蓋住（有岔路時那一列比較窄）。
	"手牌-路線圖-16張": {"order": 18, "lanes": {16: 1, 17: 1}, "hp": 133, "cards": 14},
	"手牌-路線圖-岔路-12張": {"order": 14, "hp": 47, "cards": 12},
}
const PERKS: Array[StringName] = [
	&"wall_hurt", &"wall_blast", &"crash_far", &"wall_triple", &"crash_chain", &"wall_daze", &"crash_hurt", &"crash_quake",
	&"combo_four", &"combo_quick", &"combo_store", &"combo_streak", &"trap_decoy", &"trap_echo",
]
## 每過一個大關的頭目多帶一個強化。
const BOONS: Array[StringName] = [&"boon_double", &"boon_shock"]
const SEED := 7

var _wanted: Array[String] = []
var _failures := 0
var _layer: CanvasLayer


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_wanted.assign(SHOTS.keys())
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_wanted.assign(Array(argument.trim_prefix("--shots=").split(",", false)))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	await _wait(0.3)
	var wide := SafeArea.canvas_size.x > 1400.0
	for shot in _wanted:
		if not SHOTS.has(shot):
			_fail(shot, "沒有這一張")
			continue
		var map := _show(SHOTS[shot])
		await _wait(0.3)
		var setup: Dictionary = SHOTS[shot]
		if setup.has("tap"):
			var id: StringName = map.progress.lineup(setup["order"])[setup["tap"]]["id"]
			if id in map.buttons:
				map.buttons[id].pressed.emit()
			else:
				_fail(shot, "這一站不能點：%s" % id)
		await _wait(0.4)
		_check_layout(shot, map)
		await DrawnFrame.wait(get_tree())
		var path := ProjectSettings.globalize_path("%s%s-%s.png" % [DIR, shot, "寬" if wide else "窄"])
		var error := get_viewport().get_texture().get_image().save_png(path)
		if error != OK:
			_fail(shot, "存不了 %s（%d）" % [path, error])
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[actmap] ===== 拍完 %d 張（%s），%d 個問題 =====" % [_wanted.size(), "寬" if wide else "窄", _failures])
	get_tree().quit(mini(_failures, 1))


## 把進度擺成這一張要的樣子，掛一張新的路線圖。
func _show(setup: Dictionary) -> RunMap:
	if _layer != null:
		remove_child(_layer)
		_layer.queue_free()
	RunProgress.forget()
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	var run := RunProgress.current()
	run.start_again()
	run.run_seed = SEED
	var order: int = setup["order"]
	var lanes: Dictionary = setup.get("lanes", {})
	var path: Array[StringName] = []
	for at in range(1, order):
		var open := run.lineup(at)
		path.append(open[mini(lanes.get(at, 0), open.size() - 1)]["id"])
	run.path = path
	run.state = RunProgress.State.MAP
	var perks: Array[StringName] = []
	perks.assign(PERKS.slice(0, setup.get("cards", mini(path.size(), 10))))
	run.perks = perks
	var boons: Array[StringName] = []
	boons.assign(BOONS.slice(0, RunData.act_at(order)))
	run.boons = boons
	run.hp = setup.get("hp", run.max_hp())
	run.helmets_total = setup.get("total", path.size() * 2)
	run.bosses_beaten.assign(setup.get("beaten", []))
	run.notice = setup.get("notice", "")
	_layer = CanvasLayer.new()
	add_child(_layer)
	_layer.add_child(Kit.backdrop(true))
	var map := RunMap.new(run)
	_layer.add_child(map)
	return map


## 每一行字都要整個在安全區裡、沒被切到、彼此不重疊；每顆按鈕點得到的範圍夠大；大牌裡的東西不超出大牌。
func _check_layout(shot: String, map: RunMap) -> void:
	var safe := SafeArea.rect().grow(0.5)
	var words: Array[Label] = []
	for node in map.find_children("*", "Control", true, false):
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
	for card in map.find_children("Card_*", "Control", true, false):
		var frame := (card as Control).get_global_rect()
		for node in card.find_children("*", "Control", true, false):
			var inside := node as Control
			if inside.is_visible_in_tree() and not inside is TouchButton and not frame.grow(0.5).encloses(inside.get_global_rect()):
				_fail(shot, "超出大牌：%s %s（牌 %s）" % [inside.get_class(), inside.get_global_rect(), frame])


func _fail(shot: String, what: String) -> void:
	_failures += 1
	print("[actmap] FAIL: %s：%s" % [shot, what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
