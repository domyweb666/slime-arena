extends Node
## 固定羅馬外觀的測試（正常遊玩不會載入）：開始畫面沒有「風格」鈕，舊的風格存檔寫什麼都一樣進羅馬外觀。
## 用法：godot --headless --path . -- --looktest

const OLD_SAVE_PATH := "user://art_style.cfg"

var _passes := 0
var _failures: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var had_save := FileAccess.file_exists(OLD_SAVE_PATH)
	var saved := FileAccess.get_file_as_bytes(OLD_SAVE_PATH) if had_save else PackedByteArray()
	for old: Array in [["flat", "old", "night"], ["flat", "old", "gummy"], ["cartoon", "new", "wood"], ["壞掉", "壞掉", "壞掉"]]:
		var file := ConfigFile.new()
		file.set_value("art", "style", old[0])
		file.set_value("art", "scene", old[1])
		file.set_value("art", "look", old[2])
		_check(file.save(OLD_SAVE_PATH) == OK, "寫得進舊存檔 %s" % [old])
		# 自動載入的 Art 只在開遊戲時建一次：另外建一個，走一樣的啟動路。
		var fresh := (load("res://scripts/autoload/art.gd") as GDScript).new() as Node
		add_child(fresh)
		_check(fresh.is_flat() and not fresh.is_new_scene() and fresh.skin().is_classic(), "舊存檔是 %s：還是羅馬外觀" % [old])
		fresh.queue_free()
	if had_save:
		var back := FileAccess.open(OLD_SAVE_PATH, FileAccess.WRITE)
		back.store_buffer(saved)
		back.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OLD_SAVE_PATH))
	_check(UiStyle.skin().id == LookSkin.rome().id, "介面是羅馬那一套")
	var start := get_tree().current_scene as StartScreen
	_check(start != null and start.find_child("LookButton", true, false) == null, "開始畫面沒有「風格」鈕")
	_check(start != null and start.find_child("Hero", true, false) != null, "開始畫面站著大劍客")
	print("[looktest] 通過 %d 項，失敗 %d 項" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _check(passed: bool, what: String) -> void:
	if passed:
		_passes += 1
	else:
		_failures.append(what)
	print("[looktest] %s: %s" % ["PASS" if passed else "FAIL", what])
