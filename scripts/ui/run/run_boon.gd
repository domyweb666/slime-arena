class_name RunBoon
extends Control
## 打贏瘋牛之後：擺三個跳斬的強化，選一個這一趟帶著。
## 現在是替身（三顆按鈕加一句說明），正式的畫面由做強化的人重做：留著 boon_picked 與 buttons 就好。

signal boon_picked(id: StringName)

const T := KitColors.Tone
const BUTTON_SIZE := Vector2(520.0, 84.0)

var progress: RunProgress
## 強化的 id → 那一顆按鈕。
var buttons: Dictionary[StringName, TouchButton] = {}


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := Kit.ribbon("選一個強化", T.YELLOW)
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	for id in progress.boon_offer():
		var button := Kit.button("%s：%s" % [Boons.display_name(id), Boons.description(id)], T.WHITE, BUTTON_SIZE, 26)
		button.size_flags_horizontal = SIZE_SHRINK_CENTER
		button.pressed.connect(func() -> void: boon_picked.emit(id))
		column.add_child(button)
		buttons[id] = button
