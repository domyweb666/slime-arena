class_name RunShop
extends Control
## 商人站。現在是替身：只有一顆「走了」。正式的畫面由做商人頁的人重做：
## 東西與價錢問 progress.shop_goods()，買是 progress.buy(id)，要離開就發 closed（RunScreen 會呼叫 progress.leave_shop()）。

signal closed

const T := KitColors.Tone
const LEAVE_SIZE := Vector2(300.0, 92.0)

var progress: RunProgress
var leave_button: TouchButton


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := Kit.ribbon("商人")
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	column.add_child(RunScreen.helmet_count(progress.helmets_total, 46.0, 30))
	leave_button = Kit.button("走了", T.GREEN, LEAVE_SIZE, 40)
	leave_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	leave_button.pressed.connect(func() -> void: closed.emit())
	column.add_child(leave_button)
