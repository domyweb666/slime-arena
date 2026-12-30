extends RefCounted
## 「打進羅馬」對戰中看這一趟帶著的牌與強化（2026-12-28）。只有打進羅馬會叫，舊模式不出現。
## 沒有 class_name，要用的檔自己 preload：const HandStrip := preload("res://scripts/ui/hand_strip.gd")
##   HandStrip.row(牌, 強化, 最寬多少)   GameHUD 左上那一列小圖，只有圖沒有字。放不下就整列一起縮小；縮到認不出來（比 ROW_CHIP_MIN 窄）就只放前幾張，後面接一塊「+N」。
##   HandStrip.list(牌, 強化)            暫停選單左邊那一塊米白面板：一張一列，小圖、名字、一句說明。超過 LIST_COLUMN_ROWS 列就分兩欄，不會長出畫面。
## 牌的小圖是 assets/run/perks/<id>_s.png；還沒有圖的牌，畫稀有度顏色的色塊加牌名第一個字頂著（有圖之後不用改這裡）。
## 強化的小牌子叫 RunBoon.chip（跟路線圖「手上的牌」那一列同一個）。一張牌、一個強化都沒有時兩個都回傳 null。

const PERK_DIR := "res://assets/run/perks/"
## HUD 那一列：一張最大多大、彼此隔多遠；小圖的圓角、描邊、底下的厚度。
const ROW_CHIP := Vector2(50.0, 40.0)
## 縮到比這個還窄，小圖就認不出來了。
const ROW_CHIP_MIN := 36.0
const ROW_GAP := 5
const ROW_RADIUS := 9.0
const ROW_BORDER := 3.2
const ROW_DEPTH := 3.0
## 暫停那一塊：標題、小圖多大、名字與說明的字級、列與列隔多遠、面板的字離邊多遠。
const LIST_TITLE := "這一趟帶著的牌"
const LIST_BOON_TAG := "強化"
const LIST_CHIP := Vector2(58.0, 46.0)
const LIST_TITLE_SIZE := 22
const LIST_NAME_SIZE := 22
const LIST_LINE_SIZE := 18
const LIST_ROW_GAP := 5
const LIST_TEXT_GAP := 12
const LIST_PAD := Vector2(18.0, 12.0)
## 名字跟說明兩行貼近一點（預設的行距在這麼小的字太鬆，十列會太高）。
const LIST_LINES_GAP := -5
## 一欄最多幾列（再多就分兩欄）；兩欄隔多遠。
const LIST_COLUMN_ROWS := 9
const LIST_COLUMN_GAP := 22


## room 是這一列最多可以多寬。
## boon 是這一趟帶的強化：一個 id 或一串（Boons.as_list）。
static func row(perks: Array[StringName], boon: Variant, room: float) -> HBoxContainer:
	var boons := Boons.as_list(boon)
	var slots := perks.size() + boons.size()
	if slots == 0:
		return null
	var made := HBoxContainer.new()
	made.name = "HandRow"
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_constant_override(&"separation", ROW_GAP)
	var shown := perks.size()
	if (room - ROW_GAP * (slots - 1)) / slots < ROW_CHIP_MIN:
		# 最小的小圖放得下幾格：強化全放、留一格給「+N」，剩下的給前幾張牌。
		var fit := floori((room + ROW_GAP) / (ROW_CHIP_MIN + ROW_GAP))
		shown = clampi(fit - boons.size() - 1, 0, perks.size() - 1)
		slots = shown + boons.size() + 1
	var shrink := minf((room - ROW_GAP * (slots - 1)) / (ROW_CHIP.x * slots), 1.0)
	var chip_size := (ROW_CHIP * shrink).floor()
	for id in perks.slice(0, shown):
		made.add_child(_chip(id, chip_size, ROW_RADIUS * shrink, ROW_BORDER, ROW_DEPTH))
	if shown < perks.size():
		made.add_child(RunTile.more_chip(perks.size() - shown, chip_size, ROW_RADIUS * shrink, ROW_BORDER, ROW_DEPTH))
	for id in boons:
		made.add_child(RunBoon.chip(id, LIST_NAME_SIZE, false, chip_size, false))
	return made


