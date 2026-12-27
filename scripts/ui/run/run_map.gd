class_name RunMap
extends Control
## 路線圖：最上面一排是「回主畫面」、標題、血與頭盔；左邊是八站由左到右一屏看完，下面一列手上的牌；
## （八站是 2026-12-28 先縮小圖示擠進原本的版面，只求能用；正式的八站版面另外做。站的內容問 progress.route()、progress.lineup()。）
## 右邊一塊面板寫點到的那一站（對手、規則、贏了拿什麼），下面一顆「進場」。
## 能去的站是黃的、會動；走過的是綠的、打勾，路變成實線；沒走的那條變暗。還去不了的站也點得開來看，只是不能進場。
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）。

signal station_chosen(id: StringName)
signal home_requested

const T := KitColors.Tone
const TOP_HEIGHT := 84.0
const HOME_SIZE := Vector2(176.0, 70.0)
const HP_SIZE := Vector2(224.0, 38.0)
const SIDE_WIDTH := 404.0
const ENTER_HEIGHT := 92.0
const NODE_SIDE := 84.0
const BOSS_SIDE := 120.0
const PORTRAIT_SIDE := 64.0
const PORTRAIT_EDGE := 3.0
const FOE_WIDTH := 78.0
const REWARD_SIDE := 36.0
const ROME_SIZE := Vector2(132.0, 80.0)
## 要去的地方那張圖：原圖四邊有一圈舊的畫框，切掉。
const ROME_CROP := Rect2(12.0, 12.0, 312.0, 184.0)
const ROME_PICTURE := preload("res://assets/league/venue_rome.png")
const WIN_PICTURE := preload("res://assets/league/win_on.png")
const HEART_PICTURE := preload("res://assets/ui/icon_heart.png")
## 最下面手上的牌那一列多高。
const HAND_HEIGHT := 66.0
## 每一站在地圖上的橫向位置，跟同一站有兩條路時上下各在哪（都是比例，地圖不含最下面那一列）。
const FIRST_COLUMN := 0.08
const LAST_COLUMN := 0.925
const ROWS: Array[float] = [0.24, 0.72]
const MIDDLE := 0.48
const START_AT := Vector2(0.012, 0.48)
const NAME_GAP := 10.0
const SKIPPED := Color(1.0, 1.0, 1.0, 0.4)
const PULSE_SPEED := 4.0
const PULSE_SIZE := 0.055
## 路：線多粗、深色描邊多粗、虛線一節大約多長；還沒走到的路、沒走的那條路的顏色。
const ROAD_WIDTH := 6.0
const ROAD_EDGE := 3.6
const DASH_LENGTH := 24.0
const ROAD_LATER := Color("6a5c9c")
const ROAD_OFF := Color("3a2f55")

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
var _rome: Control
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
	if can_go and RunData.station(id)["kind"] == RunData.StationKind.REST:
		enter_button.text = "休息"
	for other in _icons:
		_icons[other].selected = other == id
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
	# 右上角是要去的地方。
	_rome = _make_rome()
	_sheet.add_child(_rome)
	var open := progress.choices()
	for entry in _stations():
		_add_station(entry, open.any(func(other: Dictionary) -> bool: return other["id"] == entry["id"]))
	if not progress.notice.is_empty():
		var notice := RunScreen.notice_label(progress.notice)
		notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		notice.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_sheet.add_child(notice)
		notice.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
		notice.offset_right = -(ROME_SIZE.x + RunScreen.GAP_LARGE)
	var hand := _make_hand()
	_sheet.add_child(hand)
	hand.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	hand.grow_vertical = GROW_DIRECTION_BEGIN
	_sheet.draw.connect(_draw_sheet)
	_sheet.resized.connect(_place_stations)
	return _sheet


## 競技場的小圖，套新介面的圓角與深色描邊。
func _make_rome() -> Control:
	var frame := Control.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	var mask := Panel.new()
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override(&"panel", Kit.flat_box(KitColors.WHITE, 14.0, 0.0))
	frame.add_child(mask)
	mask.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var crop := AtlasTexture.new()
	crop.atlas = ROME_PICTURE
	crop.region = ROME_CROP
	var shot := TextureRect.new()
	shot.texture = crop
	shot.mouse_filter = MOUSE_FILTER_IGNORE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mask.add_child(shot)
	shot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var edge := Control.new()
	edge.mouse_filter = MOUSE_FILTER_IGNORE
	edge.draw.connect(func() -> void:
		var line := StyleBoxFlat.new()
		line.draw_center = false
		line.border_color = KitColors.OUTLINE
		line.set_border_width_all(roundi(Kit.BORDER))
		line.set_corner_radius_all(14)
		edge.draw_style_box(line, Rect2(Vector2.ZERO, edge.size))
	)
	frame.add_child(edge)
	edge.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return frame


