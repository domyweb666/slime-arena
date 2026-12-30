extends Node
## 玩家自己調的偏好（autoload 名稱：Prefs）：音樂音量、音效音量、要不要震動。存在 user://prefs.cfg，重開遊戲還在。
## 設定頁（SettingsScreen）改這裡；音量一改就套到 Music、SFX 兩條音軌（default_bus_layout.tres），震動由 Haptics 來問。
## 存檔讀不到、值不對（不是數字、不在 0～1、不是真假）就用預設值並印警告，不會讓遊戲開不起來。
## 命令列有 test 字樣或 --sim 開頭的參數（自動測試、模擬）時用另一個檔，不動玩家真的設定。

signal changed

const SAVE_PATH := "user://prefs.cfg"
const TEST_PATH := "user://prefs_test.cfg"
const SECTION := "prefs"
const KEY_MUSIC := "music_volume"
const KEY_SFX := "sfx_volume"
const KEY_HAPTICS := "haptics"
const DEFAULT_MUSIC := 0.8
const DEFAULT_SFX := 1.0
const DEFAULT_HAPTICS := true
const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"

## 0～1，滑桿上的位置。實際音量是它的平方（耳朵聽起來才是平均地變大變小）。
var music_volume := DEFAULT_MUSIC
var sfx_volume := DEFAULT_SFX
var haptics := DEFAULT_HAPTICS
## 存在哪個檔（測試會換掉）。
var path := SAVE_PATH


## 這次執行是不是自動測試或模擬（不動真的設定、不出聲）。
static func is_test_run() -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.contains("test") or argument.begins_with("--sim"):
			return true
	return false


func _ready() -> void:
	if is_test_run():
		path = TEST_PATH
	load_saved()


## 從存檔讀進來並套用。沒有存檔就是預設值。
func load_saved() -> void:
	music_volume = DEFAULT_MUSIC
	sfx_volume = DEFAULT_SFX
	haptics = DEFAULT_HAPTICS
	if FileAccess.file_exists(path):
		var file := ConfigFile.new()
		var error := file.load(path)
		if error != OK:
			push_warning("[Prefs] 設定檔讀不到：%s（%s），先用預設值" % [path, error_string(error)])
		else:
			music_volume = _volume_from(file, KEY_MUSIC, DEFAULT_MUSIC)
			sfx_volume = _volume_from(file, KEY_SFX, DEFAULT_SFX)
			var saved: Variant = file.get_value(SECTION, KEY_HAPTICS, DEFAULT_HAPTICS)
			if saved is bool:
				haptics = saved
			else:
				push_warning("[Prefs] 震動的值不認得：%s，先用預設值" % str(saved))
	_apply()
	changed.emit()


## 改音量：馬上聽得到，還沒存檔（拖滑桿時一直叫，放開再 save()）。
func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply()
	changed.emit()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply()
	changed.emit()


func set_haptics(value: bool) -> void:
	haptics = value
	changed.emit()


func save() -> bool:
	var file := ConfigFile.new()
	file.set_value(SECTION, KEY_MUSIC, music_volume)
	file.set_value(SECTION, KEY_SFX, sfx_volume)
	file.set_value(SECTION, KEY_HAPTICS, haptics)
	var error := file.save(path)
	if error != OK:
		push_warning("[Prefs] 設定存不進去（%s）：%s" % [path, error_string(error)])
		return false
	return true


func _volume_from(file: ConfigFile, key: String, fallback: float) -> float:
	var saved: Variant = file.get_value(SECTION, key, fallback)
	if not (saved is float or saved is int) or is_nan(saved) or saved < 0.0 or saved > 1.0:
		push_warning("[Prefs] %s 的值不對：%s（要 0～1），先用預設值 %s" % [key, str(saved), fallback])
		return fallback
	return float(saved)


func _apply() -> void:
	_set_bus(MUSIC_BUS, music_volume)
	_set_bus(SFX_BUS, sfx_volume)


func _set_bus(bus_name: StringName, volume: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		push_warning("[Prefs] 沒有這條音軌：%s（default_bus_layout.tres 少了它）" % bus_name)
		return
	AudioServer.set_bus_mute(bus, volume <= 0.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume * volume, 0.0001)))
