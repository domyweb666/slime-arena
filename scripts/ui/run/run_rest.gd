class_name RunRest
extends Control
## 休息完：營火，血從多少補到多少，再按「繼續」回路線圖。血已經補好存好了，在這裡關掉遊戲也沒差。

signal closed

const BAR_SIZE := Vector2(620.0, 60.0)

var progress: RunProgress
var continue_button: TouchButton
var bar: RunHpBar


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := LeagueStyle.banner("休息")
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(40.0))
	column.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	panel.add_child(inside)
	inside.add_child(RunTile.create(RunTile.Show.STATION, progress.path[-1], Vector2(180.0, 180.0)))
	var before := progress.hp - progress.healed
	bar = RunHpBar.create(progress.hp, progress.max_hp(), BAR_SIZE, 34, before)
	inside.add_child(bar)
	var words := "補了 %d 滴血，從 %d 變成 %d" % [progress.healed, before, progress.hp]
	RunScreen.add_line(inside, words if progress.healed > 0 else "血本來就是滿的", 28, LeagueStyle.GOLD)
	continue_button = LeagueStyle.button("繼續", true, Vector2(320.0, 92.0), 40)
	continue_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	continue_button.pressed.connect(func() -> void: closed.emit())
	column.add_child(continue_button)
	bar.play()
