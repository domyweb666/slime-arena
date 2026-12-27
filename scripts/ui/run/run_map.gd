class_name RunMap
extends Control
## 路線圖：最上面一排是「回主畫面」、標題、血與頭盔；左邊是整趟八站，下面一列手上的牌；
## 右邊一塊面板寫點到的那一站（對手、規則、贏了拿什麼），下面一顆「進場」。
##
## 八站分上下兩排，都是由左到右：上排前半（第 1～4 站，到瘋牛），下排後半（第 5～8 站）。
## 同一站有兩條路就並排放在同一個槽裡（二選一）。每個場地墊一塊自己顏色的底、左上一張場地名的小標，換場地一眼看得到。
## 能去的站是黃的、會動；走過的是綠的、打勾，路變成實線；沒走的那條變暗。還去不了的站也點得開來看，只是不能進場。
## 每一趟抽的站（第 5～7 站要打的那條、怪事是哪一件）走到那一站才看得到裡面是什麼，之前只畫交叉的劍加問號。
## 站的內容問 progress.lineup()；樣子是新介面（Kit，2026-12-27 B 粗描邊卡通），圖示都是色塊畫的（RunIcons）。

signal station_chosen(id: StringName)
signal home_requested

enum Road { WALKED, OPEN, LATER }

const T := KitColors.Tone
const Icons := preload("res://scripts/ui/run/run_icons.gd")
const TOP_HEIGHT := 84.0
const HOME_SIZE := Vector2(176.0, 70.0)
const HP_SIZE := Vector2(224.0, 38.0)
const SIDE_WIDTH := 404.0
const ENTER_HEIGHT := 92.0
## 站的圓牌多大（點得到的範圍會補到 TouchButton.MIN_TOUCH_SIZE）；頭目的大一級，排不下會縮到 BOSS_MIN。
const NODE_SIDE := 84.0
const BOSS_SIDE := 104.0
const BOSS_MIN := 88.0
## 頭目的頭跟角會超出圓牌上緣多少（邊長的幾倍）。
const BOSS_HEAD := 0.19
## 一排幾站。
const BAND_STEPS := 4
## 兩排中間隔多遠；場地小標比底高出多少、壓進底裡多少；底的下緣留多少。
const BAND_GAP := 12.0
const TAG_OVER := 14.0
const TAG_INSIDE := 26.0
const BAND_BOTTOM := 8.0
## 左邊留給起點與轉下來那條路的寬度、起點的圓心在哪、右邊留多少。
const LEAD := 36.0
const LEAD_X := 14.0
const RIGHT_PAD := 12.0
## 同一站兩條路的圓牌隔多遠、槽比圓牌大多少；場地的底比裡面的站大多少；站跟站中間那段路最短、最長。
const PAIR_GAP := 10.0
const SLOT_PAD := 5.0
const TRAY_PAD := 10.0
const ROAD_MIN := 30.0
const ROAD_MAX := 90.0
const ROAD_END := 7.0
const NAME_FONT_SIZE := 18
const NAME_GAP := 6.0
const TAG_FONT_SIZE := 18
const NOTICE_HEIGHT := 30.0
## 右邊面板：頭像、頭像那一格多寬、名字多大；對手超過 FOES_ROOMY 種就用小一級的。
const PORTRAIT_SIDE := 64.0
const PORTRAIT_EDGE := 3.0
const FOE_WIDTH := 78.0
const FOE_FONT_SIZE := 18
const FOES_ROOMY := 4
const SMALL_PORTRAIT_SIDE := 52.0
const SMALL_FOE_WIDTH := 56.0
const SMALL_FOE_FONT_SIZE := 16
const REWARD_SIDE := 36.0
const PRICE_SIDE := 28.0
## 最下面手上的牌那一列多高。
const HAND_HEIGHT := RunTile.HAND_CHIP_SIZE.y
const SKIPPED := Color(1.0, 1.0, 1.0, 0.4)
const PULSE_SPEED := 4.0
const PULSE_SIZE := 0.055
## 路：線多粗、深色描邊多粗、虛線一節大約多長；還沒走到的路的顏色。
const ROAD_WIDTH := 6.0
const ROAD_EDGE := 3.6
const DASH_LENGTH := 22.0
const ROAD_LATER := Color("8f7fc4")
## 場地的底：描邊、底色（照場地）、小標的底色與字是不是深色；兩條路的槽。
const TRAY_EDGE := Color(KitColors.OUTLINE, 0.85)
const TRAY_BORDER := 4.0
const TRAY_RADIUS := 22.0
const TRAY_FILL: Dictionary[StringName, Color] = {
	&"sand": Color("86703d"), &"wood": Color("6f4a31"), &"stone": Color("596178"), &"rome": Color("8a3340"),
}
const TAG_FILL: Dictionary[StringName, Color] = {
	&"sand": Color("e6d9b8"), &"wood": Color("c98a4e"), &"stone": Color("d6d9ea"), &"rome": Color("ff4a3d"),
}
const TAG_DARK_INK: Array[StringName] = [&"sand", &"stone"]
const SLOT_FILL := Color(KitColors.OUTLINE, 0.42)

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
var _side: VBoxContainer
var _icons: Dictionary[StringName, RunTile] = {}
var _names: Dictionary[StringName, Label] = {}
## 場地的小標，一段一張：{"label", "venue", "from", "to"}（from、to 是第幾站）。
var _tags: Array[Dictionary] = []
var _notice: Label
var _hand: Control
var _hand_width := -1.0
var _clock := 0.0
## 以下是 _place_stations 算好、畫的時候用的：每一站的圓心與邊長、每一站那一組占的框、每一排路的高度、頭目圓牌現在多大。
var _centers: Dictionary[StringName, Vector2] = {}
var _sides: Dictionary[StringName, float] = {}
var _groups: Dictionary[int, Rect2] = {}
var _trays: Array[Dictionary] = []
var _road_y: Array[float] = []
var _band_bottom: Array[float] = []


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", RunScreen.GAP)
	add_child(column)
	RunScreen.keep_safe(self, column)
	column.add_child(_make_top())
	var halves := HBoxContainer.new()
	halves.mouse_filter = MOUSE_FILTER_IGNORE
	halves.size_flags_vertical = SIZE_EXPAND_FILL
	halves.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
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


