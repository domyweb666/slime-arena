extends Node
## 美術風格（autoload 名稱：Art）：卡通（預設）或像素（紅白機調色盤），用來比較兩種畫風。
## 貼圖一律用 Art.tex("tiles/floor.png") 拿：卡通讀 res://assets/，像素讀 res://assets/pixel/ 底下同樣的相對路徑。
## 像素圖還沒畫的話大聲報錯、先用卡通圖頂著跑（log 看得到缺哪張）；卡通圖不在就直接停下。
## 像素模式另外：3D 畫面套像素化＋調色盤後製（HUD 在上一層不受影響）、介面換像素字、2D 貼圖不做平滑。
## 選擇存在 user://art_style.cfg，重開遊戲還在。
## 命令列可以覆寫（自動測試用）：godot --path . -- --art=pixel|cartoon，值不合法就報錯並結束程式。
## F2 切換風格：存起來、時間速度歸 1、重新載入目前場景。

enum Style { CARTOON, PIXEL }

const CARTOON_DIR := "res://assets/"
const PIXEL_DIR := "res://assets/pixel/"
const SAVE_PATH := "user://art_style.cfg"
const SAVE_SECTION := "art"
const SAVE_KEY := "style"
const STYLE_FLAG := "--art"
const STYLE_NAMES := {
	"cartoon": Style.CARTOON,
	"pixel": Style.PIXEL,
}
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2
const TOGGLE_KEY := KEY_F2

const POST_SHADER := preload("res://shaders/pixel_post.gdshader")
## 像素字（俐方體 11 號，OFL 授權，見同資料夾的 Cubic_11_OFL.txt）。
const PIXEL_FONT_PATH := "res://assets/fonts/Cubic_11.ttf"
## 像素後製一格在 1280x720 基準畫面上佔幾個螢幕像素；視窗放大時跟著放大。
const BASE_GRAIN := 3.0
## 後製那一層：HUD 是 CanvasLayer 預設的第 1 層，後製放第 0 層，HUD 疊在上面不會被像素化。
const POST_LAYER := 0
## 紅白機調色盤（54 色，取自多米給的參考圖）。後製只會畫出這些顏色，像素貼圖也照這份檢查。
const PALETTE: Array[String] = [
	"747474", "24188C", "0000A8", "44009C", "8C0074", "A80010", "A40000", "7C0800", "402C00", "004400",
	"005000", "003C14", "183C5C", "000000",
	"BCBCBC", "0070EC", "2038EC", "8000F0", "BC00BC", "E40058", "D82800", "C84C0C", "887000", "009400",
	"00A800", "009038", "008088",
	"FCFCFC", "3CBCFC", "5C94FC", "CC88FC", "F478FC", "FC74B4", "FC7460", "FC9838", "F0BC3C", "80D010",
	"4CDC48", "58F898", "00E8D8", "787878",
	"A8E4FC", "C4D4FC", "D4C8FC", "FCC4FC", "FCC4D8", "FCBCB0", "FCD8A8", "FCE4A0", "E0FCA0", "A8F0BC",
	"B0FCCC", "9CFCF0", "C4C4C4",
]

var style := Style.CARTOON
## 拿過的貼圖（相對路徑 → 貼圖），換風格時清掉。缺像素圖的報錯也因此每張只報一次。
var _textures: Dictionary[String, Texture2D] = {}
var _post_layer: CanvasLayer
var _post_material: ShaderMaterial
var _pixel_theme: Theme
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
	if style == Style.PIXEL:
		var pixel_path := PIXEL_DIR + rel
		if ResourceLoader.exists(pixel_path):
			path = pixel_path
		else:
			push_error("[Art] 像素貼圖還沒畫：%s，先用卡通圖頂著" % pixel_path)
	var texture := load(path) as Texture2D
	assert(texture != null, "貼圖載入失敗：%s" % path)
	_textures[rel] = texture
	return texture


func is_pixel() -> bool:
	return style == Style.PIXEL


## 介面的根節點呼叫：像素模式時把像素字的 Theme 掛上去（卡通模式不動，照舊用 default_font.tres）。
## HUD 在 CanvasLayer 底下，CanvasLayer 會切斷 Theme 往下傳，所以根視窗的 Theme 傳不到，要在這裡再掛一次。
func apply_ui_theme(control: Control) -> void:
	if style != Style.PIXEL:
		return
	control.theme = _pixel_theme


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	get_viewport().set_input_as_handled()
	toggle_style()


## 卡通、像素互換，存起來，重新載入目前場景（場上所有貼圖、介面重建一次）。
func toggle_style() -> void:
	style = Style.PIXEL if style == Style.CARTOON else Style.CARTOON
	_save_style()
	_apply_style()
	# 擊殺慢動作中途切換的話，新場景不會有人把時間調回來。
	Engine.time_scale = 1.0
	print("[Art] 切換成%s風格，重新載入場景" % _style_name(style))
	var error := get_tree().reload_current_scene()
	if error != OK:
		push_error("[Art] 重新載入場景失敗：%s" % error_string(error))


func _process(_delta: float) -> void:
	# 只有像素模式會開 _process：視窗大小隨時會變，每幀算一次一格多大。
	var canvas_height := get_viewport().get_visible_rect().size.y
	var window_height := float(get_window().size.y)
	if canvas_height <= 0.0 or window_height <= 0.0:
		return
	var grain := maxf(1.0, roundf(BASE_GRAIN * window_height / canvas_height))
	_post_material.set_shader_parameter(&"grain", grain)


func _apply_style() -> void:
	_textures.clear()
	var root := get_tree().root
	if style == Style.PIXEL:
		_ensure_pixel_resources()
		root.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		root.theme = _pixel_theme
		if _post_layer == null:
			_post_layer = _build_post_layer()
			add_child(_post_layer)
		set_process(true)
	else:
		root.canvas_item_default_texture_filter = _cartoon_canvas_filter
		root.theme = null
		if _post_layer != null:
			_post_layer.queue_free()
			_post_layer = null
		set_process(false)


## 像素字的 Theme 與後製材質只在第一次進像素模式時建。
func _ensure_pixel_resources() -> void:
	if _pixel_theme != null:
		return
	var font := load(PIXEL_FONT_PATH) as FontFile
	assert(font != null, "像素字載入失敗：%s" % PIXEL_FONT_PATH)
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.hinting = TextServer.HINTING_NONE
	_pixel_theme = Theme.new()
	_pixel_theme.default_font = font

	var colors := PackedVector3Array()
	for hex in PALETTE:
		assert(Color.html_is_valid(hex), "調色盤顏色寫錯：%s" % hex)
		var color := Color.html(hex)
		colors.append(Vector3(color.r, color.g, color.b))
	assert(colors.size() == 54, "調色盤要剛好 54 色（shader 的陣列大小），現在 %d 色" % colors.size())
	_post_material = ShaderMaterial.new()
	_post_material.shader = POST_SHADER
	_post_material.set_shader_parameter(&"palette", colors)
	_post_material.set_shader_parameter(&"grain", BASE_GRAIN)


func _build_post_layer() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "PixelPost"
	layer.layer = POST_LAYER
	var rect := ColorRect.new()
	rect.name = "Screen"
	rect.material = _post_material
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
		"命令列參數不合法：%s（要寫成 %s=cartoon 或 %s=pixel）" % [argument, STYLE_FLAG, STYLE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)


func _style_name(value: Style) -> String:
	return STYLE_NAMES.find_key(value)
