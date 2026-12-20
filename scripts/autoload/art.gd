extends Node
## 美術風格（autoload 名稱：Art）：平塗（預設，第三版向量平塗畫風，規格 docs/畫風規格-第三版.md）或卡通，用來比較兩種畫風。
## 手機版只用平塗＋舊場景；新場景的模型（assets/nature/rocks、craftpix）不進 iPhone 包，見 export_presets.cfg 與 docs/素材授權清單.md。
## 貼圖一律用 Art.tex("tiles/floor.png") 拿：卡通讀 res://assets/，平塗讀 res://assets/flat/ 底下同樣的相對路徑。
## 平塗圖還沒畫的話大聲報錯、先用卡通圖頂著跑（log 看得到缺哪張）；卡通圖不在就直接停下。
## 平塗是平順的向量圖：不加後製、貼圖濾鏡照專案預設，兩種風格只差在讀哪一套圖與各自的 shader 開關。
## 選擇存在 user://art_style.cfg，重開遊戲還在。舊存檔寫的 "pixel"（紅白機像素版）、"hd2d"（HD-2D 版）都已拿掉，讀到就當成平塗，並改存成新值。
## 命令列可以覆寫（自動測試用）：godot --path . -- --art=flat|cartoon，值不合法就報錯並結束程式。
## F2 切換風格：存起來、時間速度歸 1、重新載入目前場景。
## 場景版本（2026-12-17 多米：舊場景＝極簡石頭版，另外搭一個新場景來比）：只有平塗畫風有兩版，卡通照舊。
## F3 切換舊／新場景（存在同一個存檔），命令列 --scene=old|new 覆寫。新場景：石頭圍欄、堆疊草叢、牆外花草樹叢（LushScenery）；舊場景：方塊圍牆＋牆外樹林（2026-12-17 深夜多米要兩邊圍欄互換）。

enum Style { CARTOON, FLAT }

const CARTOON_DIR := "res://assets/"
const FLAT_DIR := "res://assets/flat/"
const SAVE_PATH := "user://art_style.cfg"
const SAVE_SECTION := "art"
const SAVE_KEY := "style"
const STYLE_FLAG := "--art"
const STYLE_NAMES := {
	"cartoon": Style.CARTOON,
	"flat": Style.FLAT,
}
## 舊版的風格存檔值（紅白機像素版、HD-2D 版，都已拿掉），讀到就當平塗。
const LEGACY_NAMES: Array[String] = ["pixel", "hd2d"]
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2
const TOGGLE_KEY := KEY_F2
const SCENE_TOGGLE_KEY := KEY_F3
const SCENE_KEY := "scene"
const SCENE_FLAG := "--scene"
const SCENE_NAMES: Array[String] = ["old", "new"]

var style := Style.FLAT
## 平塗畫風用新場景（石頭圍欄＋堆疊草叢＋牆外花草）還是舊場景（方塊圍牆＋樹林，極簡）。
var new_scene := false
## 拿過的貼圖（相對路徑 → 貼圖），換風格時清掉。缺平塗圖的報錯也因此每張只報一次。
var _textures: Dictionary[String, Texture2D] = {}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	style = _load_saved_style()
	new_scene = _load_saved_scene()
	_apply_style_argument()
	_apply_scene_argument()


## 拿一張貼圖。rel 是 assets/ 底下的相對路徑，例如 "tiles/floor.png"。
func tex(rel: String) -> Texture2D:
	assert(not rel.is_empty() and not rel.begins_with("res://"), "Art.tex 要給 assets/ 底下的相對路徑：%s" % rel)
	if _textures.has(rel):
		return _textures[rel]
	var cartoon_path := CARTOON_DIR + rel
	assert(ResourceLoader.exists(cartoon_path), "找不到卡通貼圖：%s" % cartoon_path)
	var path := cartoon_path
	if style == Style.FLAT:
		var flat_path := FLAT_DIR + rel
		if ResourceLoader.exists(flat_path):
			path = flat_path
		else:
			push_error("[Art] 平塗貼圖還沒畫：%s，先用卡通圖頂著" % flat_path)
	var texture := load(path) as Texture2D
	assert(texture != null, "貼圖載入失敗：%s" % path)
	_textures[rel] = texture
	return texture


func is_flat() -> bool:
	return style == Style.FLAT


