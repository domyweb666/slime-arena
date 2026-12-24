class_name MatchSetup
extends RefCounted
## 開戰前選的東西：電腦難度、單場練習要不要有菁英。存在 user://match_setup.cfg，重開遊戲還在。
## 開始畫面寫進來，GameManager 開場時讀難度。存檔壞掉或值不認得就大聲報錯、用普通／有菁英。
## 會去按開始畫面按鈕的測試（--menutest 開頭）用另一個檔，不會動到真的。

## 四級，對應聯賽的四個場地。FINAL 只給決賽用，開始畫面沒有這個選項（不在 DIFFICULTY_NAMES 裡）。
enum Difficulty { EASY, NORMAL, HARD, FINAL }

const SAVE_PATH := "user://match_setup.cfg"
const TEST_PATH := "user://match_setup_test.cfg"
const TEST_FLAG_PREFIX := "--menutest"
const SECTION := "match"
const KEY_DIFFICULTY := "difficulty"
const KEY_ELITES := "elites"
const DIFFICULTY_IDS := {
	Difficulty.EASY: "easy",
	Difficulty.NORMAL: "normal",
	Difficulty.HARD: "hard",
	Difficulty.FINAL: "final",
}
const DIFFICULTY_NAMES := {
	Difficulty.EASY: "簡單",
	Difficulty.NORMAL: "普通",
	Difficulty.HARD: "困難",
}


static func path_for_run() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(TEST_FLAG_PREFIX):
			return TEST_PATH
	return SAVE_PATH


static func load_difficulty() -> Difficulty:
	var id: Variant = _load(KEY_DIFFICULTY, DIFFICULTY_IDS[Difficulty.NORMAL])
	var found: Variant = DIFFICULTY_IDS.find_key(id)
	if found == null:
		push_error("[MatchSetup] 難度存檔的值不認得：%s（%s），先用普通" % [str(id), path_for_run()])
		return Difficulty.NORMAL
	return found


static func save_difficulty(value: Difficulty) -> bool:
	return _save(KEY_DIFFICULTY, DIFFICULTY_IDS[value])


## 單場練習要不要有菁英；沒選過就是有。
static func load_elites() -> bool:
	var value: Variant = _load(KEY_ELITES, true)
	if not value is bool:
		push_error("[MatchSetup] 要不要有菁英的值不認得：%s（%s），先當作有" % [str(value), path_for_run()])
		return true
	return value


static func save_elites(value: bool) -> bool:
	return _save(KEY_ELITES, value)


## 沒有存檔、讀不到、沒有這一欄，都回傳 fallback。
static func _load(key: String, fallback: Variant) -> Variant:
	var path := path_for_run()
	if not FileAccess.file_exists(path):
		return fallback
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK:
		push_error("[MatchSetup] 存檔讀不到：%s（%s），先用預設" % [path, error_string(error)])
		return fallback
	return file.get_value(SECTION, key, fallback)


## 只改這一欄，其他選項留著。原本的檔讀不到就重寫一份。
static func _save(key: String, value: Variant) -> bool:
	var path := path_for_run()
	var file := ConfigFile.new()
	if FileAccess.file_exists(path):
		var problem := file.load(path)
		if problem != OK:
			push_error("[MatchSetup] 原本的存檔讀不到：%s（%s），重寫一份" % [path, error_string(problem)])
			file = ConfigFile.new()
	file.set_value(SECTION, key, value)
	var error := file.save(path)
	if error != OK:
		push_error("[MatchSetup] 存檔失敗（%s）：%s" % [path, error_string(error)])
		return false
	return true
