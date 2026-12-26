class_name RunMap
extends Control
## 路線圖：上面一排是血、頭盔、手上的牌；左邊一張地圖，四站由左到右一屏看完；右邊寫點到的那一站，下面一顆「進場」。
## 能去的站會動，走過的路留腳印，其他變暗。還去不了的站也點得開來看，只是不能進場。

signal station_chosen(id: StringName)
signal home_requested

const TOP_HEIGHT := 72.0
const SIDE_WIDTH := 404.0
const ENTER_HEIGHT := 92.0
const NODE_SIDE := 112.0
const BOSS_SIDE := 176.0
const PORTRAIT_SIDE := 72.0
const REWARD_SIDE := 36.0
const ROME_SIZE := Vector2(152.0, 94.0)
## 每一站在地圖上的橫向位置，跟同一站有兩條路時上下各在哪（都是比例）。
const COLUMNS: Array[float] = [0.19, 0.43, 0.665, 0.88]
const ROWS: Array[float] = [0.25, 0.74]
const MIDDLE := 0.5
const START_AT := Vector2(0.02, 0.5)
const FADED := Color(1.0, 1.0, 1.0, 0.42)
const SKIPPED := Color(1.0, 1.0, 1.0, 0.2)
const PULSE_SPEED := 4.0
const PULSE_SIZE := 0.055

var progress: RunProgress
## 站的 id → 按鈕；只有現在能去的。
var buttons: Dictionary[StringName, TouchButton] = {}
## 站的 id → 按鈕；現在去不了、只能點開來看的。
var peeks: Dictionary[StringName, TouchButton] = {}
var home_button: TouchButton
var enter_button: TouchButton
## 右邊現在寫的是哪一站；空的是還沒點。
var selected := &""

var _sheet: Control
var _rome: TextureRect
var _side: VBoxContainer
var _icons: Dictionary[StringName, RunTile] = {}
var _names: Dictionary[StringName, Label] = {}
var _clock := 0.0


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	add_child(column)
	RunScreen.keep_safe(self, column)
	column.add_child(_make_top())
	var halves := HBoxContainer.new()
	halves.mouse_filter = MOUSE_FILTER_IGNORE
	halves.size_flags_vertical = SIZE_EXPAND_FILL
	halves.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(halves)
	halves.add_child(_make_sheet())
	halves.add_child(_make_side())
	# 只有一條路就直接幫他點好。
	var open := progress.choices()
	select(open[0]["id"] if open.size() == 1 else &"")


func _process(delta: float) -> void:
	_clock += delta
	for id in buttons:
		_icons[id].scale = Vector2.ONE * (1.0 + sin(_clock * PULSE_SPEED) * PULSE_SIZE)
	_sheet.queue_redraw()


## 右邊換成這一站；空的就請他選。
func select(id: StringName) -> void:
	selected = id
	var can_go := id in buttons
	RunScreen.set_ready_look(enter_button, can_go)
	enter_button.text = "進場"
	if can_go and progress.state == RunProgress.State.FIGHT:
		enter_button.text = "重打這場"
	elif can_go and not RunData.is_fight(RunData.station(id)):
		enter_button.text = "休息"
	for child in _side.get_children():
		_side.remove_child(child)
		child.queue_free()
	if id == &"":
		_fill_prompt()
	else:
		_fill_station(RunData.station(id))
	_sheet.queue_redraw()


# ---------- 上面一排 ----------

func _make_top() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	home_button = LeagueStyle.button("回主畫面", false, Vector2(168.0, TOP_HEIGHT), 26)
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	var slab := PanelContainer.new()
	slab.mouse_filter = MOUSE_FILTER_IGNORE
	slab.size_flags_horizontal = SIZE_EXPAND_FILL
	slab.custom_minimum_size.y = TOP_HEIGHT
	var style := UiStyle.slab()
	style.content_margin_left = 24.0
	style.content_margin_right = 28.0
	slab.add_theme_stylebox_override(&"panel", style)
	row.add_child(slab)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	slab.add_child(inside)
	var bar := RunHpBar.create(progress.hp, progress.max_hp(), Vector2(250.0, 40.0), 24)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	inside.add_child(bar)
	inside.add_child(RunScreen.helmet_count(progress.helmets, 48.0, 30))
	var cards := HBoxContainer.new()
	cards.mouse_filter = MOUSE_FILTER_IGNORE
	cards.size_flags_horizontal = SIZE_EXPAND_FILL
	cards.alignment = BoxContainer.ALIGNMENT_END
	cards.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	inside.add_child(cards)
	if progress.perks.is_empty():
		cards.add_child(_middle(LeagueStyle.label("還沒有牌，打贏就能選一張", 22, LeagueStyle.SUB)))
	for id in progress.perks:
		cards.add_child(RunTile.named_perk(id, 52.0, 20))
	return row


