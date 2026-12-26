class_name RunResult
extends Control
## 一趟結束：走到哪一站、打倒幾個人、拿到幾個頭盔、手上的牌，最大顆是「再來一趟」。

signal again_requested
signal home_requested

const PANEL_WIDTH := 920.0
const STATION_SIDE := 92.0
const ROAD_WIDTH := 56.0

var progress: RunProgress
var again_button: TouchButton
var home_button: TouchButton


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	var title := LeagueStyle.banner("你打進羅馬了！" if progress.won else "倒在%s" % _fell_at())
	title.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(title)
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = PANEL_WIDTH
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(32.0))
	column.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	panel.add_child(inside)
	inside.add_child(_make_road())
	inside.add_child(_make_numbers())
	inside.add_child(_make_cards())
	if not progress.notice.is_empty():
		var notice := RunScreen.add_line(inside, progress.notice, 20, LeagueStyle.GOLD)
		notice.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	home_button = LeagueStyle.button("回主畫面", false, Vector2(240.0, 88.0), 30)
	home_button.size_flags_vertical = SIZE_SHRINK_CENTER
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	again_button = LeagueStyle.button("再來一趟", true, Vector2(420.0, 108.0), 50)
	again_button.pressed.connect(func() -> void: again_requested.emit())
	row.add_child(again_button)


## 倒下的那一站。存檔只記得走過的站，那一站要打的只有一個時才知道名字。
func _fell_at() -> String:
	var fights := _fights_at(progress.step())
	return "第 %d 站" % progress.step() + ("　" + fights[0]["name"] if fights.size() == 1 else "")


static func _fights_at(step: int) -> Array[Dictionary]:
	return RunData.choices(step).filter(RunData.is_fight)


## 四站排一排：走過的亮著，倒下的打叉，沒走到的寫第幾站。
func _make_road() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	for step in range(1, RunData.STEPS + 1):
		var passed := step <= progress.path.size()
		var fell := step == progress.path.size() + 1
		if step > 1:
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
	box.custom_minimum_size.x = 108.0
	box.add_theme_constant_override(&"separation", 2)
	var fights := _fights_at(step)
	var known := passed or fights.size() == 1
	var words := "第 %d 站" % step
	var spot := Control.new()
	spot.mouse_filter = MOUSE_FILTER_IGNORE
	spot.custom_minimum_size = Vector2.ONE * STATION_SIDE
	box.add_child(spot)
	if known:
		var entry := RunData.station(progress.path[step - 1]) if passed else fights[0]
		var icon := RunTile.create(RunTile.Show.STATION, entry["id"], Vector2.ZERO)
		spot.add_child(icon)
		icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		icon.modulate = Color.WHITE if passed or fell else Color(0.5, 0.48, 0.5, 0.55)
		if passed or fell:
			words = entry["name"]
	var mark := Control.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	spot.add_child(mark)
	mark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mark.draw.connect(_draw_mark.bind(mark, passed, fell, known))
	var label := LeagueStyle.label(words, 22, LeagueStyle.CREAM if passed or fell else LeagueStyle.SUB)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box


func _draw_mark(mark: Control, passed: bool, fell: bool, known: bool) -> void:
	var center := mark.size * 0.5
	if not known:
		mark.draw_arc(center, STATION_SIDE * 0.36, 0.0, TAU, 40, LeagueStyle.SUB, 4.0, true)
	if passed:
		var at := Vector2(mark.size.x - 16.0, mark.size.y - 16.0)
		mark.draw_circle(at, 16.0, LeagueStyle.CREAM, true, -1.0, true)
		mark.draw_circle(at, 13.0, EliteBadge.TICK_COLOR, true, -1.0, true)
		mark.draw_polyline(PackedVector2Array([at + Vector2(-6, 0), at + Vector2(-2, 5), at + Vector2(7, -5)]), Color.WHITE, 4.0, true)
	elif fell:
		var at := Vector2(mark.size.x - 14.0, mark.size.y - 16.0) if known else center
		mark.draw_circle(at, 21.0, LeagueStyle.CREAM, true, -1.0, true)
		mark.draw_circle(at, 18.0, LeagueStyle.RED, true, -1.0, true)
		for way: Vector2 in [Vector2(8, 8), Vector2(8, -8)]:
			mark.draw_line(at - way, at + way, Color.WHITE, 5.0, true)


func _draw_road(road: Control, walked: bool) -> void:
	var y := STATION_SIDE * 0.5
	for i in 4:
		var from := Vector2(road.size.x * (i + 0.15) / 4.0, y)
		road.draw_line(from, from + Vector2(road.size.x * 0.16, 0.0), LeagueStyle.GOLD if walked else Color(LeagueStyle.SUB, 0.4), 5.0, true)


func _make_numbers() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 64)
	row.add_child(_make_number(preload("res://assets/ui/icon_kill.png"), "打倒 %d 個人" % progress.takedowns, ""))
	row.add_child(_make_number(LeagueStyle.texture("helmet_loot"), "拿到 %d 個頭盔" % progress.helmets, "總共 %d 個" % progress.helmets_total))
	return row


func _make_number(icon: Texture2D, text: String, small: String) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	row.add_child(LeagueStyle.picture(icon, Vector2.ONE * 60.0))
	var words := LeagueStyle.label(text, 32, LeagueStyle.GOLD, true)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	if not small.is_empty():
		var sub := LeagueStyle.label(small, 22, LeagueStyle.SUB)
		sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(sub)
	return row


func _make_cards() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.custom_minimum_size.y = 76.0
	row.add_theme_constant_override(&"separation", 36)
	if progress.perks.is_empty():
		var none := LeagueStyle.label("這一趟還沒拿到牌", 24, LeagueStyle.SUB)
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(none)
	for id in progress.perks:
		row.add_child(RunTile.named_perk(id, 76.0, 26))
	return row
