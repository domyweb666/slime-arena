class_name GameResult
extends Control
## 對戰結束畫面：誰贏、排名、再來一局。

signal restart_requested

const WIN_COLOR := Color(1.0, 0.86, 0.3)
const LOSE_COLOR := Color(0.85, 0.88, 0.95)

var _title: Label
var _rank_list: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 14)
	center.add_child(column)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", 64)
	_title.add_theme_constant_override(&"outline_size", 10)
	_title.add_theme_color_override(&"font_outline_color", Color.BLACK)
	column.add_child(_title)

	_rank_list = VBoxContainer.new()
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
		var row := Label.new()
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.text = "%d.  %s　%d 殺" % [i + 1, character.display_name, character.kills]
		row.add_theme_font_size_override(&"font_size", 30)
		row.add_theme_color_override(&"font_color", character.body_color.lerp(Color.WHITE, 0.35))
		row.add_theme_constant_override(&"outline_size", 6)
		row.add_theme_color_override(&"font_outline_color", Color.BLACK)
		_rank_list.add_child(row)
	show()