## 右邊換成這一站；空的就請他選。
func select(id: StringName) -> void:
	selected = id
	var can_go := id in buttons
	enter_button.disabled = not can_go
	enter_button.text = "進場"
	if can_go:
		match RunData.station(id)["kind"]:
			RunData.StationKind.REST:
				enter_button.text = "休息"
			RunData.StationKind.SHOP, RunData.StationKind.EVENT:
				enter_button.text = "進去"
	for other in _icons:
		_icons[other].selected = other == id
		# 點到的那一站外面那圈亮邊要蓋在旁邊那一站上面。
		(_icons[other].get_parent() as Control).z_index = 1 if other == id else 0
	for child in _side.get_children():
		_side.remove_child(child)
		child.queue_free()
	if id == &"":
		_fill_prompt()
	else:
		_fill_station(RunData.station(id))


# ---------- 上面一排 ----------

func _make_top() -> Control:
	var top := Control.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.custom_minimum_size.y = TOP_HEIGHT
	home_button = Kit.button("回主畫面", T.WHITE, HOME_SIZE, 26)
	home_button.size_flags_vertical = SIZE_SHRINK_CENTER
	home_button.pressed.connect(func() -> void: home_requested.emit())
	_top_row(top, BoxContainer.ALIGNMENT_BEGIN).add_child(home_button)
	var middle := CenterContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	middle.add_child(Kit.ribbon("打進羅馬"))
	var right := _top_row(top, BoxContainer.ALIGNMENT_END)
	var bar := RunHpBar.create(progress.hp, progress.max_hp(), HP_SIZE, 22)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	right.add_child(bar)
	right.add_child(RunScreen.helmet_count(progress.helmets, 46.0, 30))
	return top


## 鋪滿最上面那一排的一列，東西靠左或靠右。
func _top_row(top: Control, alignment: BoxContainer.AlignmentMode) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = alignment
	row.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	top.add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return row


# ---------- 左邊：地圖 ----------