func _make_hand() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.custom_minimum_size.y = HAND_HEIGHT
	row.add_theme_constant_override(&"separation", 16)
	if progress.perks.is_empty():
		row.add_child(Kit.label("還沒有牌，打贏就能選一張", 22, KitColors.SUB_TEXT))
		return row
	row.add_child(Kit.label("手上的牌", 23, KitColors.SUB_TEXT))
	for id in progress.perks:
		row.add_child(RunTile.named_perk(id))
	return row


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
	var boss: bool = entry["kind"] == RunData.StationKind.BOSS
	var walked: bool = id in progress.path
	var skipped: bool = entry["step"] <= progress.path.size() and not walked
	icon.tone = T.RED if boss else T.WHITE
	if walked:
		icon.tone = T.GREEN
		icon.mark = RunTile.Mark.DONE
	elif skipped:
		icon.tone = T.GRAY
	elif can_go and not boss:
		icon.tone = T.YELLOW
	var words := Kit.plate(entry["name"], T.WHITE if can_go else T.DARK, 18)
	_sheet.add_child(words)
	_names[id] = words
	if skipped:
		icon.modulate = SKIPPED
		words.modulate = SKIPPED


func _place_stations() -> void:
	_rome.size = ROME_SIZE
	_rome.position = Vector2(_sheet.size.x - ROME_SIZE.x, 0.0)
	for entry in _stations():
		var id: StringName = entry["id"]
		var side := _side_of(entry)
		var button: TouchButton = buttons[id] if id in buttons else peeks[id]
		button.size = Vector2.ONE * side
		button.position = _center_of(entry) - button.size * 0.5
		var words := _names[id]
		words.reset_size()
		words.position = _center_of(entry) + Vector2(-words.size.x * 0.5, side * 0.5 + NAME_GAP)
	_sheet.queue_redraw()


static func _side_of(entry: Dictionary) -> float:
	return BOSS_SIDE if entry["kind"] == RunData.StationKind.BOSS else NODE_SIDE


## 地圖畫站的那一塊：整格扣掉最下面手上的牌那一列。
func _map_size() -> Vector2:
	return Vector2(_sheet.size.x, _sheet.size.y - HAND_HEIGHT - RunScreen.GAP)


## 這一趟的每一站（八站，有岔路的那幾站兩筆）。
func _stations() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for step in range(1, RunData.STEPS + 1):
		all.append_array(progress.lineup(step))
	return all


func _center_of(entry: Dictionary) -> Vector2:
	var step: int = entry["step"]
	var y := MIDDLE if progress.lineup(step).size() == 1 else ROWS[entry["lane"]]
	var x := lerpf(FIRST_COLUMN, LAST_COLUMN, (step - 1.0) / (RunData.STEPS - 1.0))
	return Vector2(x, y) * _map_size()


## 路：走過的是黃色實線，現在能走的是白色虛線，還沒走到的是紫色虛線，沒走的那條只剩淡淡的。
func _draw_sheet() -> void:
	var start := START_AT * _map_size()
	for entry in _stations():
		var step: int = entry["step"]
		if step == 1:
			_draw_road(start, 12.0, entry, true)
			continue
		for before in progress.lineup(step - 1):
			var on_way: bool = progress.path.size() < step - 1 or progress.path[step - 2] == before["id"]
			_draw_road(_center_of(before), _side_of(before) * 0.5, entry, on_way, before)
	Kit.draw_ball(_sheet, start, 12.0, T.YELLOW, 0.0, 3.0, 3.0, 3.2)


func _draw_road(from: Vector2, from_radius: float, entry: Dictionary, on_way: bool, before := {}) -> void:
	var id: StringName = entry["id"]
	var to := _center_of(entry)
	var way := (to - from).normalized()
	from += way * (from_radius + 14.0)
	to -= way * (_side_of(entry) * 0.5 + 16.0)
	var walked: bool = id in progress.path and (before.is_empty() or before["id"] in progress.path)
	if walked:
		_draw_piece(from, to, KitColors.NUMBER, true)
		return
	var color := ROAD_OFF
	if on_way and id in buttons:
		color = KitColors.WHITE
	elif on_way and entry["step"] > progress.path.size():
		color = ROAD_LATER
	var count := maxi(int(from.distance_to(to) / DASH_LENGTH), 1)
	for i in count:
		_draw_piece(from.lerp(to, (i + 0.18) / count), from.lerp(to, (i + 0.72) / count), color, color != ROAD_OFF)