## 現在是不是新場景（只有平塗畫風才有新場景）。
func is_new_scene() -> bool:
	return is_flat() and new_scene


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == TOGGLE_KEY:
		get_viewport().set_input_as_handled()
		toggle_style()
	elif key.keycode == SCENE_TOGGLE_KEY:
		get_viewport().set_input_as_handled()
		toggle_scene()


## 舊、新場景互換，存起來，重新載入目前場景。卡通畫風沒有新場景，按了只提示。
func toggle_scene() -> void:
	if not is_flat():
		print("[Art] 卡通畫風沒有新場景，先按 F2 換成平塗")
		return
	new_scene = not new_scene
	_save_style()
	Engine.time_scale = 1.0
	print("[Art] 切換成%s場景，重新載入場景" % ("新" if new_scene else "舊"))
	var error := get_tree().reload_current_scene()
	if error != OK:
		push_error("[Art] 重新載入場景失敗：%s" % error_string(error))


## 卡通、平塗互換，存起來，重新載入目前場景（場上所有貼圖、介面重建一次）。
func toggle_style() -> void:
	style = Style.FLAT if style == Style.CARTOON else Style.CARTOON
	_save_style()
	_textures.clear()
	# 擊殺慢動作中途切換的話，新場景不會有人把時間調回來。
	Engine.time_scale = 1.0
	print("[Art] 切換成%s風格，重新載入場景" % _style_name(style))
	var error := get_tree().reload_current_scene()
	if error != OK:
		push_error("[Art] 重新載入場景失敗：%s" % error_string(error))


## 讀存檔的風格。沒有存檔就是平塗；存檔壞掉或值不認得就大聲報錯、用平塗。
func _load_saved_style() -> Style:
	if not FileAccess.file_exists(SAVE_PATH):
		return Style.FLAT
	var file := ConfigFile.new()
	var error := file.load(SAVE_PATH)
	if error != OK:
		push_error("[Art] 風格存檔讀不到：%s（%s），先用平塗" % [SAVE_PATH, error_string(error)])
		return Style.FLAT
	var value: Variant = file.get_value(SAVE_SECTION, SAVE_KEY, "")
	if value is String and LEGACY_NAMES.has(value):
		print("[Art] 風格存檔是已拿掉的舊風格（%s），改成平塗並重新存檔" % value)
		style = Style.FLAT
		_save_style()
		return Style.FLAT
	if not value is String or not STYLE_NAMES.has(value):
		push_error("[Art] 風格存檔的值不認得：%s（%s），先用平塗" % [str(value), SAVE_PATH])
		return Style.FLAT
	return STYLE_NAMES[value]


## 讀存檔的場景版本。沒有存檔或沒寫就是舊場景。
func _load_saved_scene() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return false
	return file.get_value(SAVE_SECTION, SCENE_KEY, "old") == "new"


func _save_style() -> void:
	var file := ConfigFile.new()
	file.set_value(SAVE_SECTION, SAVE_KEY, _style_name(style))
	file.set_value(SAVE_SECTION, SCENE_KEY, "new" if new_scene else "old")
	var error := file.save(SAVE_PATH)
	if error != OK:
		push_error("[Art] 風格存檔寫不進去：%s（%s）" % [SAVE_PATH, error_string(error)])


## 找命令列的 --art=xxx，有就覆寫這次的風格（不寫進存檔）。
func _apply_style_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(STYLE_FLAG):
			continue
		var value := argument.trim_prefix(STYLE_FLAG)
		if not value.begins_with("=") or not STYLE_NAMES.has(value.trim_prefix("=")):
			_reject_argument(argument)
			return
		style = STYLE_NAMES[value.trim_prefix("=")]
		print("[Art] 美術風格由命令列指定：%s" % value.trim_prefix("="))


## 找命令列的 --scene=old|new，有就覆寫這次的場景版本（不寫進存檔）。
func _apply_scene_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(SCENE_FLAG + "="):
			continue
		var value := argument.trim_prefix(SCENE_FLAG + "=")
		if not SCENE_NAMES.has(value):
			push_error("命令列參數不合法：%s（要寫成 %s=old 或 %s=new）" % [argument, SCENE_FLAG, SCENE_FLAG])
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return
		new_scene = value == "new"
		print("[Art] 場景版本由命令列指定：%s" % value)


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=cartoon 或 %s=flat）" % [argument, STYLE_FLAG, STYLE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)


func _style_name(value: Style) -> String:
	return STYLE_NAMES.find_key(value)
