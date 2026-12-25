class_name LeagueStyle
extends RefCounted
## 聯賽、選卡、選裝備、結算的共用外觀：木板、石框、青銅邊、紅布。圖在 assets/league/（tools/art/league/make_ui.py 畫的）。
## 圖存成畫布的兩倍大，這裡縮回來用，手機上才清楚。

const DIR := "res://assets/league/"
## 大標題、按鈕用的粗明體。
const TITLE_FONT := preload("res://assets/fonts/NotoSerifTC-Black-subset.ttf")

const CREAM := Color("fbeccb")
const GOLD := Color("ffd98a")
const SUB := Color("dcc096")
const INK := Color("2e1a10")
const INK_SUB := Color("6b4a30")
const RED := Color("9c241a")
## 畫面壓暗的那一層。
const DIM := Color("1d1009", 0.62)
## 間距只用這三級。
const GAP_SMALL := 8
const GAP := 12
const GAP_LARGE := 20
## 離畫面邊多遠（左右、上下）。
const MARGIN := Vector2(28.0, 18.0)
## 一般按鈕多高（手機上 60 × 1.625 = 98 像素）。
const BUTTON_HEIGHT := 60.0
const PRESS_DEPTH := 6.0
## big_ribbon() 整塊多高（含兩頭燕尾）。
const BIG_RIBBON_HEIGHT := 211.0

static var _textures: Dictionary[String, Texture2D] = {}


## assets/league/ 的圖，大小是檔案的一半。
static func texture(name: String) -> Texture2D:
	if not _textures.has(name):
		var source := load(DIR + name + ".png") as Texture2D
		assert(source != null, "少了聯賽的圖：%s" % name)
		var image := source.get_image()
		image.generate_mipmaps()
		var halved := ImageTexture.create_from_image(image)
		halved.set_size_override(Vector2i(source.get_size()) / 2)
		_textures[name] = halved
	return _textures[name]


## 木板（青銅邊）、石框（羊皮紙底）。pad 是內容離外緣多遠。
static func board(pad := 28.0) -> StyleBoxTexture:
	return _nine("panel_wood", 36.0, pad)


static func stone(selected := false, pad := 32.0) -> StyleBoxTexture:
	return _nine("panel_stone_on" if selected else "panel_stone", 40.0, pad)


static func _nine(name: String, margin: float, pad: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture(name)
	style.set_texture_margin_all(margin)
	style.set_content_margin_all(pad)
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return style


## 按鈕：主要的是紅布青銅邊，其他是木頭。
static func button(text: String, primary: bool, size: Vector2, font_size: int) -> TouchButton:
	var made := TouchButton.create(text, TouchButton.Look.PRIMARY, size, font_size)
	dress_button(made, primary)
	return made


static func dress_button(target: TouchButton, primary: bool) -> void:
	var style := StyleBoxTexture.new()
	style.texture = texture("button_red" if primary else "button_wood")
	style.set_texture_margin_all(14.0)
	style.set_content_margin_all(4.0)
	style.content_margin_bottom = PRESS_DEPTH + 4.0
	target.add_theme_stylebox_override(&"normal", style)
	target.add_theme_color_override(&"font_color", CREAM)
	target.add_theme_constant_override(&"outline_size", 6)
	target.add_theme_color_override(&"font_outline_color", INK)
	target.add_theme_font_override(&"font", TITLE_FONT)


static func label(text: String, font_size: int, color: Color, title := false) -> Label:
	var made := Label.new()
	made.text = text
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override(&"font_size", font_size)
	UiStyle.plain_text(made, color)
	if title:
		made.add_theme_font_override(&"font", TITLE_FONT)
	return made


## 紅布橫幅，上面一行大字。寬度跟著字走。
static func banner(text: String, font_size := 40) -> Label:
	var made := label(text, font_size, CREAM, true)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.add_theme_constant_override(&"outline_size", 8)
	made.add_theme_color_override(&"font_outline_color", INK)
	var style := StyleBoxTexture.new()
	style.texture = texture("banner")
	style.texture_margin_left = 62.0
	style.texture_margin_right = 62.0
	style.content_margin_left = 80.0
	style.content_margin_right = 80.0
	style.content_margin_bottom = 14.0
	made.add_theme_stylebox_override(&"normal", style)
	made.custom_minimum_size.y = 88.0
	return made


## 對戰中大字底下的紅布（「突然死亡！」）：跟 banner() 同一塊布，放大重畫的，高度固定 BIG_RIBBON_HEIGHT，只拉寬。
static func big_ribbon() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture("banner_big")
	style.texture_margin_left = 148.0
	style.texture_margin_right = 148.0
	return style


static func picture(source: Texture2D, size: Vector2) -> TextureRect:
	var made := TextureRect.new()
	made.texture = source
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.custom_minimum_size = size
	return made


static func card_icon(id: String) -> Texture2D:
	return texture("icon_" + id)


## 裝備的圖：美術的圖示在就用，還沒有就用那一格的通用圖。
static func gear_icon(entry: Dictionary) -> Texture2D:
	var path := GearLook.icon_path(entry["id"])
	return load(path) as Texture2D if ResourceLoader.exists(path) else texture("icon_" + entry["slot"])


## 贏了幾場：亮的與還沒亮的圓牌排一排。
static func win_row(won: int, goal: int, side: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", GAP_SMALL)
	for i in goal:
		row.add_child(picture(texture("win_on" if i < won else "win_off"), Vector2.ONE * side))
	return row
