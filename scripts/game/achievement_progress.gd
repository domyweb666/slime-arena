class_name AchievementProgress
extends RefCounted
## 玩家累積的東西：玩幾場、連贏幾場、打倒過幾個不一樣的頭目、拿到哪些成就、哪些還沒看過（成就頁的小紅點）。
## 存在 user://progress.cfg，讀寫只在這支。沒有存檔就從 0 開始。
## 存檔壞掉：大聲報錯，把壞掉的那份改名留著（progress.cfg.broken），從 0 開始；個別欄位不合理就當 0。
## 跑測試、模擬、截圖時一律改用另一個檔（TEST_PATH），不會動到真的存檔。

const SAVE_PATH := "user://progress.cfg"
const TEST_PATH := "user://progress_test.cfg"
const BROKEN_SUFFIX := ".broken"
const TEMP_SUFFIX := ".tmp"
## 命令列有這些開頭的參數就是在測試。
const TEST_FLAG_PREFIXES: Array[String] = ["--autotest", "--sim", "--menutest", "--achievementtest", "--resultshot"]
const TOTALS := "totals"
const GOT := "got"
const UNSEEN := "unseen"
## 超過這個數字只可能是檔案被改過或壞掉。
const NUMBER_MAX := 1000000000

var plays := 0
var win_streak := 0
## 「打進羅馬」打倒過幾個不一樣的頭目（成就「四個都打倒」的進度）。哪幾個記在 RunProgress.bosses_beaten，這裡只記幾個，
## 每打完一場照那邊的數字更新、只會變多。舊存檔沒有這一欄就是 0。
var bosses := 0

## 拿到的成就 id → true；還沒在成就頁看過的 id → true。
var _got: Dictionary[String, bool] = {}
var _unseen: Dictionary[String, bool] = {}
var _path := ""


static func path_for_run() -> String:
	for argument in OS.get_cmdline_user_args():
		for prefix in TEST_FLAG_PREFIXES:
			if argument.begins_with(prefix):
				return TEST_PATH
	return SAVE_PATH


static func load_saved(path := path_for_run()) -> AchievementProgress:
	var progress := AchievementProgress.new()
	progress._path = path
	progress._load()
	return progress


func has(id: String) -> bool:
	return _got.has(id)


func got_count() -> int:
	return _got.size()


func unlock(id: String) -> void:
	assert(not Achievements.find(id).is_empty(), "沒有這個成就：%s" % id)
	_got[id] = true
	_unseen[id] = true


func is_unseen(id: String) -> bool:
	return _unseen.has(id)


func has_unseen() -> bool:
	return not _unseen.is_empty()


func mark_seen(id: String) -> void:
	_unseen.erase(id)


func mark_all_seen() -> void:
	_unseen.clear()


## 把一場加進來。run 是 AchievementStats.run_of(自己)。
func add_run(run: Dictionary) -> void:
	plays += 1
	win_streak = win_streak + 1 if run["won"] else 0
	bosses = maxi(bosses, int(run["bosses"]))


## 先寫到旁邊的暫存檔再換過去，寫到一半被關掉也不會毀掉原本那份。
func save() -> bool:
	var file := ConfigFile.new()
	file.set_value(TOTALS, "plays", plays)
	file.set_value(TOTALS, "win_streak", win_streak)
	file.set_value(TOTALS, "bosses", bosses)
	for id in _got:
		file.set_value(GOT, id, true)
	for id in _unseen:
		file.set_value(UNSEEN, id, true)
	var error := file.save(_path + TEMP_SUFFIX)
	if error == OK:
		error = DirAccess.rename_absolute(_path + TEMP_SUFFIX, _path)
	if error != OK:
		push_error("[AchievementProgress] 存檔失敗（%s）：%s" % [_path, error_string(error)])
		return false
	return true


func _load() -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := ConfigFile.new()
	var error := file.load(_path)
	if error != OK:
		var kept := DirAccess.rename_absolute(_path, _path + BROKEN_SUFFIX)
		push_error("[AchievementProgress] 存檔讀不到：%s（%s），從 0 開始；壞掉的那份%s" % [
			_path, error_string(error), "留在 " + _path + BROKEN_SUFFIX if kept == OK else "也搬不走",
		])
		return
	plays = _number(file, "plays")
	win_streak = _number(file, "win_streak")
	bosses = _number(file, "bosses")
	# 只認清單裡有的 id：以後拿掉的成就、被改過的檔都不會跑出奇怪的東西。
	for entry in Achievements.LIST:
		var id: String = entry["id"]
		if _flag(file, GOT, id):
			_got[id] = true
			if _flag(file, UNSEEN, id):
				_unseen[id] = true


func _number(file: ConfigFile, key: String) -> int:
	var value: Variant = file.get_value(TOTALS, key, 0)
	if value is int and value >= 0 and value <= NUMBER_MAX:
		return value
	push_error("[AchievementProgress] 存檔的 %s 不合理：%s，當作 0" % [key, value])
	return 0


func _flag(file: ConfigFile, section: String, key: String) -> bool:
	var value: Variant = file.get_value(section, key, false)
	return value is bool and value
