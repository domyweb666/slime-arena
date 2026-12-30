class_name RunMap
extends Control
## 路線圖（排法「三 只看眼前這一站」，2026-12-30 多米選的）：不畫地圖，只把眼前這一步放大。
## 最上面一排是「回主畫面」、標題、血與手上可以花的頭盔；下面一行寫第幾大關、哪個場地、這一大關的第幾站；
## 再下面一條細細的進度：這一大關每一步一顆小圓（走過打勾、眼前是「你在這」、頭目畫大），兩端是上一大關、下一大關的頭目。
## 中間是眼前這一步的大牌：有岔路兩張並排二選一，沒岔路一張置中。點一張選起來，再按右下「進場」。
## 大牌左邊小小的是剛走過的那一站，右邊是再來那一步。最下面是手上的牌、提醒、「進場」。
## 要畫什麼全部問 RunMapView.build()（哪一站看得到、寫什麼字都在那裡）；這裡只管排版與長相。樣張在 .uiux/路線圖重做-2026-12-30/。

signal station_chosen(id: StringName)
signal home_requested

const T := KitColors.Tone
const FONT := preload("res://default_font.tres")
const TOP_HEIGHT := 84.0
const HOME_SIZE := Vector2(176.0, 70.0)
## 「第二大關　木造鬥場　第 3 站／共 6 站」那一行的字。
const CAP_FONT_SIZE := 20
## 上面那條進度：整條多高；小圓、這一大關的頭目、兩端別的大關的頭目各多大；兩顆中間那段路多長多粗；同一步兩條路的兩顆隔多遠。
const RAIL_HEIGHT := 56.0
const RAIL_DOT := 34.0
const RAIL_BOSS := 52.0
const RAIL_END_BOSS := 46.0
const RAIL_LINK := Vector2(22.0, 14.0)
const RAIL_PAIR_GAP := 4
const RAIL_NOW_FONT_SIZE := 22
## 路的描邊多粗、畫出格子外多少（壓到兩邊的圓底下）；還沒走到的路的顏色。
const ROAD_EDGE := 4.0
const ROAD_OVER := 3.0
const ROAD_LATER := Color("a99be0")
## 大牌：多寬、最高多高（都不含底下的厚度）、兩張隔多遠；選到的往上浮多少。
const CARD_WIDTH := 370.0
const CARD_HEIGHT := 372.0
const CARD_GAP := 40.0
const CARD_FLOAT := 8.0
## 左右兩邊的小站：圓牌多大、離大牌多遠、圓牌跟名字牌隔多遠、兩條路的兩顆隔多遠。
const BEFORE_SIDE := 52.0
const AFTER_SIDE := 56.0
const SIDE_GAP := 44.0
const SIDE_PAIR_GAP := 8.0
const SIDE_FONT_SIZE := 20
const SIDE_PAIR_FONT_SIZE := 18
## 最下面一排：多高（跟手上的牌一樣高）、「進場」多大、中間那句話至少留多寬。
const BOTTOM_HEIGHT := RunTile.HAND_CHIP_SIZE.y
const ENTER_SIZE := Vector2(340.0, 82.0)
const ASK_WIDTH := 280.0
const ASK_FONT_SIZE := 26
## 對手頭像的描邊。
const PORTRAIT_EDGE := 3.0

var progress: RunProgress
## 站的 id → 那張大牌上可以按的鈕；只有現在能進的。
var buttons: Dictionary[StringName, TouchButton] = {}
## 留著給舊的測試用，永遠是空的（這個排法沒有只能看不能進的站）。
var peeks: Dictionary[StringName, TouchButton] = {}
var home_button: TouchButton
var enter_button: TouchButton
## 現在選起來的是哪一站；空的是還沒選。
var selected := &""

var _view: Dictionary = {}
var _inner: Control
var _roads: Control
var _top: Control
var _cap: HBoxContainer
var _rail: HBoxContainer
var _cards: Dictionary[StringName, StationCard] = {}
var _stops: Dictionary[StringName, Dictionary] = {}
## 左右兩邊的小站：{"title": Label, "tiles": Array[Control], "plates": Array[Label]}；沒有就是空字典。
var _before: Dictionary = {}
var _after: Dictionary = {}
## 小站接到大牌的那兩段路：{"from": float, "to": float, "y": float, "color": Color}。
var _joins: Array[Dictionary] = []
var _hand: Control
var _hand_width := -1.0
var _ask: Label
var _notice: Label


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_view = RunMapView.build(progress)
	_inner = Control.new()
	_inner.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_inner)
	RunScreen.keep_safe(self, _inner)
	_roads = Control.new()
	_roads.mouse_filter = MOUSE_FILTER_IGNORE
	_roads.draw.connect(_draw_roads)
	_inner.add_child(_roads)
	_top = _make_top()
	_inner.add_child(_top)
	_cap = _make_cap()
	_inner.add_child(_cap)
	_rail = _make_rail()
	_inner.add_child(_rail)
	var before: Dictionary = _view["before"]
	if not before.is_empty():
		_before = _make_side("剛走過", [before], true)
	var after: Array = _view["after"]
	if not after.is_empty():
		_after = _make_side("再來是", after, false)
	for stop: Dictionary in _view["now"]:
		_add_card(stop)
	_make_bottom()
	_inner.resized.connect(_place)
	# 只有一條路就直接幫他選好。
	var open := buttons.keys()
	select(open[0] if open.size() == 1 else &"")


