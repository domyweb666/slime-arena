extends Node
## 美術風格（autoload 名稱：Art）：卡通（預設）或 HD-2D（像素貼圖放在 3D 場景裡＋電影感後製），用來比較兩種畫風。
## 貼圖一律用 Art.tex("tiles/floor.png") 拿：卡通讀 res://assets/，HD-2D 讀 res://assets/hd2d/ 底下同樣的相對路徑。
## HD-2D 圖還沒畫的話大聲報錯、先用卡通圖頂著跑（log 看得到缺哪張）；卡通圖不在就直接停下。
## HD-2D 模式另外：3D 畫面套後製（移軸景深、泛光、調色、光束、暗角，HUD 在上一層不受影響）、2D 貼圖不做平滑。
## 選擇存在 user://art_style.cfg，重開遊戲還在。舊存檔寫的 "pixel"（紅白機像素版，已拿掉）當成 HD-2D 讀，並改存成新值。
## 命令列可以覆寫（自動測試用）：godot --path . -- --art=hd2d|cartoon，值不合法就報錯並結束程式。
## F2 切換風格：存起來、時間速度歸 1、重新載入目前場景。

enum Style { CARTOON, HD2D }

const CARTOON_DIR := "res://assets/"
const HD2D_DIR := "res://assets/hd2d/"
const SAVE_PATH := "user://art_style.cfg"
const SAVE_SECTION := "art"
const SAVE_KEY := "style"
const STYLE_FLAG := "--art"
const STYLE_NAMES := {
	"cartoon": Style.CARTOON,
	"hd2d": Style.HD2D,
}
## 舊版的像素風格存檔值，讀到就當 HD-2D。
const LEGACY_PIXEL_NAME := "pixel"
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2
const TOGGLE_KEY := KEY_F2

## HD-2D 後製（效果強度都寫在 shader 的 uniform 預設值）。
const POST_SHADER := preload("res://shaders/hd2d_post.gdshader")
## 後製那一層：HUD 是 CanvasLayer 預設的第 1 層，後製放第 0 層，HUD 疊在上面不會被模糊。
const POST_LAYER := 0

var style := Style.CARTOON
## 拿過的貼圖（相對路徑 → 貼圖），換風格時清掉。缺 HD-2D 圖的報錯也因此每張只報一次。
var _textures: Dictionary[String, Texture2D] = {}
var _post_layer: CanvasLayer
## 卡通模式下根視窗原本的 2D 貼圖濾鏡（專案設定），切回卡通時還原。
var _cartoon_canvas_filter: Viewport.DefaultCanvasItemTextureFilter


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	style = _load_saved_style()
	_apply_style_argument()


func _ready() -> void:
	_cartoon_canvas_filter = get_tree().root.canvas_item_default_texture_filter
	_apply_style()


## 拿一張貼圖。rel 是 assets/ 底下的相對路徑，例如 "tiles/floor.png"。
func tex(rel: String) -> Texture2D:
	assert(not rel.is_empty() and not rel.begins_with("res://"), "Art.tex 要給 assets/ 底下的相對路徑：%s" % rel)
	if _textures.has(rel):
		return _textures[rel]
	var cartoon_path := CARTOON_DIR + rel
	assert(ResourceLoader.exists(cartoon_path), "找不到卡通貼圖：%s" % cartoon_path)
	var path := cartoon_path
	if style == Style.HD2D:
		var hd2d_path := HD2D_DIR + rel
		if ResourceLoader.exists(hd2d_path):
			path = hd2d_path
		else:
			push_error("[Art] HD-2D 貼圖還沒畫：%s，先用卡通圖頂著" % hd2d_path)
	var texture := load(path) as Texture2D
	assert(texture != null, "貼圖載入失敗：%s" % path)
	_textures[rel] = texture
	return texture


func is_hd2d() -> bool:
	return style == Style.HD2D


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	get_viewport().set_input_as_handled()
	toggle_style()


## 卡通、HD-2D 互換，存起來，重新載入目前場景（場上所有貼圖、介面重建一次）。
func toggle_style() -> void:
	style = Style.HD2D if style == Style.CARTOON else Style.CARTOON
	_save_style()
	_apply_style()
	# 擊殺慢動作中途切換的話，新場景不會有人把時間調回來。
	Engine.time_scale = 1.0
	print("[Art] 切換成%s風格，重新載入場景" % _style_name(style))
	var error := get_tree().reload_current_scene()
	if error != OK:
		push_error("[Art] 重新載入場景失敗：%s" % error_string(error))


func _apply_style() -> void:
	_textures.clear()
	var root := get_tree().root
	if style == Style.HD2D:
		root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		if _post_layer == null:
			_post_layer = _build_post_layer()
			add_child(_post_layer)
	else:
		root.canvas_item_default_texture_filter = _cartoon_canvas_filter
		if _post_layer != null:
			_post_layer.queue_free()
			_post_layer = null


func _build_post_layer() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Hd2dPost"
	layer.layer = POST_LAYER
	var material := ShaderMaterial.new()
	material.shader = POST_SHADER
	var rect := ColorRect.new()
	rect.name = "Screen"
	rect.material = material
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 只負責畫，不吃滑鼠／觸控。
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	return layer


## 讀存檔的風格。沒有存檔就是卡通；存檔壞掉或值不認得就大聲報錯、用卡通。
func _load_saved_style() -> Style:
	if not FileAccess.file_exists(SAVE_PATH):
		return Style.CARTOON
	var file := ConfigFile.new()
	var error := file.load(SAVE_PATH)
	if error != OK:
		push_error("[Art] 風格存檔讀不到：%s（%s），先用卡通" % [SAVE_PATH, error_string(error)])
		return Style.CARTOON
	var value: Variant = file.get_value(SAVE_SECTION, SAVE_KEY, "")
	if value is String and value == LEGACY_PIXEL_NAME:
		print("[Art] 風格存檔是舊的像素版（%s），改成 HD-2D 並重新存檔" % LEGACY_PIXEL_NAME)
		style = Style.HD2D
		_save_style()
		return Style.HD2D
	if not value is String or not STYLE_NAMES.has(value):
		push_error("[Art] 風格存檔的值不認得：%s（%s），先用卡通" % [str(value), SAVE_PATH])
		return Style.CARTOON
	return STYLE_NAMES[value]


func _save_style() -> void:
	var file := ConfigFile.new()
	file.set_value(SAVE_SECTION, SAVE_KEY, _style_name(style))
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


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=cartoon 或 %s=hd2d）" % [argument, STYLE_FLAG, STYLE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)


func _style_name(value: Style) -> String:
	return STYLE_NAMES.find_key(value)