func _make_sheet() -> Control:
	_sheet = Control.new()
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	_sheet.size_flags_horizontal = SIZE_EXPAND_FILL
	var open := progress.choices()
	for entry in _stations():
		_add_station(entry, open.any(func(other: Dictionary) -> bool: return other["id"] == entry["id"]))
	_add_tags()
	if not progress.notice.is_empty():
		_notice = RunScreen.notice_label(progress.notice)
		_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_notice.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_sheet.add_child(_notice)
	_sheet.draw.connect(_draw_sheet)
	_sheet.resized.connect(_place_stations)
	return _sheet


func _add_station(entry: Dictionary, can_go: bool) -> void:
	var id: StringName = entry["id"]
	var boss: bool = entry["kind"] == RunData.StationKind.BOSS
	var side := BOSS_SIDE if boss else NODE_SIDE
	var button := TouchButton.create("", TouchButton.Look.BARE, Vector2.ONE * side, 20)
	button.name = "Station_%s" % id
	button.pressed.connect(select.bind(id))
	_sheet.add_child(button)
	(buttons if can_go else peeks)[id] = button
	var icon := RunTile.create(RunTile.Show.STATION, id, Vector2.ONE * side)
	button.add_child(icon)
	_icons[id] = icon
	var walked: bool = id in progress.path
	var skipped: bool = entry["step"] <= progress.path.size() and not walked
	icon.tone = T.RED if boss else T.WHITE
	icon.beaten = boss and entry["kinds"][0] in progress.bosses_beaten
	if _is_hidden(entry) and RunData.is_fight(entry):
		icon.veiled = true
		icon.mark = RunTile.Mark.HIDDEN
	if walked:
		icon.tone = T.GREEN
		icon.mark = RunTile.Mark.DONE
	elif skipped:
		icon.tone = T.GRAY
	elif can_go and not boss:
		icon.tone = T.YELLOW
	var words := Kit.plate(_shown_name(entry), T.WHITE if can_go else T.DARK, NAME_FONT_SIZE)
	words.z_index = 2
	_sheet.add_child(words)
	_names[id] = words
	if skipped:
		icon.modulate = SKIPPED
		words.modulate = SKIPPED


## 場地的小標：每一排裡同一個場地連著的幾站算一段。
func _add_tags() -> void:
	for step in range(1, RunData.STEPS + 1):
		var venue: StringName = progress.lineup(step)[0]["venue"]
		var same_band := not _tags.is_empty() and _band_of(_tags[-1]["to"]) == _band_of(step)
		if same_band and _tags[-1]["venue"] == venue:
			_tags[-1]["to"] = step
			continue
		var dark := venue in TAG_DARK_INK
		var label := Kit.label(RunData.venue(venue)["name"], TAG_FONT_SIZE, KitColors.OUTLINE if dark else KitColors.WHITE, 0 if dark else -1)
		label.add_theme_stylebox_override(&"normal", Kit.flat_box(TAG_FILL[venue]))
		label.z_index = 2
		_sheet.add_child(label)
		_tags.append({"label": label, "venue": venue, "from": step, "to": step})


## 這一趟的每一站（八站，有岔路的那幾站兩筆）。
func _stations() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for step in range(1, RunData.STEPS + 1):
		all.append_array(progress.lineup(step))
	return all


## 第幾站在第幾排（0 上、1 下）。
static func _band_of(step: int) -> int:
	@warning_ignore("integer_division")
	return (step - 1) / BAND_STEPS


## 每一趟抽的站，還沒走到就先不說裡面是什麼：要打的那條有好幾種的、怪事。最後一站的頭目一開始就看得到。
func _is_hidden(entry: Dictionary) -> bool:
	var step: int = entry["step"]
	if step <= progress.step() or step == RunData.STEPS:
		return false
	return entry["kind"] == RunData.StationKind.EVENT or RunData.variants(step, entry["lane"]).size() > 1


## 圓牌下面、面板上寫的名字：還不知道是哪一場的寫「硬仗」或「對戰」。
func _shown_name(entry: Dictionary) -> String:
	if not _is_hidden(entry) or not RunData.is_fight(entry):
		return entry["name"]
	return "硬仗" if _all_variants(entry, "hard") else "對戰"


