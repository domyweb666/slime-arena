class_name RunResult
extends Control
## 一趟結束：走到第幾大關的哪一站、打倒幾個人、拿到幾個頭盔、手上的牌，最大顆是「再來一趟」。
## 樣子是新介面（Kit）：標題緞帶（通關是黃的、倒下是紅的）、一塊米白面板、綠色的「再來一趟」與白色的「回主畫面」。

signal again_requested
signal home_requested

const T := KitColors.Tone
const PANEL_WIDTH := 900.0
const PANEL_PAD := Vector2(28.0, 18.0)
const STATION_SIDE := 60.0
const STOP_WIDTH := 78.0
const ROAD_WIDTH := 22.0
const NUMBER_SIDE := 52.0
const AGAIN_SIZE := Vector2(380.0, 100.0)
const HOME_SIZE := Vector2(236.0, 84.0)
## 還沒走到的路。
const ROAD_LATER := Color("cdc3a6")

var progress: RunProgress
var again_button: TouchButton
var home_button: TouchButton


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	# 倒下的那一聲在那一場的結算已經播過；打到一半關掉遊戲的沒有那一場結算，這裡補。
	if progress.won:
		Sfx.play(&"win", -2.0)
	elif progress.left_mid_fight:
		Sfx.play(&"lose", -2.0)
	var column := RunScreen.make_column(self)
	column.add_theme_constant_override(&"separation", RunScreen.GAP)
	var title := Kit.ribbon("你打進羅馬了！", T.YELLOW) if progress.won else Kit.ribbon("倒在%s" % _fell_at())
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	var panel := RunScreen.make_panel(PANEL_PAD)
	panel.custom_minimum_size.x = PANEL_WIDTH
	column.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", 18)
	panel.add_child(inside)
	if progress.left_mid_fight:
		RunScreen.add_line(inside, "上次打到一半就關掉遊戲，算放棄這一趟", 22, RunScreen.INK_SUB)
	inside.add_child(_make_acts())
	inside.add_child(_make_road())
	inside.add_child(_make_numbers())
	inside.add_child(_make_cards())
	if not progress.notice.is_empty():
		var notice := RunScreen.add_line(inside, progress.notice, 20, KitColors.shade(T.RED))
		notice.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	column.add_child(row)
	home_button = Kit.button("回主畫面", T.WHITE, HOME_SIZE, 30)
	home_button.size_flags_vertical = SIZE_SHRINK_CENTER
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	again_button = Kit.button("再來一趟", T.GREEN, AGAIN_SIZE, 46)
	again_button.pressed.connect(func() -> void: again_requested.emit())
	row.add_child(again_button)


## 倒下的那一站。存檔只記得走過的站，那一站要打的只有一個時才知道名字。
func _fell_at() -> String:
	return "%s第 %d 站" % [RunData.ACT_NAMES[progress.act()], progress.step_in_act()]


## 三大關排一排：走完的是綠的，倒下的那一關是紅的，通關的最後一關是黃的，沒走到的是深色。
func _make_acts() -> Control:
	var row := HBoxContainer.new()
	row.name = "Acts"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", RunScreen.GAP)
	for act in RunData.ACTS:
		var tone := T.DARK
		if act < progress.act() or progress.won:
			tone = T.GREEN
		elif act == progress.act():
			tone = T.RED
		row.add_child(Kit.plate(RunData.ACT_NAMES[act], tone, 20))
	return row


func _fights_at(step: int) -> Array[Dictionary]:
	return progress.lineup(step).filter(RunData.is_fight)


## 結束時那一大關的每一步排一排：走過的是綠的、打勾，倒下的是紅的、打叉，沒走到的是灰的、寫第幾站。
func _make_road() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
	var first := progress.act() * RunData.STEPS_PER_ACT + 1
	for step in range(first, first + RunData.STEPS_PER_ACT):
		var passed := step <= progress.path.size()
		var fell := step == progress.path.size() + 1
		if step > first:
			var road := Control.new()
			road.mouse_filter = MOUSE_FILTER_IGNORE
			road.custom_minimum_size.x = ROAD_WIDTH
			road.draw.connect(_draw_road.bind(road, passed or fell))
			row.add_child(road)
		row.add_child(_make_stop(step, passed, fell))
	return row


func _make_stop(step: int, passed: bool, fell: bool) -> Control:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size.x = STOP_WIDTH
	box.add_theme_constant_override(&"separation", 4)
	var fights := _fights_at(step)
	var known := passed or fights.size() == 1
	var words := "第 %d 站" % RunData.step_at(step)
	var entry := {}
	if known:
		entry = RunData.station(progress.path[step - 1]) if passed else fights[0]
	var icon := RunTile.create(RunTile.Show.STATION, entry["id"] if known else &"", Vector2.ONE * STATION_SIDE)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	icon.unknown = not known
	icon.tone = T.GRAY
	if passed:
		icon.tone = T.GREEN
		icon.mark = RunTile.Mark.DONE
	elif fell:
		icon.tone = T.RED
		icon.mark = RunTile.Mark.FELL
	else:
		icon.modulate = Color(1.0, 1.0, 1.0, 0.55)
	box.add_child(icon)
	if known and (passed or fell):
		words = entry["name"]
	box.add_child(RunScreen.ink_label(words, 18, KitColors.OUTLINE if passed or fell else RunScreen.INK_SUB))
	return box


func _draw_road(road: Control, walked: bool) -> void:
	var y := STATION_SIDE * 0.5
	var color := KitColors.OUTLINE if walked else ROAD_LATER
	for i in 3:
		var from := Vector2(road.size.x * (i + 0.2) / 3.0, y)
		var to := from + Vector2(road.size.x * 0.6 / 3.0, 0.0)
		road.draw_line(from, to, color, 6.0, true)
		for end: Vector2 in [from, to]:
			road.draw_circle(end, 3.0, color, true, -1.0, true)


func _make_numbers() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 56)
	row.add_child(_make_number(RunTile.drawn(&"swords", NUMBER_SIDE), "打倒 %d 個人" % progress.takedowns, ""))
	row.add_child(_make_number(RunScreen.picture(RunTile.HELMET, Vector2.ONE * NUMBER_SIDE), "拿到 %d 個頭盔" % progress.helmets, "手上有 %d 個" % progress.helmets_total))
	return row


func _make_number(icon: Control, text: String, small: String) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP)
	row.add_child(icon)
	row.add_child(RunScreen.ink_label(text, 32))
	if not small.is_empty():
		row.add_child(RunScreen.ink_label(small, 22, RunScreen.INK_SUB))
	return row


## 這一趟的牌與帶的強化：跟路線圖「手上的牌」同一種排法，牌多了會自己縮小，不會長到面板外面。
func _make_cards() -> Control:
	var row := RunTile.hand(progress.perks, PANEL_WIDTH - (PANEL_PAD.x + Kit.BIG_BORDER) * 2.0, "這一趟還沒拿到牌", progress.boons, true, "")
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.y = RunTile.HAND_CHIP_SIZE.y
	return row
