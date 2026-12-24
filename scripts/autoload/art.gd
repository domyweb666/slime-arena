extends Node
## 美術風格（autoload 名稱：Art）：平塗（預設，第三版向量平塗畫風，規格 docs/畫風規格-第三版.md）或卡通，用來比較兩種畫風。
## 手機版只用平塗＋舊場景；新場景的模型（assets/nature/rocks、craftpix）不進 iPhone 包，見 export_presets.cfg 與 docs/素材授權清單.md。
## 貼圖一律用 Art.tex("tiles/floor.png") 拿：卡通讀 res://assets/，平塗讀 res://assets/flat/ 底下同樣的相對路徑。
## 平塗圖還沒畫的話大聲報錯、先用卡通圖頂著跑（log 看得到缺哪張）；卡通圖不在就直接停下。
## 平塗是平順的向量圖：不加後製、貼圖濾鏡照專案預設，兩種風格只差在讀哪一套圖與各自的 shader 開關。
##
## 2026-12-24 起遊戲固定是羅馬外觀：平塗、舊場景、LookSkin 的「原本」（場地與特效），介面是 LookSkin.rome()。
## 卡通、新場景、水燈夜、木版畫、果凍玩具的程式與圖都還在，但玩家進不去，只有開發時用命令列看：
## godot --path . -- --art=flat|cartoon --scene=old|new --look=classic|night|wood|gummy，值不合法就報錯並結束程式。
## 以前選的風格記在 user://art_style.cfg，現在不讀也不寫，裡面寫什麼都一樣進羅馬外觀。

enum Style { CARTOON, FLAT }

const CARTOON_DIR := "res://assets/"
const FLAT_DIR := "res://assets/flat/"
const LOOKS_DIR := "res://assets/looks/"
const STYLE_FLAG := "--art"
const STYLE_NAMES := {
	"cartoon": Style.CARTOON,
	"flat": Style.FLAT,
}
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2
const SCENE_FLAG := "--scene"
const SCENE_NAMES: Array[String] = ["old", "new"]
const LOOK_FLAG := "--look"
## 固定場面截圖工具（開發用）：命令列有這個才載入。
const LOOK_SHOT_FLAG := "--lookshot"
const LOOK_SHOT_SCRIPT := "res://scripts/debug/look_shot.gd"
const FONT_VARIATION_PATH := "res://default_font.tres"
const CLASSIC_FONT_PATH := "res://assets/fonts/NotoSansTC-Bold-subset.otf"

var style := Style.FLAT
## 平塗畫風用新場景（石頭圍欄＋堆疊草叢＋牆外花草）還是舊場景（方塊圍牆＋池塘）。
var new_scene := false
## 選的整體風格（LookSkin.ORDER 其中一個）。實際套用的問 skin()。
var look := LookSkin.CLASSIC
## 拿過的貼圖（相對路徑 → 貼圖）。缺平塗圖的報錯也因此每張只報一次。
var _textures: Dictionary[String, Texture2D] = {}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_style_argument()
	_apply_scene_argument()
	_apply_look_argument()
	_apply_font()


func _ready() -> void:
	if LOOK_SHOT_FLAG in OS.get_cmdline_user_args():
		var tool := Node.new()
		tool.name = "LookShot"
		tool.set_script(load(LOOK_SHOT_SCRIPT))
		get_tree().root.add_child.call_deferred(tool)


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
		var own_path := look_path(rel)
		if not own_path.is_empty():
			path = own_path
		elif ResourceLoader.exists(flat_path):
			path = flat_path
		else:
			push_error("[Art] 平塗貼圖還沒畫：%s，先用卡通圖頂著" % flat_path)
	var texture := load(path) as Texture2D
	assert(texture != null, "貼圖載入失敗：%s" % path)
	_textures[rel] = texture
	return texture


## 現在的整體風格自己有沒有畫這張圖（assets/looks/<風格>/ 底下同樣的相對路徑）；沒有就是空字串，照舊用平塗的。
func look_path(rel: String) -> String:
	if skin().is_classic():
		return ""
	var path := "%s%s/%s" % [LOOKS_DIR, skin().id, rel]
	return path if ResourceLoader.exists(path) else ""


func is_flat() -> bool:
	return style == Style.FLAT


## 現在是不是新場景（只有平塗畫風才有新場景）。
func is_new_scene() -> bool:
	return is_flat() and new_scene


## 現在套用的整體風格。卡通與新場景沒有做這幾套，一律是「原本」。
func skin() -> LookSkin:
	return LookSkin.of(look if is_flat() and not new_scene else LookSkin.CLASSIC)


## 整套介面共用一份字型資源（專案設定的預設字型）。2026-12-24 起介面一律是羅馬那一套，字型也跟著它，不跟整體風格換。
func _apply_font() -> void:
	var variation := load(FONT_VARIATION_PATH) as FontVariation
	var path := LookSkin.rome().font_path
	var classic_font := load(CLASSIC_FONT_PATH) as Font
	variation.variation_embolden = LookSkin.rome().font_embolden
	if path.is_empty():
		variation.base_font = classic_font
		variation.fallbacks = []
		return
	variation.base_font = load(path) as Font
	# 風格字型沒有的字退回原本那一份，不會缺字。
	variation.fallbacks = [classic_font]


## 找命令列的 --art=xxx，有就覆寫這次的風格。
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


## 找命令列的 --scene=old|new，有就覆寫這次的場景版本。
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


## 找命令列的 --look=xxx，有就覆寫這次的整體風格。
func _apply_look_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.get_slice("=", 0) != LOOK_FLAG:
			continue
		var value := StringName(argument.trim_prefix(LOOK_FLAG + "="))
		if not LookSkin.ORDER.has(value):
			push_error("命令列參數不合法：%s（要寫成 %s=classic、night、wood 或 gummy）" % [argument, LOOK_FLAG])
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return
		look = value
		print("[Art] 整體風格由命令列指定：%s" % value)


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=cartoon 或 %s=flat）" % [argument, STYLE_FLAG, STYLE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