## 這一站可能抽到的每一種，某一欄是不是全部都是 true。
static func _all_variants(entry: Dictionary, field: String) -> bool:
	return RunData.variants(entry["step"], entry["lane"]).all(func(other: Dictionary) -> bool: return other.get(field, false))


## 排位置：兩排各自由左到右，站跟站中間的路一樣長；頭目的圓牌照剩下的高度放大或縮小。
func _place_stations() -> void:
	var top := 0.0
	if _notice != null:
		_notice.position = Vector2.ZERO
		_notice.size = Vector2(_sheet.size.x, NOTICE_HEIGHT)
		top = NOTICE_HEIGHT
	var bands := ceili(float(RunData.STEPS) / BAND_STEPS)
	var band_height := (_sheet.size.y - HAND_HEIGHT - RunScreen.GAP - top - BAND_GAP * (bands - 1)) / bands
	var plate_height := 0.0
	for id in _names:
		_names[id].reset_size()
		plate_height = maxf(plate_height, _names[id].size.y)
	var room := band_height - TAG_OVER - TAG_INSIDE - NAME_GAP - plate_height - BAND_BOTTOM
	var boss_side := clampf(room / (1.0 + BOSS_HEAD), BOSS_MIN, BOSS_SIDE)
	var spare := maxf(room - boss_side * (1.0 + BOSS_HEAD), 0.0)
	_groups.clear()
	_trays.clear()
	_road_y.clear()
	_band_bottom.clear()
	for band in bands:
		var band_top := top + (band_height + BAND_GAP) * band
		# 圓牌的下緣都站在同一條線上。
		var floor_y := band_top + TAG_OVER + TAG_INSIDE + spare * 0.5 + boss_side * (1.0 + BOSS_HEAD)
		_road_y.append(floor_y - NODE_SIDE * 0.5)
		_band_bottom.append(band_top + band_height)
		_place_band(band, floor_y, boss_side)
		for tag in _tags:
			if _band_of(tag["from"]) != band:
				continue
			var tray := _groups[tag["from"]].merge(_groups[tag["to"]]).grow(TRAY_PAD)
			tray.position.y = band_top + TAG_OVER
			tray.end.y = band_top + band_height
			_trays.append({"rect": tray, "venue": tag["venue"]})
			var label: Label = tag["label"]
			label.reset_size()
			# 小標靠左；比底還寬（最後一站只有一個頭目）就置中，兩邊各凸出去一點。
			var left := tray.position.x + 14.0
			if label.size.x > tray.size.x - 28.0:
				left = minf(tray.get_center().x - label.size.x * 0.5, _sheet.size.x - label.size.x)
			label.position = Vector2(left, band_top)
	_place_hand()
	_sheet.queue_redraw()


func _place_band(band: int, floor_y: float, boss_side: float) -> void:
	var steps := range(band * BAND_STEPS + 1, mini((band + 1) * BAND_STEPS, RunData.STEPS) + 1)
	var widths: Array[float] = []
	var total := 0.0
	for step: int in steps:
		var wide := -PAIR_GAP
		for entry in progress.lineup(step):
			wide += (boss_side if entry["kind"] == RunData.StationKind.BOSS else NODE_SIDE) + PAIR_GAP
		widths.append(wide)
		total += wide
	var road := ROAD_MAX
	if steps.size() > 1:
		road = clampf((_sheet.size.x - LEAD - RIGHT_PAD - total) / (steps.size() - 1), ROAD_MIN, ROAD_MAX)
	var x := LEAD
	for i in steps.size():
		var step: int = steps[i]
		_groups[step] = Rect2(x, floor_y - NODE_SIDE, widths[i], NODE_SIDE)
		for entry in progress.lineup(step):
			var id: StringName = entry["id"]
			var side := boss_side if entry["kind"] == RunData.StationKind.BOSS else NODE_SIDE
			var button: TouchButton = buttons[id] if id in buttons else peeks[id]
			button.custom_minimum_size = Vector2.ONE * side
			button.size = Vector2.ONE * side
			button.position = Vector2(x, floor_y - side)
			var icon := _icons[id]
			icon.custom_minimum_size = button.size
			icon.size = button.size
			icon.pivot_offset = icon.size * 0.5
			_centers[id] = button.position + button.size * 0.5
			_sides[id] = side
			var words := _names[id]
			words.position = Vector2(x + (side - words.size.x) * 0.5, floor_y + NAME_GAP)
			x += side + PAIR_GAP
		x += road - PAIR_GAP


