class_name RunEvent
extends Control
## 怪事站：一件事、兩個選項。現在是替身（名字、一句話、兩顆按鈕），正式的畫面由做怪事頁的人重做：
## 是哪一件問 progress.event()，選不選得了問 progress.can_choose(i)，選了就發 option_chosen（RunScreen 會呼叫 progress.choose_event）。
## 「換牌的人」要交出哪一張牌：替身固定交第一張，正式的畫面要讓玩家自己挑。

signal option_chosen(option: int, card: StringName)

const T := KitColors.Tone
const OPTION_SIZE := Vector2(300.0, 92.0)

var progress: RunProgress
var option_buttons: Array[TouchButton] = []


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var data := progress.event()
	var column := RunScreen.make_column(self)
	var title := Kit.ribbon(data["name"])
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	column.add_child(Kit.label(data["line"], 30))
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	column.add_child(row)
	var options: Array = data["options"]
	for i in options.size():
		var button := Kit.button(options[i], T.GREEN if i == 0 else T.WHITE, OPTION_SIZE, 36)
		button.disabled = not progress.can_choose(i)
		button.pressed.connect(func() -> void: option_chosen.emit(i, progress.perks[0] if not progress.perks.is_empty() else &""))
		row.add_child(button)
		option_buttons.append(button)
