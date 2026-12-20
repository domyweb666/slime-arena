class_name LicensePage
extends CanvasLayer
## 授權頁（開始畫面角落「授權」鈕打開）：用到的別人的素材、字型、引擎，各自的作者、授權與連結，一頁往下捲。
## 清單照 docs/素材授權清單.md 裡「要標的」那幾項；素材有增減，那份跟這裡要一起改。
## Godot 與它用到的第三方元件的聲明直接跟引擎拿，換引擎版本會自己跟著變。
## 內容很長，第一次打開才建。

signal closed

const LAYER := 2
const DIM_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const TITLE_TEXT := "授權"
const TITLE_FONT_SIZE := 40
const HEADER_FONT_SIZE := 28
const BODY_FONT_SIZE := 22
const LEGAL_FONT_SIZE := 18
const BACK_SIZE := Vector2(140.0, 64.0)
## 面板離安全區多遠、內容離面板外緣多遠。
const SCREEN_MARGIN := 12.0
const PANEL_PAD := Vector2(48.0, 40.0)
const ITEM_GAP := 8.0
const SECTION_GAP := 20.0
## 網址那一行的高度（要點得到）。
const LINK_HEIGHT := 56.0
## 捲軸多粗、內容離捲軸多遠。
const SCROLL_PAD := 20

const FONT_LICENSE_PATH := "res://assets/fonts/OFL.txt"
## 素材：標題、說明、網址。
const CREDITS: Array[Dictionary] = [
	{
		"title": "音效：Helton Yan",
		"body": "Pixel Combat，CC BY 4.0。有修改：修短、轉成單聲道、調過音量。",
		"links": ["https://creativecommons.org/licenses/by/4.0/", "https://heltonyan.itch.io/pixelcombat"],
	},
	{
		"title": "場景素材：Emerald Eel Entertainment",
		"body": "Low Poly Foliage Pack 001",
		"links": [],
	},
]
const FONT_TITLE := "字型：Noto Sans TC"
const FONT_BODY := "SIL Open Font License 1.1。只留下遊戲用得到的字。"
const ENGINE_TITLE := "遊戲引擎：Godot Engine"
const ENGINE_BODY := "MIT License"
const ENGINE_LINK := "https://godotengine.org/license"
const PARTS_TITLE := "Godot 用到的第三方元件"

var back_button: TouchButton
var scroll: ScrollContainer

var _safe: Control
var _list: VBoxContainer


func _ready() -> void:
	layer = LAYER
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel_style := GameResult.make_panel_style()
	panel_style.content_margin_left = PANEL_PAD.x
	panel_style.content_margin_right = PANEL_PAD.x
	panel_style.content_margin_top = PANEL_PAD.y
	panel_style.content_margin_bottom = PANEL_PAD.y
	_safe = PanelContainer.new()
	_safe.name = "LicensePanel"
	_safe.add_theme_stylebox_override(&"panel", panel_style)
	add_child(_safe)
	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(SECTION_GAP))
	_safe.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", int(SECTION_GAP))
	column.add_child(header)
	back_button = TouchButton.create("返回", TouchButton.Look.NORMAL, BACK_SIZE, HEADER_FONT_SIZE)
	back_button.name = "BackButton"
	back_button.pressed.connect(close)
	header.add_child(back_button)
	header.add_child(_make_label(TITLE_TEXT, TITLE_FONT_SIZE, FlatPalette.CREAM))

	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	hide()


func open() -> void:
	if _list == null:
		_build_list()
	scroll.scroll_vertical = 0
	show()


func close() -> void:
	hide()
	closed.emit()


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2.ONE * SCREEN_MARGIN)


func _build_list() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_right", SCROLL_PAD)
	scroll.add_child(margin)
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_list.add_theme_constant_override(&"separation", int(ITEM_GAP))
	margin.add_child(_list)

	for credit in CREDITS:
		_add_section(credit["title"], credit["body"], credit["links"])
	_add_section(FONT_TITLE, FONT_BODY, [])
	var font_license := FileAccess.get_file_as_string(FONT_LICENSE_PATH)
	if font_license.is_empty():
		push_error("[LicensePage] 讀不到字型授權全文：%s" % FONT_LICENSE_PATH)
	_add_legal(font_license)
	_add_section(ENGINE_TITLE, ENGINE_BODY, [ENGINE_LINK])
	_add_legal(Engine.get_license_text())
	_add_engine_parts()


## 引擎裡每個第三方元件的版權人與授權名稱，後面接每種授權的全文。
func _add_engine_parts() -> void:
	_add_section(PARTS_TITLE, "", [])
	for component in Engine.get_copyright_info():
		var lines := PackedStringArray([component["name"]])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("© " + holder)
			lines.append("License: " + part["license"])
		_add_legal("\n".join(lines))
	var licenses := Engine.get_license_info()
	for license_name: String in licenses:
		_add_legal("%s\n\n%s" % [license_name, licenses[license_name]])


func _add_section(title: String, body: String, links: Array) -> void:
	if _list.get_child_count() > 0:
		var space := Control.new()
		space.mouse_filter = Control.MOUSE_FILTER_PASS
		space.custom_minimum_size.y = SECTION_GAP - ITEM_GAP
		_list.add_child(space)
	_list.add_child(_make_label(title, HEADER_FONT_SIZE, FlatPalette.AMBER))
	if body != "":
		_list.add_child(_make_wrapped(body, BODY_FONT_SIZE))
	for link: String in links:
		# 點了用瀏覽器開。用內建的 LinkButton：捲動時它會自己取消，不會滑一下就跳出去。
		var button := LinkButton.new()
		button.text = link
		button.uri = link
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.custom_minimum_size.y = LINK_HEIGHT
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.add_theme_font_size_override(&"font_size", BODY_FONT_SIZE)
		button.add_theme_color_override(&"font_color", FlatPalette.AMBER_LIGHT)
		_list.add_child(button)


func _add_legal(text: String) -> void:
	_list.add_child(_make_wrapped(text, LEGAL_FONT_SIZE))


func _make_wrapped(text: String, font_size: int) -> Label:
	var label := _make_label(text, font_size, FlatPalette.CREAM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