## 手上的牌：寬度變了就重排一次（放不放得下名字要看寬度）。
func _place_hand() -> void:
	if not is_equal_approx(_hand_width, _sheet.size.x):
		_hand_width = _sheet.size.x
		if _hand != null:
			_sheet.remove_child(_hand)
			_hand.queue_free()
		_hand = RunTile.hand(progress.perks, _hand_width, "還沒有牌，打贏就能選一張")
		_sheet.add_child(_hand)
	_hand.reset_size()
	_hand.position = Vector2(0.0, _sheet.size.y - HAND_HEIGHT + (HAND_HEIGHT - _hand.size.y) * 0.5)


## 底下那一層：場地的底、兩條路的槽、路、起點。站、名字、小標是疊在上面的節點。
func _draw_sheet() -> void:
	if _road_y.is_empty():
		return
	for tray in _trays:
		var rect: Rect2 = tray["rect"]
		Kit.fill_round(_sheet, rect, TRAY_EDGE, TRAY_RADIUS)
		Kit.fill_round(_sheet, rect.grow(-TRAY_BORDER), TRAY_FILL[tray["venue"]], TRAY_RADIUS - TRAY_BORDER)
	for step in _groups:
		if progress.lineup(step).size() > 1:
			var slot := _groups[step].grow(SLOT_PAD)
			Kit.fill_round(_sheet, slot, SLOT_FILL, slot.size.y * 0.5)
	for step in _groups:
		var band := _band_of(step)
		var to := Vector2(_groups[step].position.x - ROAD_END, _road_y[band])
		var points := PackedVector2Array([Vector2(LEAD_X, _road_y[band]), to])
		if step > 1 and _band_of(step - 1) == band:
			points[0] = Vector2(_groups[step - 1].end.x + ROAD_END, _road_y[band])
		elif step > 1:
			# 上一排走完，從最後一站底下繞回左邊、接到這一排的第一站。
			var from_x := _groups[step - 1].get_center().x
			var turn_y := _band_bottom[band - 1] + (BAND_GAP + TAG_OVER) * 0.5
			points = PackedVector2Array([
				Vector2(from_x, _band_bottom[band - 1] - BAND_BOTTOM + 2.0), Vector2(from_x, turn_y),
				Vector2(LEAD_X, turn_y), Vector2(LEAD_X, _road_y[band]), to,
			])
		_draw_road(points, _road_kind(step))
	Kit.draw_ball(_sheet, Vector2(LEAD_X, _road_y[0]), 10.0, T.YELLOW, 0.0, 3.0, 3.0, 3.2)


## 走到第 step 站的那段路是哪一種：走過了、現在可以走、還沒到。
func _road_kind(step: int) -> Road:
	if progress.path.size() >= step:
		return Road.WALKED
	return Road.OPEN if step == progress.step() and not buttons.is_empty() else Road.LATER


## 沿著 points 畫一條路：走過的是黃色實線，現在能走的是白色虛線，還沒走到的是紫色虛線。都有深色描邊。
func _draw_road(points: PackedVector2Array, kind: Road) -> void:
	var pieces: Array[PackedVector2Array] = [points]
	var color := KitColors.NUMBER
	if kind != Road.WALKED:
		color = KitColors.WHITE if kind == Road.OPEN else ROAD_LATER
		pieces = _dashes(points)
	for width: float in [ROAD_WIDTH + ROAD_EDGE * 2.0, ROAD_WIDTH]:
		var shade := KitColors.OUTLINE if width > ROAD_WIDTH else color
		for piece in pieces:
			if piece.size() > 1:
				_sheet.draw_polyline(piece, shade, width, true)
			for point in piece:
				_sheet.draw_circle(point, width * 0.5, shade, true, -1.0, true)


