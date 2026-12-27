class_name RunRest
extends Control
## 休息完：營火，血從多少補到多少，再按「繼續」回路線圖。血已經補好存好了，在這裡關掉遊戲也沒差。
## 樣子是新介面（Kit）：標題緞帶、一塊米白面板、一顆綠色的「繼續」。

signal closed

const T := KitColors.Tone
const BAR_SIZE := Vector2(560.0, 52.0)
const FIRE_SIDE := 168.0
const CONTINUE_SIZE := Vector2(300.0, 92.0)

var progress: RunProgress
var continue_button: TouchButton
var bar: RunHpBar


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := Kit.ribbon("休息")
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	var panel := RunScreen.make_panel(Vector2(36.0, 22.0))
	column.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	panel.add_child(inside)
	var fire := RunTile.create(RunTile.Show.STATION, progress.path[-1], Vector2.ONE * FIRE_SIDE)
	fire.tone = T.YELLOW
	fire.size_flags_horizontal = SIZE_SHRINK_CENTER
	inside.add_child(fire)
	var before := progress.hp - progress.healed
	bar = RunHpBar.create(progress.hp, progress.max_hp(), BAR_SIZE, 30, before)
	inside.add_child(bar)
	var words := "補了 %d 滴血，從 %d 變成 %d" % [progress.healed, before, progress.hp]
	RunScreen.add_line(inside, words if progress.healed > 0 else "血本來就是滿的", 28)
	continue_button = Kit.button("繼續", T.GREEN, CONTINUE_SIZE, 40)
	continue_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	continue_button.pressed.connect(func() -> void: closed.emit())
	column.add_child(continue_button)
	bar.play()
