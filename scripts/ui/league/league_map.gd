class_name LeagueMap
extends Control
## 聯賽畫面：左邊由下到上四個場地（現在在哪、贏了幾場、有哪些菁英），右邊是手上的裝備、卡片、還要贏幾場，和「開打」。
## 「從頭開始」會清掉進度，要再按一次確認。

signal fight_requested
signal home_requested
signal restart_requested

const TOP_HEIGHT := LeagueStyle.BUTTON_HEIGHT
const FIGHT_HEIGHT := 92.0
const PICTURE_SIZE := Vector2(112.0, 69.0)
## 左邊比右邊寬：羅馬那一排要放得下三個菁英。
const VENUES_STRETCH := 1.28
const GEAR_SIDE := 84.0
const CARD_SIDE := 40.0
const LOCKED_TINT := Color(0.55, 0.5, 0.47)

var home_button: TouchButton
var restart_button: TouchButton
var fight_button: TouchButton
## 場地 id → 那一排。
var venue_rows: Dictionary[String, PanelContainer] = {}
## 菁英 id → 頭像那一格。
var elite_badges: Dictionary[String, EliteBadge] = {}
var goal_label: Label
var notice_label: Label
var confirm: Control
var confirm_yes: TouchButton
var confirm_no: TouchButton
## 選單本體（確認時整個收起來）。
var board: Control

var _progress: LeagueProgress


func _init(progress: LeagueProgress) -> void:
	_progress = progress


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	board = Control.new()
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(board)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	board.add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	column.add_child(_make_top())
	var halves := HBoxContainer.new()
	halves.mouse_filter = MOUSE_FILTER_IGNORE
	halves.size_flags_vertical = SIZE_EXPAND_FILL
	halves.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(halves)
	halves.add_child(_make_venues())
	halves.add_child(_make_side())
	_build_confirm()
	SafeArea.changed.connect(_place)
	_place()


func _place() -> void:
	SafeArea.inset(board, LeagueStyle.MARGIN)


# ---------- 最上面一排 ----------

func _make_top() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	home_button = LeagueStyle.button("回主畫面", false, Vector2(168.0, TOP_HEIGHT), 26)
	home_button.name = "HomeButton"
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	notice_label = LeagueStyle.label(_progress.notice, 22, LeagueStyle.GOLD)
	notice_label.size_flags_horizontal = SIZE_EXPAND_FILL
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(notice_label)
	restart_button = LeagueStyle.button("從頭開始", false, Vector2(168.0, TOP_HEIGHT), 26)
	restart_button.name = "RestartButton"
	restart_button.pressed.connect(_ask_restart)
	row.add_child(restart_button)
	return row


# ---------- 左邊：四個場地 ----------

func _make_venues() -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = VENUES_STRETCH
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	# 由下往上打：最後一個場地在最上面。
	for i in range(LeagueData.VENUES.size() - 1, -1, -1):
		var row := _make_venue(i)
		column.add_child(row)
		venue_rows[LeagueData.VENUES[i]["id"]] = row
	return column


func _make_venue(index: int) -> PanelContainer:
	var venue := LeagueData.VENUES[index]
	var here := index == _progress.venue and not _progress.finished
	var passed := index < _progress.venue or _progress.finished
	var panel := PanelContainer.new()
	panel.name = "Venue_%s" % venue["id"]
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var frame := LeagueStyle.stone(true, 18.0) if here else LeagueStyle.board(18.0)
	# 右邊多留一點，菁英的名字才不會貼到銅邊。
	frame.content_margin_right = 26.0
	panel.add_theme_stylebox_override(&"panel", frame)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	panel.add_child(row)
	row.add_child(LeagueStyle.picture(LeagueStyle.texture("venue_" + venue["id"]), PICTURE_SIZE))
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	# 三行收緊一點，頭尾才不會壓到銅邊。
	words.add_theme_constant_override(&"separation", -2)
	row.add_child(words)
	words.add_child(LeagueStyle.label(venue["name"], 28, LeagueStyle.INK if here else LeagueStyle.CREAM, true))
	words.add_child(LeagueStyle.label(
		"%d 個人，先打倒 %d 個就贏" % [venue["fighters"], venue["kills"]], 20, LeagueStyle.INK_SUB if here else LeagueStyle.SUB
	))
	var won: int = venue["win_goal"] if passed else (_progress.wins if here else 0)
	var line := LeagueStyle.win_row(won, venue["win_goal"], 32.0)
	words.add_child(line)
	if here or passed:
		var state := LeagueStyle.label("你在這裡" if here else "打贏了", 22, LeagueStyle.RED if here else LeagueStyle.GOLD, true)
		state.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(state)
	else:
		panel.modulate = LOCKED_TINT
	row.add_child(_make_elites(venue, here))
	return panel