# ---------- 左邊：地圖 ----------

func _make_sheet() -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.stone(false, 30.0))
	_sheet = Control.new()
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(_sheet)
	_sheet.add_child(LeagueStyle.label("打進羅馬", 34, LeagueStyle.INK, true))
	# 右上角是要去的地方。
	_rome = LeagueStyle.picture(LeagueStyle.texture("venue_rome"), ROME_SIZE)
	_sheet.add_child(_rome)
	var open := progress.choices()
	for entry in RunData.STATIONS:
		_add_station(entry, open.any(func(other: Dictionary) -> bool: return other["id"] == entry["id"]))
	if not progress.notice.is_empty():
		var notice := LeagueStyle.label(progress.notice, 20, LeagueStyle.RED)
		notice.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		notice.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_sheet.add_child(notice)
		notice.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
		notice.grow_vertical = GROW_DIRECTION_BEGIN
	_sheet.draw.connect(_draw_sheet)
	_sheet.resized.connect(_place_stations)
	return panel


func _add_station(entry: Dictionary, can_go: bool) -> void:
	var id: StringName = entry["id"]
	var side := _side_of(entry)
	var button := TouchButton.create("", TouchButton.Look.BARE, Vector2.ONE * side, 20)
	button.name = "Station_%s" % id
	button.pressed.connect(select.bind(id))
	_sheet.add_child(button)
	(buttons if can_go else peeks)[id] = button
	var icon := RunTile.create(RunTile.Show.STATION, id, Vector2.ONE * side)
	button.add_child(icon)
	icon.size = Vector2.ONE * side
	icon.pivot_offset = icon.size * 0.5
	_icons[id] = icon
	var words := LeagueStyle.label(entry["name"], 30 if side == BOSS_SIDE else 26, LeagueStyle.INK, true)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet.add_child(words)
	_names[id] = words
	var passed: bool = entry["step"] <= progress.path.size()
	var tint := Color.WHITE
	if passed and not id in progress.path:
		tint = SKIPPED
	elif not passed and not can_go:
		tint = FADED
	icon.modulate = tint
	words.modulate = tint


func _place_stations() -> void:
	_rome.size = ROME_SIZE
	_rome.position = Vector2(_sheet.size.x - ROME_SIZE.x, 0.0)
	for entry in RunData.STATIONS:
		var id: StringName = entry["id"]
		var side := _side_of(entry)
		var button: TouchButton = buttons[id] if id in buttons else peeks[id]
		button.size = Vector2.ONE * side
		button.position = _center_of(entry) - button.size * 0.5
		var words := _names[id]
		words.size = Vector2(side + 40.0, 36.0)
		words.position = _center_of(entry) + Vector2(-words.size.x * 0.5, side * 0.5 + 14.0)


static func _side_of(entry: Dictionary) -> float:
	return BOSS_SIDE if entry["kind"] == RunData.StationKind.BOSS else NODE_SIDE


func _center_of(entry: Dictionary) -> Vector2:
	var step: int = entry["step"]
	var row := RunData.choices(step).find(entry)
	var y := MIDDLE if RunData.choices(step).size() == 1 else ROWS[row]
	return Vector2(COLUMNS[step - 1], y) * _sheet.size


## 路：走過的是腳印，現在能走的是深色虛線，其他淡淡的。點到的站外面一圈。
func _draw_sheet() -> void:
	var start := START_AT * _sheet.size
	_sheet.draw_circle(start, 9.0, LeagueStyle.INK, true, -1.0, true)
	_sheet.draw_circle(start, 4.5, LeagueStyle.CREAM, true, -1.0, true)
	for entry in RunData.STATIONS:
		var step: int = entry["step"]
		if step == 1:
			_draw_road(start, 14.0, entry, true)
			continue
		for before in RunData.choices(step - 1):
			var on_way: bool = progress.path.size() < step - 1 or progress.path[step - 2] == before["id"]
			_draw_road(_center_of(before), _side_of(before) * 0.5, entry, on_way, before)
	if selected != &"":
		var entry := RunData.station(selected)
		var radius := _side_of(entry) * 0.5 + 8.0
		_sheet.draw_arc(_center_of(entry), radius, 0.0, TAU, 64, LeagueStyle.INK, 8.0, true)
		_sheet.draw_arc(_center_of(entry), radius, 0.0, TAU, 64, Color("e9ae3e"), 4.0, true)