## 選起來這一張；空的就是都沒選。
func select(id: StringName) -> void:
	selected = id
	var can_go := id in buttons
	enter_button.disabled = not can_go
	enter_button.text = _stops[id]["enter_text"] if can_go else "進場"
	for other in _cards:
		_cards[other].picked = can_go and other == id
		_cards[other].dimmed = can_go and other != id
		_cards[other].hinted = not can_go and other in buttons
	_ask.visible = not can_go and buttons.size() > 1 and _notice == null
	_place()


# ---------- 上面一排、第幾大關、進度 ----------

func _make_top() -> Control:
	var top := Control.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	home_button = Kit.button("回主畫面", T.WHITE, HOME_SIZE, 26)
	home_button.size_flags_vertical = SIZE_SHRINK_CENTER
	home_button.pressed.connect(func() -> void: home_requested.emit())
	_top_row(top, BoxContainer.ALIGNMENT_BEGIN).add_child(home_button)
	var middle := CenterContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	middle.add_child(Kit.ribbon("打進羅馬"))
	# 右上的頭盔是「手上可以花的」（跟商人那邊同一個數字）；這一趟賺幾個在結算頁。
	_top_row(top, BoxContainer.ALIGNMENT_END).add_child(RunScreen.status(progress))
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


## 「第二大關　木造鬥場」白字，「第 3 站／共 6 站」黃字。
func _make_cap() -> HBoxContainer:
	var row := _row(RunScreen.GAP)
	row.add_child(Kit.label("%s　%s" % [_view["act_name"], _view["venue_name"]], CAP_FONT_SIZE))
	row.add_child(Kit.label("第 %d 站／共 %d 站" % [_view["step"], _view["steps"]], CAP_FONT_SIZE, KitColors.NUMBER))
	return row


