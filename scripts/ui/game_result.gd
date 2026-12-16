class_name GameResult
extends Control
## 對戰結束畫面：誰贏、排名、再來一局。內容放在一塊紫色面板上，每一行排名左邊是那隻史萊姆的頭像。

signal restart_requested

const WIN_COLOR := Color(1.0, 0.86, 0.3)
const LOSE_COLOR := Color(0.85, 0.88, 0.95)

## 結算面板底圖：外框淡紫、內圈金邊、四角金色包角，中間是素色紫，用九宮格撐開。
const PANEL_TEXTURE_PATH := "ui/result_panel.png"
## 九宮格四邊切多寬（原圖 512，包角約 40，切 48 把包角和金邊整個留在角上不被拉）。
const PANEL_SLICE := 48.0
## 字離面板外緣多遠（左右、上下），要大於外框加金邊的寬度，字才不會壓到框。
const PANEL_PAD_X := 60.0
const PANEL_PAD_Y := 44.0

## 頭像：自己固定用綠色那張；AI 照名字對（名字在 GameManager.AI_NAMES）。
## 名字對不到的 AI 就不顯示頭像，不拿別人的頂替。
const PLAYER_AVATAR_PATH := "ui/avatar_player.png"
const AI_AVATAR_PATHS: Dictionary[String, String] = {
	"小紅": "ui/avatar_red.png",
	"小藍": "ui/avatar_blue.png",
	"小黃": "ui/avatar_yellow.png",
}
## 結算排名那一行的頭像邊長（字是 30，頭像比字略大一點）。
const ROW_AVATAR_SIZE := 40.0

var _title: Label
var _rank_list: VBoxContainer


## 這個角色的頭像；對不到就回 null（呼叫的地方要把頭像藏起來）。HUD 排名欄也用這個。
static func avatar_of(character: SlimeCharacter) -> Texture2D:
	if character.is_local_player:
		return Art.tex(PLAYER_AVATAR_PATH)
	if not AI_AVATAR_PATHS.has(character.display_name):
		return null
	return Art.tex(AI_AVATAR_PATHS[character.display_name])


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "ResultPanel"
	panel.add_theme_stylebox_override(&"panel", _make_panel_style())
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 14)
	panel.add_child(column)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", 64)
	_title.add_theme_constant_override(&"outline_size", 10)
	_title.add_theme_color_override(&"font_outline_color", Color.BLACK)
	column.add_child(_title)

	# 排名清單只佔最寬那一行的寬度、整塊置中；每一行頭像對齊在同一條直線上，字靠左。
	_rank_list = VBoxContainer.new()
	_rank_list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rank_list.add_theme_constant_override(&"separation", 4)
	column.add_child(_rank_list)

	var again := Button.new()
	again.text = "再來一局"
	again.custom_minimum_size = Vector2(280.0, 78.0)
	again.add_theme_font_size_override(&"font_size", 32)
	again.pressed.connect(func() -> void: restart_requested.emit())
	column.add_child(again)
	hide()


func show_result(winner: SlimeCharacter, ranking: Array[SlimeCharacter]) -> void:
	var player_won := winner.is_local_player
	_title.text = "你贏了！" if player_won else "%s 獲勝" % winner.display_name
	_title.add_theme_color_override(&"font_color", WIN_COLOR if player_won else LOSE_COLOR)
	for child in _rank_list.get_children():
		child.queue_free()
	for i in ranking.size():
		var character := ranking[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 12)
		_rank_list.add_child(row)

		# 對不到頭像時留一格同寬的空位，字才不會跟別行錯開。
		var avatar := TextureRect.new()
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avatar.custom_minimum_size = Vector2.ONE * ROW_AVATAR_SIZE
		avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		avatar.texture = avatar_of(character)
		row.add_child(avatar)

		var label := Label.new()
		label.text = "%d.  %s　%d 殺" % [i + 1, character.display_name, character.kills]
		label.add_theme_font_size_override(&"font_size", 30)
		label.add_theme_color_override(&"font_color", character.body_color.lerp(Color.WHITE, 0.35))
		label.add_theme_constant_override(&"outline_size", 6)
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		row.add_child(label)
	show()


func _make_panel_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = Art.tex(PANEL_TEXTURE_PATH)
	style.set_texture_margin_all(PANEL_SLICE)
	style.content_margin_left = PANEL_PAD_X
	style.content_margin_right = PANEL_PAD_X
	style.content_margin_top = PANEL_PAD_Y
	style.content_margin_bottom = PANEL_PAD_Y
	return style