func _make_elites(venue: Dictionary, on_stone: bool) -> Control:
	var row := HBoxContainer.new()
	row.name = "Elites"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	for id: String in venue["elites"]:
		var badge := EliteBadge.new(id, id in _progress.beaten, LeagueStyle.INK if on_stone else LeagueStyle.CREAM)
		row.add_child(badge)
		elite_badges[id] = badge
	return row


# ---------- 右邊：裝備、卡片、開打 ----------

func _make_side() -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	var panel := PanelContainer.new()
	panel.name = "Kit"
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(30.0))
	column.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	panel.add_child(inside)
	inside.add_child(_make_gear())
	inside.add_child(LeagueStyle.label("你的卡片", 24, LeagueStyle.GOLD, true))
	inside.add_child(_make_cards())
	goal_label = LeagueStyle.label(_goal_text(), 26, LeagueStyle.CREAM, true)
	goal_label.name = "Goal"
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	goal_label.size_flags_vertical = SIZE_EXPAND_FILL
	inside.add_child(goal_label)
	fight_button = LeagueStyle.button("從頭開始" if _progress.finished else "開打", true, Vector2(0.0, FIGHT_HEIGHT), 44)
	fight_button.name = "FightButton"
	fight_button.pressed.connect(_ask_restart if _progress.finished else func() -> void: fight_requested.emit())
	column.add_child(fight_button)
	# 破關之後大按鈕就是從頭開始，右上角不用再放一顆。
	restart_button.visible = not _progress.finished
	return column


func _goal_text() -> String:
	if _progress.finished:
		return "你打贏了整個聯賽"
	if _progress.is_last_venue():
		return "最後一場，贏了就自由"
	return "再贏 %d 場，就能去%s" % [_progress.wins_left(), LeagueData.VENUES[_progress.venue + 1]["name"]]


func _make_gear() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	for i in LeagueData.SLOTS.size():
		var slot := LeagueData.SLOTS[i]
		var owned := i < _progress.gear.size()
		var entry := LeagueData.gear(_progress.gear[i]) if owned else {}
		var box := VBoxContainer.new()
		box.name = "Gear_%s" % slot
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.add_theme_constant_override(&"separation", 4)
		var icon := LeagueStyle.picture(
			LeagueStyle.gear_icon(entry) if owned else LeagueStyle.texture("icon_" + slot), Vector2.ONE * GEAR_SIDE
		)
		if not owned:
			icon.modulate = Color(0.35, 0.3, 0.28, 0.8)
		box.add_child(icon)
		var text: String = entry["name"] if owned else "還沒有%s" % LeagueData.SLOT_NAMES[slot]
		var words := LeagueStyle.label(text, 20, LeagueStyle.CREAM if owned else LeagueStyle.SUB)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(words)
		row.add_child(box)
	return row


## 同一張拿好幾次就寫「×幾」。
func _make_cards() -> Control:
	if _progress.cards.is_empty():
		return LeagueStyle.label("還沒有。贏一場就能選一張。", 20, LeagueStyle.SUB)
	var grid := GridContainer.new()
	grid.name = "Cards"
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", LeagueStyle.GAP)
	grid.add_theme_constant_override(&"v_separation", LeagueStyle.GAP_SMALL)
	for entry in LeagueData.CARDS:
		var count := _progress.cards.count(entry["id"])
		if count == 0:
			continue
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
		row.add_child(LeagueStyle.picture(LeagueStyle.card_icon(entry["id"]), Vector2.ONE * CARD_SIDE))
		row.add_child(LeagueStyle.label(entry["name"] if count == 1 else "%s ×%d" % [entry["name"], count], 19, LeagueStyle.CREAM))
		grid.add_child(row)
	return grid


# ---------- 從頭開始的確認 ----------

func _build_confirm() -> void:
	confirm = CenterContainer.new()
	confirm.name = "Confirm"
	confirm.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(confirm)
	confirm.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(48.0))
	confirm.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	panel.add_child(column)
	for words: Label in [
		LeagueStyle.label("真的要從頭開始嗎？", 38, LeagueStyle.CREAM, true),
		LeagueStyle.label("場地、卡片、裝備都會清掉，救不回來。", 24, LeagueStyle.GOLD),
	]:
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(words)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	confirm_yes = LeagueStyle.button("全部清掉", false, Vector2(240.0, 76.0), 30)
	confirm_yes.pressed.connect(func() -> void: restart_requested.emit())
	row.add_child(confirm_yes)
	confirm_no = LeagueStyle.button("先不要", true, Vector2(240.0, 76.0), 30)
	confirm_no.pressed.connect(func() -> void:
		confirm.hide()
		board.show()
	)
	row.add_child(confirm_no)
	confirm.hide()


func _ask_restart() -> void:
	board.hide()
	confirm.show()
