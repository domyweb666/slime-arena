class_name RunPick
extends Control
## 打贏之後三張牌選一張。先求能選，樣子之後再做。

signal card_picked(id: StringName)

const CARD_SIZE := Vector2(360.0, 88.0)

var progress: RunProgress
## 牌的 id → 按鈕。
var buttons: Dictionary[StringName, TouchButton] = {}


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := LeagueStyle.banner("選一張牌")
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	for id in progress.offer:
		var card := RunData.perk(id)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override(&"separation", LeagueStyle.GAP)
		row.add_child(stack)
		RunScreen.add_line(stack, "%s　%s" % [RunData.SCHOOLS[card["school"]], RunData.RARITY_NAMES[card["rarity"]]], 24, LeagueStyle.GOLD)
		var button := LeagueStyle.button(card["name"], true, CARD_SIZE, 34)
		button.pressed.connect(func() -> void: card_picked.emit(id))
		stack.add_child(button)
		buttons[id] = button
		var line := RunScreen.add_line(stack, card["line"], 24)
		line.custom_minimum_size.x = CARD_SIZE.x
		line.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