## 路的一節：圓頭的粗線，edged 是外面再包一圈深色描邊。
func _draw_piece(from: Vector2, to: Vector2, color: Color, edged: bool) -> void:
	if edged:
		var wide := ROAD_WIDTH + ROAD_EDGE * 2.0
		_sheet.draw_line(from, to, KitColors.OUTLINE, wide, true)
		for end: Vector2 in [from, to]:
			_sheet.draw_circle(end, wide * 0.5, KitColors.OUTLINE, true, -1.0, true)
	_sheet.draw_line(from, to, color, ROAD_WIDTH, true)
	for end: Vector2 in [from, to]:
		_sheet.draw_circle(end, ROAD_WIDTH * 0.5, color, true, -1.0, true)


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
	_side.add_theme_constant_override(&"separation", 9)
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
	var state := ""
	if entry["id"] in progress.path:
		state = "走過了"
	elif not entry["id"] in buttons:
		state = "沒走這條" if entry["step"] <= progress.path.size() else "還沒走到"
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", RunScreen.GAP)
	_side.add_child(head)
	var tag := Kit.label("第 %d 站" % entry["step"], 18, KitColors.WHITE, 0)
	tag.add_theme_stylebox_override(&"normal", Kit.flat_box(KitColors.OUTLINE))
	head.add_child(tag)
	head.add_child(RunScreen.ink_label(state, 20, RunScreen.INK_SUB))
	_add_words(entry["name"], 40, KitColors.OUTLINE)
	if entry["kind"] == RunData.StationKind.REST:
		_fill_rest(entry)
		return
	# 商人、怪事：先只寫一句話，細節進去才看得到。
	if not RunData.is_fight(entry):
		_add_words(entry["line"], 22, KitColors.OUTLINE)
		return
	var people := "連你 %d 個人，各打各的" % entry["fighters"]
	if entry["allied"]:
		people = "你一個打 %d 個" % (entry["fighters"] - 1)
	_add_words(people, 22, RunScreen.INK_SUB)
	_side.add_child(_make_foes(entry["kinds"]))
	_add_words(entry["line"], 22, KitColors.OUTLINE)
	_side.add_child(_rule())
	if entry["kind"] == RunData.StationKind.BOSS:
		_add_reward(RunScreen.picture(WIN_PICTURE, Vector2.ONE * REWARD_SIDE), "打贏就走完這一趟" if entry["step"] == RunData.STEPS else "打贏補滿血")
		_add_reward(RunScreen.picture(RunTile.HELMET, Vector2.ONE * REWARD_SIDE), "打倒%s拿 %d 個頭盔" % [entry["name"], RunData.LOOT_BOSS])
		return
	_add_reward(RunTile.create(RunTile.Show.CARDS, &"", Vector2.ONE * REWARD_SIDE), "選一張牌，保證有稀有" if entry["rare"] else "三張牌選一張")
	var row := _add_reward(RunScreen.picture(HEART_PICTURE, Vector2.ONE * REWARD_SIDE), "補 %d 滴血" % roundi(progress.max_hp() * RunData.WIN_HEAL))
	if entry["helmets"] > 0:
		row.add_child(RunScreen.picture(RunTile.HELMET, Vector2.ONE * REWARD_SIDE))
		row.add_child(RunScreen.ink_label("%d 個頭盔" % entry["helmets"], 22))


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


## 對手的頭像排一排，同一種寫 ×幾。
func _make_foes(kinds: Array) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP)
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
		var words := RunScreen.ink_label(_foe_name(id) + (" ×%d" % count if count > 1 else ""), 18)
		words.custom_minimum_size.x = FOE_WIDTH
		box.add_child(words)
	return row


## 頭像：造型那邊的本來就有圓框；頭目是整個人、新兵只有頭盔，墊一塊圓的，排在一起才一致。
static func _make_face(id: StringName) -> Control:
	var icon := FoeLook.icon(id)
	if icon != null:
		return RunScreen.picture(icon, Vector2.ONE * PORTRAIT_SIDE)
	var cutout := RunTile.foe_texture(id)
	var face := Control.new()
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.custom_minimum_size = Vector2.ONE * PORTRAIT_SIDE
	face.size_flags_horizontal = SIZE_SHRINK_CENTER
	face.draw.connect(func() -> void:
		var center := face.size * 0.5
		var radius := PORTRAIT_SIDE * 0.5
		face.draw_circle(center, radius, KitColors.OUTLINE, true, -1.0, true)
		face.draw_circle(center, radius - PORTRAIT_EDGE, KitColors.shade(T.RED) if cutout != null else KitColors.face(T.GRAY), true, -1.0, true)
		var shown := (radius - PORTRAIT_EDGE) * (2.0 if cutout != null else 1.5)
		face.draw_texture_rect(cutout if cutout != null else RunTile.HELMET, Rect2(center - Vector2.ONE * shown * 0.5, Vector2.ONE * shown), false)
	)
	return face


static func _foe_name(id: StringName) -> String:
	var kind := RunData.kind(id)
	return kind["name"] if not kind.is_empty() else FoeLook.display_name(id)


func _add_reward(icon: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
	row.add_child(icon)
	row.add_child(RunScreen.ink_label(text, 22))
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