## 把一條折線切成一節一節的虛線，轉彎的地方跟著彎。
static func _dashes(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	var pieces: Array[PackedVector2Array] = []
	var count := maxi(roundi(total / DASH_LENGTH), 1)
	for i in count:
		var from := total * (i + 0.2) / count
		var to := total * (i + 0.78) / count
		var piece := PackedVector2Array()
		var walked := 0.0
		for j in points.size() - 1:
			var length := points[j].distance_to(points[j + 1])
			if length > 0.0 and walked + length > from and walked < to:
				if piece.is_empty():
					piece.append(points[j].lerp(points[j + 1], maxf(from - walked, 0.0) / length))
				piece.append(points[j].lerp(points[j + 1], minf(to - walked, length) / length))
			walked += length
		pieces.append(piece)
	return pieces


# ---------- 右邊：點到的那一站 ----------

func _make_side() -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = SIDE_WIDTH
	column.add_theme_constant_override(&"separation", RunScreen.GAP)
	var panel := RunScreen.make_panel(Vector2(18.0, 12.0))
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(panel)
	_side = VBoxContainer.new()
	_side.mouse_filter = MOUSE_FILTER_IGNORE
	_side.add_theme_constant_override(&"separation", 8)
	panel.add_child(_side)
	enter_button = Kit.button("進場", T.GREEN, Vector2(0.0, ENTER_HEIGHT), 44)
	enter_button.pressed.connect(func() -> void:
		if selected in buttons:
			station_chosen.emit(selected)
	)
	column.add_child(enter_button)
	return column


func _fill_prompt() -> void:
	_side.alignment = BoxContainer.ALIGNMENT_CENTER
	_add_words("要走哪一條？", 36, KitColors.OUTLINE)
	_add_words("點會動的那兩站，看看裡面有誰", 22, RunScreen.INK_SUB)


func _fill_station(entry: Dictionary) -> void:
	_side.alignment = BoxContainer.ALIGNMENT_BEGIN
	var id: StringName = entry["id"]
	var hidden := _is_hidden(entry)
	var shown_name := _shown_name(entry)
	var state := ""
	if id in progress.path:
		state = "走過了"
	elif not id in buttons:
		state = "沒走這條" if entry["step"] <= progress.path.size() else "還沒走到"
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
	_side.add_child(head)
	head.add_child(_tag("第 %d 站" % entry["step"], KitColors.OUTLINE))
	if not hidden and entry.get("hard", false) and shown_name != "硬仗":
		head.add_child(_tag("硬仗", KitColors.shade(T.RED)))
	if entry["kind"] == RunData.StationKind.BOSS and entry["kinds"][0] in progress.bosses_beaten:
		head.add_child(_tag("打倒過", KitColors.shade(T.GREEN)))
	head.add_child(RunScreen.ink_label(state, 20, RunScreen.INK_SUB))
	_add_words(shown_name, 40, KitColors.OUTLINE)
	if hidden:
		_fill_hidden(entry)
		return
	match entry["kind"]:
		RunData.StationKind.REST:
			_fill_rest(entry)
		RunData.StationKind.SHOP:
			_fill_shop(entry)
		RunData.StationKind.EVENT:
			_fill_event(entry)
		_:
			_fill_fight(entry)


## 要打的站：幾個人、對手是誰、有什麼規則、贏了拿什麼。
func _fill_fight(entry: Dictionary) -> void:
	var people := "連你 %d 個人，各打各的" % entry["fighters"]
	if entry["allied"]:
		people = "你一個打 %d 個" % (entry["fighters"] - 1)
	_add_words(people, 22, RunScreen.INK_SUB)
	_side.add_child(_make_foes(entry["kinds"]))
	# 規則的圖示放在那句話前面。
	var line := _add_row(null, entry["line"])
	var icons := RunTile.hazard_icons(entry)
	for i in icons.size():
		var icon := RunTile.drawn(icons[i], REWARD_SIDE)
		line.add_child(icon)
		line.move_child(icon, i)
	_side.add_child(_rule())
	var heal: float = entry.get("heal", RunData.WIN_HEAL)
	var heal_words := "打贏補滿血" if heal >= 1.0 else "補 %d 滴血" % roundi(progress.max_hp() * heal)
	if entry["kind"] == RunData.StationKind.BOSS:
		if entry["step"] == RunData.STEPS:
			_add_row(RunTile.drawn(&"medal", REWARD_SIDE), "打贏就走完這一趟")
		else:
			_add_row(RunTile.drawn(&"heart", REWARD_SIDE), heal_words)
		if entry.get("boon", false):
			_add_row(RunTile.drawn(&"bolt", REWARD_SIDE), "選一個跳斬的強化")
		_add_row(RunScreen.picture(RunTile.HELMET, Vector2.ONE * REWARD_SIDE), "打倒%s拿 %d 個頭盔" % [entry["name"], RunData.LOOT_BOSS])
		return
	_add_row(RunTile.create(RunTile.Show.CARDS, &"", Vector2.ONE * REWARD_SIDE), "選一張牌，保證有稀有" if entry["rare"] else "三張牌選一張")
	var row := _add_row(RunTile.drawn(&"heart", REWARD_SIDE), heal_words, entry["helmets"] == 0)
	if entry["helmets"] > 0:
		row.add_child(RunScreen.picture(RunTile.HELMET, Vector2.ONE * REWARD_SIDE))
		row.add_child(RunScreen.ink_label("%d 個頭盔" % entry["helmets"], 22))


## 還沒走到、每一趟抽的站：只說得出是哪一類。
func _fill_hidden(entry: Dictionary) -> void:
	if not RunData.is_fight(entry):
		_add_words(entry["line"], 22, KitColors.OUTLINE)
		_add_words("走到這一站才知道遇到誰", 22, RunScreen.INK_SUB)
		return
	_add_words("走到這一站才知道是哪一場", 22, RunScreen.INK_SUB)
	_side.add_child(_rule())
	_add_row(RunTile.create(RunTile.Show.CARDS, &"", Vector2.ONE * REWARD_SIDE), "選一張牌，保證有稀有" if _all_variants(entry, "rare") else "三張牌選一張")
	_add_row(RunTile.drawn(&"heart", REWARD_SIDE), "補 %d 滴血" % roundi(progress.max_hp() * RunData.WIN_HEAL))


func _fill_rest(entry: Dictionary) -> void:
	_add_words(entry["line"], 22, KitColors.OUTLINE)
	if not entry["id"] in buttons:
		return
	var gain := mini(roundi(progress.max_hp() * RunData.REST_HEAL), progress.max_hp() - progress.hp)
	_side.add_child(_rule())
	for row: Array in [["現在", progress.hp, progress.hp], ["休息後", progress.hp + gain, progress.hp]]:
		_add_words(row[0], 20, RunScreen.INK_SUB)
		_side.add_child(RunHpBar.create(row[1], progress.max_hp(), Vector2(0.0, 38.0), 22, row[2]))
	_add_words("補 %d 滴血" % gain if gain > 0 else "血是滿的，不用補", 26, KitColors.OUTLINE)


## 商人：手上有幾個頭盔可以花、賣哪四樣各多少（是哪兩張牌進去才抽）。
func _fill_shop(entry: Dictionary) -> void:
	_add_words(entry["line"], 22, KitColors.OUTLINE)
	_side.add_child(_rule())
	_add_row(RunScreen.picture(RunTile.HELMET, Vector2.ONE * REWARD_SIDE), "你有 %d 個頭盔可以花" % progress.helmets_total)
	for good in RunData.GOODS:
		var price := str(good["price"])
		if good.has("price_legend"):
			price = "%d～%d" % [good["price"], good["price_legend"]]
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
		var can_pay: bool = progress.helmets_total >= good["price"]
		var words := RunScreen.ink_label(good["name"], 22, KitColors.OUTLINE if can_pay else RunScreen.INK_SUB)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(words)
		row.add_child(RunScreen.picture(RunTile.HELMET, Vector2.ONE * PRICE_SIDE))
		var number := RunScreen.ink_label(price, 22, KitColors.OUTLINE if can_pay else RunScreen.INK_SUB)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.custom_minimum_size.x = 64.0
		row.add_child(number)
		_side.add_child(row)


## 怪事：這一趟遇到誰、他要幹嘛、可以選哪兩個。
func _fill_event(entry: Dictionary) -> void:
	_add_words(entry["line"], 22, RunScreen.INK_SUB)
	_side.add_child(_rule())
	var data := progress.event()
	_add_words(data["name"], 30, KitColors.OUTLINE)
	_add_words(data["line"], 22, KitColors.OUTLINE)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
	row.add_child(RunScreen.ink_label("可以選", 20, RunScreen.INK_SUB))
	for option: String in data["options"]:
		row.add_child(_tag(option, KitColors.OUTLINE, 20))
	_side.add_child(row)


## 對手的頭像排一排，同一種寫 ×幾。超過四種用小一級的，才排得進一排。
func _make_foes(kinds: Array) -> Control:
	var shown: Array[StringName] = []
	for id: StringName in kinds:
		if not id in shown:
			shown.append(id)
	var roomy := shown.size() <= FOES_ROOMY
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP if roomy else 4)
	for id in shown:
		var box := VBoxContainer.new()
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 2)
		row.add_child(box)
		box.add_child(_make_face(id, PORTRAIT_SIDE if roomy else SMALL_PORTRAIT_SIDE))
		var count := kinds.count(id)
		var words := RunScreen.ink_label(_foe_name(id) + (" ×%d" % count if count > 1 else ""), FOE_FONT_SIZE if roomy else SMALL_FOE_FONT_SIZE)
		words.custom_minimum_size.x = FOE_WIDTH if roomy else SMALL_FOE_WIDTH
		box.add_child(words)
	return row