func _draw_road(from: Vector2, from_radius: float, entry: Dictionary, on_way: bool, before := {}) -> void:
	var id: StringName = entry["id"]
	var to := _center_of(entry)
	var way := (to - from).normalized()
	from += way * (from_radius + 12.0)
	to -= way * (_side_of(entry) * 0.5 + 14.0)
	var length := from.distance_to(to)
	var walked: bool = id in progress.path and (before.is_empty() or before["id"] in progress.path)
	if walked:
		var steps := maxi(int(length / 19.0), 2)
		for i in steps:
			var at := from.lerp(to, (i + 0.5) / steps) + way.orthogonal() * (6.5 if i % 2 == 0 else -6.5)
			_draw_foot(at, way.angle())
		return
	var next := on_way and id in buttons
	var color := Color(LeagueStyle.RED if next else LeagueStyle.INK, 1.0 if next else (0.42 if on_way and entry["step"] > progress.path.size() else 0.13))
	var count := maxi(int(length / 17.0), 1)
	for i in count:
		_sheet.draw_line(from.lerp(to, (i + 0.2) / count), from.lerp(to, (i + 0.75) / count), color, 5.0 if next else 3.5, true)


func _draw_foot(at: Vector2, turn: float) -> void:
	var color := Color(LeagueStyle.INK, 0.8)
	_sheet.draw_set_transform(at, turn, Vector2(1.0, 0.62))
	_sheet.draw_circle(Vector2(3.0, 0.0), 5.6, color, true, -1.0, true)
	_sheet.draw_circle(Vector2(-6.0, 0.0), 4.2, color, true, -1.0, true)
	_sheet.draw_set_transform(Vector2.ZERO)


# ---------- 右邊：點到的那一站 ----------

func _make_side() -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = SIDE_WIDTH
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(30.0))
	column.add_child(panel)
	_side = VBoxContainer.new()
	_side.mouse_filter = MOUSE_FILTER_IGNORE
	_side.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	panel.add_child(_side)
	enter_button = LeagueStyle.button("進場", true, Vector2(0.0, ENTER_HEIGHT), 44)
	enter_button.pressed.connect(func() -> void:
		if selected in buttons:
			station_chosen.emit(selected)
	)
	column.add_child(enter_button)
	return column


func _fill_prompt() -> void:
	_side.alignment = BoxContainer.ALIGNMENT_CENTER
	_add_words("要走哪一條？", 36, LeagueStyle.GOLD, true)
	_add_words("點會動的那兩站，看看裡面有誰", 24, LeagueStyle.CREAM)


func _fill_station(entry: Dictionary) -> void:
	_side.alignment = BoxContainer.ALIGNMENT_BEGIN
	var state := "第 %d 站" % entry["step"]
	if entry["id"] in progress.path:
		state += "　走過了"
	elif not entry["id"] in buttons:
		state += "　沒走這條" if entry["step"] <= progress.path.size() else "　還沒走到"
	elif progress.state == RunProgress.State.FIGHT:
		state += "　上次打到一半"
	var head := VBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", 0)
	_side.add_child(head)
	head.add_child(LeagueStyle.label(state, 20, LeagueStyle.SUB))
	head.add_child(LeagueStyle.label(entry["name"], 38, LeagueStyle.GOLD, true))
	if not RunData.is_fight(entry):
		_fill_rest(entry)
		return
	var people := "連你 %d 個人，各打各的" % entry["fighters"]
	if entry["allied"]:
		people = "你一個打 %d 個" % (entry["fighters"] - 1)
	_side.add_child(LeagueStyle.label(people, 24, LeagueStyle.CREAM))
	_side.add_child(_make_foes(entry["kinds"]))
	_add_words(entry["line"], 24, LeagueStyle.CREAM)
	_side.add_child(_rule())
	if entry["kind"] == RunData.StationKind.BOSS:
		_add_reward(LeagueStyle.picture(LeagueStyle.texture("win_on"), Vector2.ONE * REWARD_SIDE), "打贏就走完這一趟")
		_add_reward(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * REWARD_SIDE), "打倒%s拿 %d 個頭盔" % [entry["name"], RunData.LOOT_BOSS])
		return
	_add_reward(RunTile.create(RunTile.Show.CARDS, &"", Vector2.ONE * REWARD_SIDE), "選一張牌，保證有稀有" if entry["rare"] else "三張牌選一張")
	var row := _add_reward(LeagueStyle.picture(preload("res://assets/ui/icon_heart.png"), Vector2.ONE * REWARD_SIDE), "補 %d 滴血" % roundi(progress.max_hp() * RunData.WIN_HEAL))
	if entry["helmets"] > 0:
		row.add_child(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * REWARD_SIDE))
		row.add_child(_middle(LeagueStyle.label("%d 個頭盔" % entry["helmets"], 24, LeagueStyle.GOLD)))


