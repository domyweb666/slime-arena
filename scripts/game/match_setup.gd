class_name MatchSetup
extends RefCounted
## 開戰前選的東西：目前只有電腦難度。存在 user://match_setup.cfg，重開遊戲還在。
## 開始畫面寫進來，GameManager 開場時讀。存檔壞掉或值不認得就大聲報錯、用普通。

## 四級，對應聯賽的四個場地。FINAL 只給決賽用，開始畫面沒有這個選項（不在 DIFFICULTY_NAMES 裡）。
enum Difficulty { EASY, NORMAL, HARD, FINAL }

const SAVE_PATH := "user://match_setup.cfg"
const SECTION := "match"
const KEY_DIFFICULTY := "difficulty"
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


static func load_difficulty() -> Difficulty:
	if not FileAccess.file_exists(SAVE_PATH):
		return Difficulty.NORMAL
	var file := ConfigFile.new()
	var error := file.load(SAVE_PATH)
	if error != OK:
		push_error("[MatchSetup] 難度存檔讀不到：%s（%s），先用普通" % [SAVE_PATH, error_string(error)])
		return Difficulty.NORMAL
	var id: Variant = file.get_value(SECTION, KEY_DIFFICULTY, "")
	var found: Variant = DIFFICULTY_IDS.find_key(id)
	if found == null:
		push_error("[MatchSetup] 難度存檔的值不認得：%s（%s），先用普通" % [str(id), SAVE_PATH])
		return Difficulty.NORMAL
	return found


static func save_difficulty(value: Difficulty) -> bool:
	var file := ConfigFile.new()
	file.set_value(SECTION, KEY_DIFFICULTY, DIFFICULTY_IDS[value])
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_error("[MatchSetup] 難度存檔失敗（%s）：%s" % [SAVE_PATH, error_string(error)])
		return false
	return true