static func list(perks: Array[StringName], boon: Variant) -> PanelContainer:
	var boons := Boons.as_list(boon)
	if perks.is_empty() and boons.is_empty():
		return null
	var panel := PanelContainer.new()
	panel.name = "HandList"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.CREAM, 22.0, Kit.DEPTH, Kit.LIP, Kit.BORDER, LIST_PAD))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LIST_ROW_GAP)
	panel.add_child(column)
	var title := _ink(LIST_TITLE, LIST_TITLE_SIZE, KitColors.CARD_TEXT)
	title.name = "Title"
	column.add_child(title)
	var rows: Array[Control] = []
	for id in perks:
		var data := RunData.perk(id)
		if data.is_empty():
			push_error("[HandStrip] 沒有這張牌，不列：%s" % id)
			continue
		var chip := _chip(id, LIST_CHIP, 11.0, 3.7, 3.7)
		rows.append(_list_row("Perk_%s" % id, chip, data["name"], data["line"]))
	for id in boons:
		var chip := RunBoon.chip(id, LIST_NAME_SIZE, true, LIST_CHIP, false)
		rows.append(_list_row("Boon_%s" % id, chip, "%s（%s）" % [Boons.display_name(id), LIST_BOON_TAG], Boons.description(id)))
	if rows.size() <= LIST_COLUMN_ROWS:
		for made in rows:
			column.add_child(made)
		return panel
	# 太多列：分左右兩欄，左邊先排滿一半。
	var halves := HBoxContainer.new()
	halves.name = "Columns"
	halves.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halves.add_theme_constant_override(&"separation", LIST_COLUMN_GAP)
	column.add_child(halves)
	@warning_ignore("integer_division")
	var left_count := (rows.size() + 1) / 2
	var side: VBoxContainer
	for i in rows.size():
		if i == 0 or i == left_count:
			side = VBoxContainer.new()
			side.mouse_filter = Control.MOUSE_FILTER_IGNORE
			side.add_theme_constant_override(&"separation", LIST_ROW_GAP)
			halves.add_child(side)
		side.add_child(rows[i])
	return panel


static func has_art(perk_id: StringName) -> bool:
	return ResourceLoader.exists(PERK_DIR + "%s_s.png" % perk_id)


static func _chip(id: StringName, chip_size: Vector2, radius: float, border: float, depth: float) -> Chip:
	var data := RunData.perk(id)
	assert(not data.is_empty(), "沒有這張牌：%s" % id)
	var box := Kit.box(KitColors.Tone.GRAY, radius, depth, 0.0, border)
	box.fill = KitColors.RARITY[data["rarity"]]
	var picture := load(PERK_DIR + "%s_s.png" % id) as Texture2D if has_art(id) else null
	return Chip.new(id, chip_size, box, picture, "" if picture != null else (data["name"] as String).left(1))


static func _list_row(row_name: String, chip: Control, title: String, line: String) -> HBoxContainer:
	var made := HBoxContainer.new()
	made.name = row_name
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_constant_override(&"separation", LIST_TEXT_GAP)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.add_child(chip)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", LIST_LINES_GAP)
	made.add_child(words)
	var name_label := _ink(title, LIST_NAME_SIZE, KitColors.OUTLINE)
	name_label.name = "Name"
	words.add_child(name_label)
	var line_label := _ink(line, LIST_LINE_SIZE, KitColors.CARD_TEXT)
	line_label.name = "Line"
	words.add_child(line_label)
	return made


## 米白面板上的字：深色、不描邊、靠左。
static func _ink(text: String, font_size: int, color: Color) -> Label:
	var label := Kit.label(text, font_size, color, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


## 一張牌的小圖：稀有度顏色的色塊，上面是牌面小圖；沒有圖就寫牌名第一個字。
class Chip extends Control:
	## 沒有圖時那個字占面的幾成高。
	const LETTER_SHARE := 0.7

	var perk_id := &""
	## 沒有圖時寫的那個字；有圖是空的。
	var letter := ""

	var _box: KitBox
	var _picture: Texture2D

	func _init(id: StringName, chip_size: Vector2, box: KitBox, picture: Texture2D, first_letter: String) -> void:
		perk_id = id
		name = "Chip_%s" % id
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = chip_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_box = box
		_picture = picture
		letter = first_letter

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_style_box(_box, area)
		var face := _box.face_rect(area)
		if _picture == null:
			Kit.draw_text(self, get_theme_default_font(), face.get_center(), letter, roundi(face.size.y * LETTER_SHARE))
			return
		var room := face.grow(-1.0)
		var scale_by := minf(room.size.x / _picture.get_width(), room.size.y / _picture.get_height())
		var shown := Vector2(_picture.get_size()) * scale_by
		draw_texture_rect(_picture, Rect2(room.get_center() - shown * 0.5, shown), false)