func _fill_rest(entry: Dictionary) -> void:
	_add_words(entry["line"], 24, LeagueStyle.CREAM)
	if not entry["id"] in buttons:
		return
	var gain := mini(roundi(progress.max_hp() * RunData.REST_HEAL), progress.max_hp() - progress.hp)
	_side.add_child(_rule())
	for row: Array in [["現在", progress.hp, progress.hp], ["休息後", progress.hp + gain, progress.hp]]:
		_side.add_child(LeagueStyle.label(row[0], 22, LeagueStyle.SUB))
		_side.add_child(RunHpBar.create(row[1], progress.max_hp(), Vector2(0.0, 42.0), 24, row[2]))
	_add_words("補 %d 滴血" % gain if gain > 0 else "血是滿的，不用補", 26, LeagueStyle.GOLD)


## 對手的頭像排一排，同一種寫 ×幾。
func _make_foes(kinds: Array) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	var shown: Array[StringName] = []
	for id: StringName in kinds:
		if id in shown:
			continue
		shown.append(id)
		var box := VBoxContainer.new()
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 2)
		row.add_child(box)
		box.add_child(_make_face(id))
		var count := kinds.count(id)
		var words := LeagueStyle.label(_foe_name(id) + (" ×%d" % count if count > 1 else ""), 20, LeagueStyle.CREAM)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.custom_minimum_size.x = 84.0
		box.add_child(words)
	return row


## 頭像：頭目的圖沒有底，墊一塊圓的，跟其他人排在一起才一致。
static func _make_face(id: StringName) -> Control:
	var face := LeagueStyle.picture(_foe_icon(id), Vector2.ONE * PORTRAIT_SIDE)
	if FoeLook.icon(id) != null or EliteData.icon(id) == null:
		return face
	var plate := PanelContainer.new()
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = SIZE_SHRINK_CENTER
	var style := UiStyle.flat(Color("8a3a2a"), int(PORTRAIT_SIDE * 0.5))
	style.border_color = LeagueStyle.INK
	style.set_border_width_all(3)
	style.set_content_margin_all(6.0)
	plate.add_theme_stylebox_override(&"panel", style)
	face.custom_minimum_size = Vector2.ONE * (PORTRAIT_SIDE - 12.0)
	plate.add_child(face)
	return plate


## 造型那邊的頭像，沒有就找頭目的，再沒有用頭盔圖。
static func _foe_icon(id: StringName) -> Texture2D:
	var icon := FoeLook.icon(id)
	if icon != null:
		return icon
	return EliteBadge.texture_for(id) if EliteData.icon(id) != null else LeagueStyle.texture("icon_helmet")


static func _foe_name(id: StringName) -> String:
	var kind := RunData.kind(id)
	return kind["name"] if not kind.is_empty() else FoeLook.display_name(id)


func _add_reward(icon: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	row.add_child(icon)
	row.add_child(_middle(LeagueStyle.label(text, 24, LeagueStyle.GOLD)))
	_side.add_child(row)
	return row


func _add_words(text: String, font_size: int, color: Color, title := false) -> void:
	var words := LeagueStyle.label(text, font_size, color, title)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if selected == &"":
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_side.add_child(words)


## 一條銅線，上面是對手，下面是贏了拿什麼。
func _rule() -> Control:
	var line := ColorRect.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.color = Color(LeagueStyle.GOLD, 0.45)
	line.custom_minimum_size.y = 2.0
	return line


static func _middle(words: Label) -> Label:
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return words
