extends Node
## 美術風格（autoload 名稱：Art）：道具、特效、介面小圖用平塗（預設，規格 docs/畫風規格-第三版.md）或卡通。
## 貼圖一律用 Art.tex("ui/icon_kill.png") 拿：卡通讀 res://assets/，平塗讀 res://assets/flat/ 底下同樣的相對路徑。
## 平塗圖還沒畫的話大聲報錯、先用卡通圖頂著跑（log 看得到缺哪張）；卡通圖不在就直接停下。
## 玩家看到的一律是平塗。卡通只有開發時用命令列看：godot --path . -- --art=flat|cartoon，值不合法就報錯並結束程式。
## 角色、場地、整套介面不分這兩種，看 GladiatorVisual、ArenaDressing、LookSkin。

enum Style { CARTOON, FLAT }

const CARTOON_DIR := "res://assets/"
const FLAT_DIR := "res://assets/flat/"
const STYLE_FLAG := "--art"
const STYLE_NAMES := {
	"cartoon": Style.CARTOON,
	"flat": Style.FLAT,
}
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2

var style := Style.FLAT
## 拿過的貼圖（相對路徑 → 貼圖）。缺平塗圖的報錯也因此每張只報一次。
var _textures: Dictionary[String, Texture2D] = {}


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_style_argument()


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


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=cartoon 或 %s=flat）" % [argument, STYLE_FLAG, STYLE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