## 頭像：造型那邊的本來就有圓框；頭目是整個人、新兵只有頭盔，墊一塊圓的，排在一起才一致。
static func _make_face(id: StringName, side := PORTRAIT_SIDE) -> Control:
	var icon := FoeLook.icon(id)
	if icon != null:
		return RunScreen.picture(icon, Vector2.ONE * side)
	var cutout := RunTile.foe_texture(id)
	var face := Control.new()
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.custom_minimum_size = Vector2.ONE * side
	face.size_flags_horizontal = SIZE_SHRINK_CENTER
	face.draw.connect(func() -> void:
		var center := face.size * 0.5
		var radius := side * 0.5
		face.draw_circle(center, radius, KitColors.OUTLINE, true, -1.0, true)
		face.draw_circle(center, radius - PORTRAIT_EDGE, KitColors.shade(T.RED) if cutout != null else KitColors.face(T.GRAY), true, -1.0, true)
		var shown := (radius - PORTRAIT_EDGE) * (2.0 if cutout != null else 1.5)
		face.draw_texture_rect(cutout if cutout != null else RunTile.HELMET, Rect2(center - Vector2.ONE * shown * 0.5, Vector2.ONE * shown), false)
	)
	return face


static func _foe_name(id: StringName) -> String:
	var kind := RunData.kind(id)
	return kind["name"] if not kind.is_empty() else FoeLook.display_name(id)


## 面板最上面那種深色底白字的小標。
static func _tag(text: String, fill: Color, font_size := 18) -> Label:
	var tag := Kit.label(text, font_size, KitColors.WHITE, 0)
	tag.add_theme_stylebox_override(&"normal", Kit.flat_box(fill))
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	return tag


## 面板裡的一列：前面一個圖示（可以沒有），後面一句話，太長會換行。後面還要接別的東西就把 fill 關掉（那句話不撐滿、不換行）。
func _add_row(icon: Control, text: String, fill := true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
	if icon != null:
		row.add_child(icon)
	var words := RunScreen.ink_label(text, 22)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if fill:
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	_side.add_child(row)
	return row


## 面板裡的一行字：選了站靠左，還沒選（請他選）置中。太長會換行。
func _add_words(text: String, font_size: int, color: Color) -> void:
	var words := RunScreen.ink_label(text, font_size, color)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if selected != &"":
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_side.add_child(words)


## 一條線，上面是對手，下面是贏了拿什麼。
func _rule() -> Control:
	var line := ColorRect.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.color = Color(KitColors.OUTLINE, 0.18)
	line.custom_minimum_size.y = 3.0
	return line