## 上面那條進度：上一大關的頭目、這一大關每一步、下一大關的頭目，中間用路接起來（走過的那幾段是黃的）。
func _make_rail() -> HBoxContainer:
	var row := _row(0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var prev: Dictionary = _view["prev_boss"]
	if not prev.is_empty():
		row.add_child(_small_tile(prev, RAIL_END_BOSS, T.GREEN))
		row.add_child(Link.new(true))
	var rail: Array = _view["rail"]
	for i in rail.size():
		var cell: Dictionary = rail[i]
		if i > 0:
			row.add_child(Link.new(rail[i - 1]["status"] == &"done"))
		var stops: Array = cell["stops"]
		if cell["status"] == &"done":
			row.add_child(Dot.new(RAIL_DOT))
		elif cell["status"] == &"now":
			var here := Kit.plate("你在這", T.YELLOW, RAIL_NOW_FONT_SIZE)
			here.add_theme_color_override(&"font_color", KitColors.OUTLINE)
			here.add_theme_constant_override(&"outline_size", 0)
			here.size_flags_vertical = SIZE_SHRINK_CENTER
			here.z_index = 1
			row.add_child(here)
		elif cell["boss"]:
			row.add_child(_small_tile(stops[0], RAIL_BOSS, T.RED))
		else:
			var pair := _row(RAIL_PAIR_GAP)
			pair.z_index = 1
			for stop: Dictionary in stops:
				pair.add_child(_small_tile(stop, RAIL_DOT, T.WHITE))
			row.add_child(pair)
	var next: Dictionary = _view["next_boss"]
	if not next.is_empty():
		row.add_child(Link.new(false))
		row.add_child(_small_tile(next, RAIL_END_BOSS, T.GRAY))
	return row


## 一顆站的小圓牌（進度條、左右兩邊用）。還沒揭曉要打的站畫交叉的劍；還沒揭曉的怪事本來就是問號。
func _small_tile(stop: Dictionary, side: float, tone: KitColors.Tone) -> RunTile:
	var tile := RunTile.create(RunTile.Show.STATION, stop["id"], Vector2.ONE * side)
	tile.tone = tone
	tile.veiled = stop["hidden"] and stop["fight"]
	tile.no_badges = true
	tile.size_flags_horizontal = SIZE_SHRINK_CENTER
	tile.size_flags_vertical = SIZE_SHRINK_CENTER
	tile.z_index = 1
	return tile


# ---------- 左右兩邊的小站 ----------

## 一行小字、一顆或兩顆小圓牌、每顆底下一張名字牌。走過的畫綠底打勾。位置在 _place_side 排。
func _make_side(title: String, stops: Array, walked: bool) -> Dictionary:
	var tiles: Array[Control] = []
	var plates: Array[Label] = []
	for stop: Dictionary in stops:
		var tile: Control
		if walked:
			tile = Dot.new(BEFORE_SIDE)
		else:
			tile = _small_tile(stop, AFTER_SIDE, T.RED if stop["boss"] else T.WHITE)
		tile.z_index = 0
		_inner.add_child(tile)
		tiles.append(tile)
		var plate := Kit.plate(stop["name"], T.DARK, SIDE_FONT_SIZE if stops.size() == 1 else SIDE_PAIR_FONT_SIZE)
		_inner.add_child(plate)
		plates.append(plate)
	var caption := Kit.label(title, SIDE_FONT_SIZE)
	_inner.add_child(caption)
	return {"title": caption, "tiles": tiles, "plates": plates}


## 把一邊的小站排好：圓牌的中心在 middle_y；on_left 是放在大牌左邊（右緣對齊 edge），不然放右邊（左緣對齊 edge）。
## 回傳接到大牌的那段路從哪裡開始（圓牌靠大牌那一側的邊）。
func _place_side(side: Dictionary, edge: float, middle_y: float, on_left: bool) -> float:
	var tiles: Array[Control] = side["tiles"]
	var plates: Array[Label] = side["plates"]
	var widths: Array[float] = []
	var total := -SIDE_PAIR_GAP
	for i in tiles.size():
		plates[i].reset_size()
		widths.append(maxf(tiles[i].custom_minimum_size.x, plates[i].size.x))
		total += widths[i] + SIDE_PAIR_GAP
	var left := clampf(edge - total if on_left else edge, 0.0, maxf(_inner.size.x - total, 0.0))
	var x := left
	var ball := tiles[0].custom_minimum_size.y
	for i in tiles.size():
		tiles[i].size = tiles[i].custom_minimum_size
		tiles[i].position = Vector2(x + (widths[i] - tiles[i].size.x) * 0.5, middle_y - ball * 0.5)
		plates[i].position = Vector2(x + (widths[i] - plates[i].size.x) * 0.5, middle_y + ball * 0.5 + RunScreen.GAP)
		x += widths[i] + SIDE_PAIR_GAP
	var title: Label = side["title"]
	title.reset_size()
	title.position = Vector2(clampf(left + (total - title.size.x) * 0.5, 0.0, _inner.size.x - title.size.x), middle_y - ball * 0.5 - RunScreen.GAP - title.size.y)
	var last := tiles[-1] if on_left else tiles[0]
	return last.position.x + last.size.x if on_left else last.position.x


# ---------- 中間的大牌 ----------

func _add_card(stop: Dictionary) -> void:
	var id: StringName = stop["id"]
	var card := StationCard.new(stop, _view["max_hp"])
	card.name = "Card_%s" % id
	_inner.add_child(card)
	_cards[id] = card
	_stops[id] = stop
	if not stop["can_go"]:
		return
	var button := TouchButton.create("", TouchButton.Look.BARE, Vector2(CARD_WIDTH, TouchButton.MIN_TOUCH_SIZE), 20)
	button.name = "Station_%s" % id
	button.pressed.connect(select.bind(id))
	card.add_child(button)
	buttons[id] = button


# ---------- 最下面一排 ----------

func _make_bottom() -> void:
	enter_button = Kit.button("進場", T.GREEN, ENTER_SIZE, 44)
	enter_button.pressed.connect(func() -> void:
		if selected in buttons:
			station_chosen.emit(selected)
	)
	_inner.add_child(enter_button)
	_ask = Kit.label("要走哪一條？點一張", ASK_FONT_SIZE)
	_inner.add_child(_ask)
	var notice: String = _view["notice"]
	if not notice.is_empty():
		_notice = RunScreen.notice_label(notice)
		_inner.add_child(_notice)


## 手上的牌：寬度變了就重排一次（放不放得下名字要看寬度）。
func _place_hand(width: float, bottom_top: float) -> void:
	if not is_equal_approx(_hand_width, width):
		_hand_width = width
		if _hand != null:
			_inner.remove_child(_hand)
			_hand.queue_free()
		_hand = RunTile.hand(progress.perks, width, "還沒有牌，打贏就能選一張", progress.boons)
		_inner.add_child(_hand)
	_hand.reset_size()
	_hand.position = Vector2(0.0, bottom_top + (BOTTOM_HEIGHT - _hand.size.y) * 0.5)


# ---------- 排位置 ----------

## 整頁由上往下排：上面一排、第幾大關、進度、大牌（照剩下的高度，最高 CARD_HEIGHT）、最下面一排。
## 大牌照寬度置中；左右兩邊的小站跟著大牌走。
func _place() -> void:
	var area := _inner.size
	if _ask == null or area.x <= 0.0 or area.y <= 0.0:
		return
	_roads.size = area
	_top.position = Vector2.ZERO
	_top.size = Vector2(area.x, TOP_HEIGHT)
	_cap.reset_size()
	_cap.position = Vector2((area.x - _cap.size.x) * 0.5, TOP_HEIGHT + RunScreen.GAP_SMALL)
	_rail.reset_size()
	_rail.size.y = maxf(_rail.size.y, RAIL_HEIGHT)
	_rail.position = Vector2((area.x - _rail.size.x) * 0.5, _cap.position.y + _cap.size.y + RunScreen.GAP_SMALL)
	var bottom_top := area.y - BOTTOM_HEIGHT
	# 選到的那張會往上浮，先把那一段留出來，浮上去才不會貼到進度條。
	var cards_top := _rail.position.y + _rail.size.y + RunScreen.GAP_LARGE + CARD_FLOAT
	var room := bottom_top - RunScreen.GAP_LARGE - cards_top
	var tall := minf(room, CARD_HEIGHT + StationCard.DEPTH)
	cards_top += (room - tall) * 0.5
	var count := _cards.size()
	var wide := CARD_WIDTH * count + CARD_GAP * (count - 1)
	var left := (area.x - wide) * 0.5
	# 牌頭一樣高：照字最多的那一張，牌身放不下就把牌頭縮矮。
	var need := 0.0
	for id in _cards:
		need = maxf(need, _cards[id].body_height())
	var art := StationCard.art_for(tall - StationCard.DEPTH, need)
	var at := 0
	for id in _cards:
		var card := _cards[id]
		card.arrange(Vector2(CARD_WIDTH, tall), art)
		card.position = Vector2(left + (CARD_WIDTH + CARD_GAP) * at, cards_top - (CARD_FLOAT if card.picked else 0.0))
		if id in buttons:
			buttons[id].position = Vector2.ZERO
			buttons[id].size = card.size
		at += 1
	# 左右兩邊的小站，各用一段路接到大牌。
	var middle_y := cards_top + tall * 0.5
	_joins.clear()
	if not _before.is_empty():
		var from := _place_side(_before, left - SIDE_GAP, middle_y, true)
		_joins.append({"from": from - ROAD_OVER, "to": left + ROAD_OVER * 2.0, "y": middle_y, "color": KitColors.face(T.YELLOW)})
	if not _after.is_empty():
		var to := _place_side(_after, left + wide + SIDE_GAP, middle_y, false)
		_joins.append({"from": left + wide - ROAD_OVER * 2.0, "to": to + ROAD_OVER, "y": middle_y, "color": ROAD_LATER})
	_roads.queue_redraw()
	# 最下面：左邊手上的牌，右邊「進場」，中間那句話（或存檔的提醒）。
	enter_button.size = ENTER_SIZE
	enter_button.position = Vector2(area.x - ENTER_SIZE.x, bottom_top + (BOTTOM_HEIGHT - ENTER_SIZE.y) * 0.5)
	var has_middle := buttons.size() > 1 or _notice != null
	var hand_room := enter_button.position.x - RunScreen.GAP_LARGE
	if has_middle:
		hand_room -= ASK_WIDTH + RunScreen.GAP_LARGE
	_place_hand(hand_room, bottom_top)
	var slot_left := _hand.size.x + RunScreen.GAP_LARGE
	var slot_wide := enter_button.position.x - RunScreen.GAP_LARGE - slot_left
	_ask.reset_size()
	# 那句話放在畫面正中間；手上的牌太長擋到了，就改放在牌跟「進場」中間。
	var ask_left := (area.x - _ask.size.x) * 0.5
	if ask_left < slot_left or ask_left + _ask.size.x > slot_left + slot_wide:
		ask_left = slot_left + (slot_wide - _ask.size.x) * 0.5
	_ask.position = Vector2(ask_left, bottom_top + (BOTTOM_HEIGHT - _ask.size.y) * 0.5)
	if _notice != null:
		# 設兩次：會換行的字還沒有寬度時以為自己要很高，第一次只有寬度進得去，重量一次高度才設得下來。
		_notice.position = Vector2(slot_left, bottom_top)
		_notice.size = Vector2(slot_wide, BOTTOM_HEIGHT)
		_notice.update_minimum_size()
		_notice.size = Vector2(slot_wide, BOTTOM_HEIGHT)


## 底下那一層：左右兩邊的小站接到大牌的路（大牌、圓牌是疊在上面的節點）。
func _draw_roads() -> void:
	for join in _joins:
		if join["to"] - join["from"] < RAIL_LINK.y:
			continue
		var rect := Rect2(join["from"], join["y"] - RAIL_LINK.y * 0.5, join["to"] - join["from"], RAIL_LINK.y)
		_roads.draw_rect(rect, KitColors.OUTLINE)
		_roads.draw_rect(rect.grow_individual(0.0, -ROAD_EDGE, 0.0, -ROAD_EDGE), join["color"])


# ---------- 共用的小東西 ----------

## 一列，不收手指。
static func _row(separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", separation)
	return row


## 米白牌上的一段字：一行放得下就一行；放不下就照 width 換行，並把高度先算好（還沒排版時容器量不到換行後多高）。
static func words(text: String, font_size: int, color: Color, width: float) -> Label:
	var label := RunScreen.ink_label(text, font_size, color)
	var one_line := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x + 2.0
	if one_line <= width:
		return label
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	var line_height := FONT.get_height(font_size)
	var wrapped := FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, TextServer.BREAK_GRAPHEME_BOUND | TextServer.BREAK_MANDATORY)
	var lines := maxi(roundi(wrapped.y / line_height), 2)
	label.custom_minimum_size = Vector2(width, ceilf(lines * line_height + (lines - 1) * label.get_theme_constant(&"line_spacing")))
	return label


## 牌上的小標：一塊沒有厚度的色塊加一行字。
static func tag(text: String, fill: Color, ink: Color, font_size := 16) -> Label:
	var made := Kit.label(text, font_size, ink, 0)
	made.add_theme_stylebox_override(&"normal", Kit.flat_box(fill))
	made.size_flags_vertical = SIZE_SHRINK_CENTER
	return made


## 頭像：造型那邊的本來就有圓框；頭目是整個人、新兵只有頭盔，墊一塊圓的，排在一起才一致。
static func make_face(id: StringName, side: float) -> Control:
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


## 進度條上走過的那一步、左邊「剛走過」：綠色的圓牌，中間一個白色的勾。
class Dot:
	extends Control

	func _init(side: float) -> void:
		custom_minimum_size = Vector2.ONE * side
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_horizontal = SIZE_SHRINK_CENTER
		size_flags_vertical = SIZE_SHRINK_CENTER
		z_index = 1

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var depth := side * RunTile.BALL_DEPTH
		var radius := (side - depth) * 0.5 - 1.0
		var center := Vector2(size.x * 0.5, (size.y - depth) * 0.5)
		var middle := Kit.draw_ball(self, center, radius, KitColors.Tone.GREEN, 0.0, depth, side * RunTile.BALL_LIP)
		var u := radius * 0.4
		var stroke := PackedVector2Array([middle + Vector2(-1.2, 0.0) * u, middle + Vector2(-0.3, 0.9) * u, middle + Vector2(1.3, -0.9) * u])
		draw_polyline(stroke, KitColors.OUTLINE, radius * 0.5, true)
		for point in stroke:
			draw_circle(point, radius * 0.25, KitColors.OUTLINE, true, -1.0, true)
		draw_polyline(stroke, KitColors.WHITE, radius * 0.24, true)
		for point in stroke:
			draw_circle(point, radius * 0.12, KitColors.WHITE, true, -1.0, true)


## 進度條上兩顆中間的那段路：深色描邊，走過的是黃的。兩頭多畫一點，壓到圓牌底下（圓牌的 z_index 比它高）。
class Link:
	extends Control

	var walked := false

	func _init(is_walked: bool) -> void:
		walked = is_walked
		custom_minimum_size = RunMap.RAIL_LINK
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _draw() -> void:
		var rect := Rect2(-RunMap.ROAD_OVER, 0.0, size.x + RunMap.ROAD_OVER * 2.0, size.y)
		draw_rect(rect, KitColors.OUTLINE)
		draw_rect(rect.grow_individual(0.0, -RunMap.ROAD_EDGE, 0.0, -RunMap.ROAD_EDGE), KitColors.face(KitColors.Tone.YELLOW) if walked else RunMap.ROAD_LATER)


## 一站的大牌，畫法照選牌頁的牌框（KitCard）：米白的色塊，上半是這一站的顏色加放射線，放站的圓牌與左上、右上的小標；
## 下半是站名與這一站的內容（對手、規則、拿得到什麼；商人的價目；怪事遇到誰；休息補多少）。
## picked 外面多一圈亮邊；dimmed 變暗（沒選的另一張）；hinted 圓牌外面一圈亮邊（還沒選、可以點）。
## 只管長相：要能點，外面在它上面疊按鈕。大小由 arrange() 給，含底下的厚度。
class StationCard:
	extends Control

	const RADIUS := Kit.BIG_RADIUS
	const BORDER := Kit.BIG_BORDER
	const DEPTH := Kit.BIG_DEPTH
	const LIP := Kit.BIG_LIP
	const RING := 7.0
	const RING_EDGE := 5.0
	const DIM := Color(0.6, 0.58, 0.68)
	## 牌頭：最高、最矮多高；底色（要打、不用打、頭目）；放射線幾道、多亮、中心在哪。
	const ART := 126.0
	const ART_MIN := 88.0
	const ART_FIGHT := Color("ff6a4d")
	const ART_CALM := Color("27c4b8")
	const ART_BOSS := Color("c9252b")
	const RAYS := 18
	const RAY_ALPHA := 0.15
	const RAY_CENTER := Vector2(0.5, 0.6)
	## 牌頭的圓牌：最大多大、上下至少留多少；頭目的大一級，頭會超出圓牌上緣（邊長的幾倍）。
	const BALL := 88.0
	const BALL_ROOM := 24.0
	const BOSS_BALL := 100.0
	const BOSS_HEAD := 0.2
	const BOSS_BOTTOM := 4.0
	const TAG_INSET := 10.0
	## 牌身：字離描邊左右多遠、上下多遠；每一塊隔多遠（放不下時用小的那個）。
	const BODY_SIDE := 12.0
	const BODY_PAD := 6.0
	const BODY_GAP := 8
	const BODY_GAP_TIGHT := 4
	const BODY_WIDTH := RunMap.CARD_WIDTH - (BORDER + BODY_SIDE) * 2.0
	const NAME_FONT_SIZE := 34
	const LINE_FONT_SIZE := 18
	const TAG_FONT_SIZE := 16
	const TAG_FONT_SMALL := 14
	## 小標的字離小標外緣多遠（Kit.flat_box 的描邊加內距）。
	const TAG_EDGE := 15.0
	const RULE_ICON := 26.0
	## 對手的頭像與那一格多寬；超過 FOES_ROOMY 種用小一級的，一排才放得下。
	const FOES_ROOMY := 4
	const FACE := 52.0
	const FACE_CELL := 60.0
	const FACE_SMALL := 44.0
	const FACE_CELL_SMALL := 52.0
	const FOE_FONT_SIZE := 16
	const GOODS_WIDTH := 250.0
	const GOODS_ROW := 28.0
	const GOODS_FONT_SIZE := 19
	const REST_BAR := Vector2(200.0, 30.0)

	var picked := false:
		set(value):
			picked = value
			_box.ring = RING if value else 0.0
			_box.ring_edge = RING_EDGE if value else 0.0
			z_index = 1 if value else 0
			queue_redraw()
	var dimmed := false:
		set(value):
			dimmed = value
			modulate = DIM if value else Color.WHITE
	var hinted := false:
		set(value):
			hinted = value
			_tile.selected = value

	var _stop: Dictionary
	var _max_hp := 1
	var _box: KitBox
	var _hero := StyleBoxFlat.new()
	var _rays: Array[PackedVector2Array] = []
	var _art := ART
	var _tile: RunTile
	var _left_tag: Label
	var _right_tag: Label
	var _body: VBoxContainer

	func _init(stop: Dictionary, max_hp: int) -> void:
		_stop = stop
		_max_hp = max_hp
		mouse_filter = MOUSE_FILTER_IGNORE
		_box = Kit.box(KitColors.Tone.CREAM, RADIUS, DEPTH, LIP, BORDER)
		_hero.bg_color = ART_BOSS if stop["boss"] else (ART_FIGHT if stop["fight"] else ART_CALM)
		_hero.corner_radius_top_left = roundi(RADIUS - BORDER)
		_hero.corner_radius_top_right = roundi(RADIUS - BORDER)
		_hero.corner_detail = 12
		_tile = RunTile.create(RunTile.Show.STATION, stop["id"], Vector2.ONE * BALL)
		_tile.tone = KitColors.Tone.RED if stop["boss"] else KitColors.Tone.YELLOW
		# 硬仗、打倒過都寫在右上的小標，圓牌角落就不再放小牌。
		_tile.no_badges = true
		add_child(_tile)
		_left_tag = RunMap.tag(stop["tag"], KitColors.face(KitColors.Tone.RED if stop["fight"] else KitColors.Tone.GREEN), KitColors.WHITE, TAG_FONT_SIZE)
		add_child(_left_tag)
		var right := ""
		if stop["beaten"]:
			right = "打倒過"
		elif stop["boss"]:
			right = "頭目"
		elif stop["hard"] and stop["name"] != "硬仗":
			right = "硬仗"
		_right_tag = RunMap.tag(right, KitColors.shade(KitColors.Tone.GREEN) if stop["beaten"] else KitColors.OUTLINE, KitColors.WHITE, TAG_FONT_SIZE)
		_right_tag.visible = not right.is_empty()
		add_child(_right_tag)
		_body = VBoxContainer.new()
		_body.mouse_filter = MOUSE_FILTER_IGNORE
		_body.alignment = BoxContainer.ALIGNMENT_CENTER
		_body.add_theme_constant_override(&"separation", BODY_GAP)
		add_child(_body)
		_fill()

	## 牌身的內容現在要多高（每一塊隔 gap）。
	func body_height(gap := BODY_GAP) -> float:
		_body.add_theme_constant_override(&"separation", gap)
		return _body.get_combined_minimum_size().y

	## 牌面高 face_height、牌身要 need 這麼高的時候，牌頭可以多高。
	static func art_for(face_height: float, need: float) -> float:
		return clampf(face_height - BORDER * 3.0 - LIP - BODY_PAD * 2.0 - need, ART_MIN, ART)

	## 擺成這個大小（含底下的厚度），牌頭 art 這麼高。牌頭縮到最矮還放不下，牌身每一塊改隔近一點。
	func arrange(card_size: Vector2, art: float) -> void:
		custom_minimum_size = card_size
		size = card_size
		_art = art
		var face_height := card_size.y - DEPTH
		var inner := _hero_rect()
		_rays = _make_rays(inner)
		var body_top := inner.end.y + BORDER + BODY_PAD
		var body_room := face_height - BORDER - LIP - BODY_PAD - body_top
		var tight := body_height() > body_room + 0.5
		_body.add_theme_constant_override(&"separation", BODY_GAP_TIGHT if tight else BODY_GAP)
		_body.position = Vector2(BORDER + BODY_SIDE, body_top)
		_body.size = Vector2(BODY_WIDTH, body_room)
		var side := minf(BALL, art - BALL_ROOM)
		var top := inner.position.y + (art - side) * 0.5 + 2.0
		if _stop["boss"]:
			side = minf(BOSS_BALL, (art - BOSS_BOTTOM - TAG_INSET * 0.5) / (1.0 + BOSS_HEAD))
			top = inner.end.y - BOSS_BOTTOM - side
		_tile.custom_minimum_size = Vector2.ONE * side
		_tile.size = Vector2.ONE * side
		_tile.position = Vector2((card_size.x - side) * 0.5, top)
		_left_tag.reset_size()
		_left_tag.position = inner.position + Vector2.ONE * TAG_INSET
		_right_tag.reset_size()
		_right_tag.position = Vector2(inner.end.x - TAG_INSET - _right_tag.size.x, inner.position.y + TAG_INSET)
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_box, Rect2(Vector2.ZERO, size))
		var inner := _hero_rect()
		draw_style_box(_hero, inner)
		var white := Color(1.0, 1.0, 1.0, RAY_ALPHA)
		for ray in _rays:
			draw_colored_polygon(ray, white)
		draw_rect(Rect2(inner.position.x, inner.end.y, inner.size.x, BORDER), KitColors.OUTLINE)

	## 牌頭那一塊（描邊以內）。
	func _hero_rect() -> Rect2:
		return Rect2(Vector2.ONE * BORDER, Vector2(size.x - BORDER * 2.0, _art))

	## 從 RAY_CENTER 往外的放射線，剪在牌頭那一塊（上面兩個圓角）裡面。跟 KitCard 同一個畫法。
	func _make_rays(inner: Rect2) -> Array[PackedVector2Array]:
		var corner := RADIUS - BORDER
		var shape := PackedVector2Array([inner.end, Vector2(inner.position.x, inner.end.y)])
		for i in 9:
			shape.append(inner.position + Vector2(corner, corner) + Vector2.from_angle(PI + PI * 0.5 * i / 8.0) * corner)
		for i in 9:
			shape.append(Vector2(inner.end.x - corner, inner.position.y + corner) + Vector2.from_angle(-PI * 0.5 + PI * 0.5 * i / 8.0) * corner)
		var center := inner.position + inner.size * RAY_CENTER
		var reach := inner.size.length()
		var step := TAU / (RAYS * 2.0)
		var made: Array[PackedVector2Array] = []
		for i in RAYS:
			var from := -PI * 0.5 + step * 2.0 * i
			var wedge := PackedVector2Array([center, center + Vector2.from_angle(from) * reach, center + Vector2.from_angle(from + step) * reach])
			for piece in Geometry2D.intersect_polygons(wedge, shape):
				if not Geometry2D.triangulate_polygon(piece).is_empty():
					made.append(piece)
		return made

	# ---------- 牌身 ----------

	func _fill() -> void:
		var title := RunScreen.ink_label(_stop["name"], NAME_FONT_SIZE)
		title.add_theme_font_override(&"font", Kit.spaced_font(1))
		_body.add_child(title)
		if not (_stop["goods"] as Array).is_empty():
			_fill_shop()
		elif not (_stop["event"] as Dictionary).is_empty():
			_fill_event()
		elif not (_stop["rest"] as Dictionary).is_empty():
			_fill_rest()
		else:
			_fill_fight()

	## 要打的站：對手是誰、規則一句話、贏了拿什麼。
	func _fill_fight() -> void:
		var foes: Array = _stop["foes"]
		if not foes.is_empty():
			_body.add_child(_make_foes(foes))
		var icons: Array[Control] = []
		for icon in RunTile.hazard_icons(_stop["entry"]):
			icons.append(RunTile.drawn(icon, RULE_ICON))
		_add_rule(icons, _stop["rule"])
		_add_tags(_stop["gains"])

	## 商人：手上有幾個頭盔、賣哪幾樣各多少。買不起的字是淡的。
	func _fill_shop() -> void:
		_add_rule([RunScreen.picture(RunTile.HELMET, Vector2.ONE * RULE_ICON)], _stop["rule"])
		var list := VBoxContainer.new()
		list.mouse_filter = MOUSE_FILTER_IGNORE
		list.add_theme_constant_override(&"separation", 0)
		list.custom_minimum_size.x = GOODS_WIDTH
		list.size_flags_horizontal = SIZE_SHRINK_CENTER
		for good: Dictionary in _stop["goods"]:
			var ink := KitColors.OUTLINE if good["can_pay"] else RunScreen.INK_SUB
			var row := RunMap._row(RunScreen.GAP_SMALL)
			row.custom_minimum_size.y = GOODS_ROW
			var item := RunScreen.ink_label(good["name"], GOODS_FONT_SIZE, ink)
			item.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			item.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(item)
			row.add_child(RunScreen.picture(RunTile.HELMET, Vector2.ONE * (GOODS_ROW - 4.0)))
			row.add_child(RunScreen.ink_label(good["price"], GOODS_FONT_SIZE, ink))
			list.add_child(row)
		_body.add_child(list)

	## 怪事：這一趟遇到誰、他要幹嘛、可以選哪兩個。
	func _fill_event() -> void:
		var event: Dictionary = _stop["event"]
		var who := RunMap._row(RunScreen.GAP_SMALL)
		who.size_flags_horizontal = SIZE_SHRINK_CENTER
		who.add_child(RunScreen.ink_label("遇到", LINE_FONT_SIZE, RunScreen.INK_SUB))
		who.add_child(RunScreen.ink_label(event["name"], 24))
		_body.add_child(who)
		_body.add_child(RunMap.words(event["line"], LINE_FONT_SIZE, KitColors.CARD_TEXT, BODY_WIDTH))
		var options := RunMap._row(RunScreen.GAP_SMALL)
		options.size_flags_horizontal = SIZE_SHRINK_CENTER
		options.add_child(RunScreen.ink_label("可以選", TAG_FONT_SIZE, RunScreen.INK_SUB))
		for option: String in event["options"]:
			options.add_child(RunMap.tag(option, KitColors.WHITE, KitColors.OUTLINE, TAG_FONT_SIZE))
		_body.add_child(options)

	## 休息：現在的血、休息後的血、補多少。
	func _fill_rest() -> void:
		var rest: Dictionary = _stop["rest"]
		_add_rule([RunTile.drawn(&"heart", RULE_ICON)], _stop["rule"])
		for line: Array in [["現在", rest["hp"], -1], ["休息後", rest["after"], rest["hp"]]]:
			var row := RunMap._row(RunScreen.GAP_SMALL)
			row.size_flags_horizontal = SIZE_SHRINK_CENTER
			var words := RunScreen.ink_label(line[0], LINE_FONT_SIZE, RunScreen.INK_SUB)
			words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			words.custom_minimum_size.x = 58.0
			row.add_child(words)
			var bar := RunHpBar.create(line[1], _max_hp, REST_BAR, 18, line[2])
			bar.size_flags_vertical = SIZE_SHRINK_CENTER
			row.add_child(bar)
			_body.add_child(row)
		_add_tags(_stop["gains"])

	## 對手的頭像排一排，同一種寫 ×幾。超過四種頭像用小一級的，才排得進一排；名字的字不縮。
	func _make_foes(foes: Array) -> Control:
		var roomy := foes.size() <= FOES_ROOMY
		var row := RunMap._row(RunScreen.GAP if roomy else 4)
		row.size_flags_horizontal = SIZE_SHRINK_CENTER
		for foe: Dictionary in foes:
			var box := VBoxContainer.new()
			box.mouse_filter = MOUSE_FILTER_IGNORE
			box.add_theme_constant_override(&"separation", 2)
			row.add_child(box)
			box.add_child(RunMap.make_face(foe["id"], FACE if roomy else FACE_SMALL))
			var count: int = foe["count"]
			var words := RunScreen.ink_label(str(foe["name"]) + (" ×%d" % count if count > 1 else ""), FOE_FONT_SIZE)
			words.custom_minimum_size.x = FACE_CELL if roomy else FACE_CELL_SMALL
			box.add_child(words)
		return row

	## 一句話，前面放圖示（可以沒有）。太長會換行。
	func _add_rule(icons: Array[Control], text: String) -> void:
		var row := RunMap._row(RunScreen.GAP_SMALL)
		row.size_flags_horizontal = SIZE_SHRINK_CENTER
		for icon in icons:
			row.add_child(icon)
		row.add_child(RunMap.words(text, LINE_FONT_SIZE, KitColors.CARD_TEXT, BODY_WIDTH - icons.size() * (RULE_ICON + RunScreen.GAP_SMALL)))
		_body.add_child(row)

	## 一排白色的小標（贏了拿什麼）。一排放不下就用小一級的字。
	func _add_tags(texts: Array) -> void:
		if texts.is_empty():
			return
		var row := RunMap._row(RunScreen.GAP_SMALL)
		row.size_flags_horizontal = SIZE_SHRINK_CENTER
		var font_size := TAG_FONT_SIZE
		var wide := RunScreen.GAP_SMALL * (texts.size() - 1.0)
		for text: String in texts:
			wide += RunMap.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x + TAG_EDGE * 2.0
		if wide > BODY_WIDTH:
			font_size = TAG_FONT_SMALL
		for text: String in texts:
			row.add_child(RunMap.tag(text, KitColors.WHITE, KitColors.OUTLINE, font_size))
		_body.add_child(row)
