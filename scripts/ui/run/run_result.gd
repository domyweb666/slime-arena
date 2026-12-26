class_name RunResult
extends Control
## 一趟走完或倒下的結算。先求能再來一趟，樣子之後再做。

signal again_requested
signal home_requested

const BUTTON_SIZE := Vector2(300.0, 88.0)

var progress: RunProgress
var again_button: TouchButton
var home_button: TouchButton


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := LeagueStyle.banner("你打進羅馬了！" if progress.won else "你倒下了")
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(title)
	RunScreen.add_line(column, "打贏 %d 場，打倒 %d 個人" % [progress.path.filter(func(id: StringName) -> bool: return RunData.is_fight(RunData.station(id))).size(), progress.takedowns])
	RunScreen.add_line(column, "這一趟拿到 %d 個頭盔，總共有 %d 個" % [progress.helmets, progress.helmets_total])
	if not progress.notice.is_empty():
		RunScreen.add_line(column, progress.notice, 22, LeagueStyle.GOLD)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	home_button = LeagueStyle.button("回主畫面", false, BUTTON_SIZE, 32)
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	again_button = LeagueStyle.button("再來一趟", true, BUTTON_SIZE, 36)
	again_button.pressed.connect(func() -> void: again_requested.emit())
	row.add_child(again_button)
