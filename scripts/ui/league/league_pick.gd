class_name LeaguePick
extends Control
## 贏了選卡（三選一）、升級選裝備（二選一）。點一張先看清楚，再按「就選這個」才算數，免得手滑選錯。

signal picked(id: String)

const CARD_HEIGHT := 408.0
const CARD_WIDTH := 292.0
const GEAR_WIDTH := 380.0
const ICON_SIDE := 128.0
const TOP := 128.0
const CONFIRM_SIZE := Vector2(340.0, 84.0)
## 沒選到的往下放一點，選到的抬起來。
const LIFT := 8.0
const BOOK_TAG := "招式"

var option_buttons: Dictionary[String, TouchButton] = {}
var confirm_button: TouchButton
var chosen := ""

var _progress: LeagueProgress
var _entries: Array[Dictionary] = []
var _title: Label
var _hint: Label


## 選卡就給空的 slot，選裝備給是哪一格。
func _init(progress: LeagueProgress, slot := "") -> void:
	_progress = progress
	if slot.is_empty():
		for id in progress.offered:
			_entries.append(LeagueData.card(id))
		_title = LeagueStyle.banner("贏了！選一張卡")
	else:
		_entries.assign(LeagueData.gear_choices(slot))
		_title = LeagueStyle.banner("升級了！選一件%s" % LeagueData.SLOT_NAMES[slot])


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_title)
	for entry in _entries:
		var option := _make_option(entry)
		option.pressed.connect(_choose.bind(entry["id"]))
		add_child(option)
		option_buttons[entry["id"]] = option
	_hint = LeagueStyle.label("點一張來看，選好的會一直帶著", 24, LeagueStyle.CREAM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	confirm_button = LeagueStyle.button("就選這個", true, CONFIRM_SIZE, 36)
	confirm_button.name = "ConfirmButton"
	confirm_button.hide()
	confirm_button.pressed.connect(func() -> void: picked.emit(chosen))
	add_child(confirm_button)
	SafeArea.changed.connect(_place)
	_place()


func _choose(id: String) -> void:
	chosen = id
	_hint.hide()
	confirm_button.show()
	_place()


func _make_option(entry: Dictionary) -> TouchButton:
	var is_card := not entry.has("slot")
	var width := CARD_WIDTH if is_card else GEAR_WIDTH
	var option := TouchButton.create("", TouchButton.Look.BARE, Vector2(width, CARD_HEIGHT), 20)
	option.name = "Option_%s" % entry["id"]
	option.size = option.custom_minimum_size
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	option.add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 34)
	var icon := LeagueStyle.card_icon(entry["id"]) if is_card else LeagueStyle.gear_icon(entry)
	column.add_child(LeagueStyle.picture(icon, Vector2.ONE * ICON_SIDE))
	column.add_child(_centered(entry["name"], 27, LeagueStyle.INK, true))
	if is_card:
		var words := _centered(entry["desc"], 20, LeagueStyle.INK_SUB)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(words)
	else:
		for line: String in entry["lines"]:
			column.add_child(_centered(line, 25, LeagueStyle.RED if "多等" in line or "-3%" in line else LeagueStyle.INK_SUB))
	var foot := _foot(entry, is_card)
	foot.size_flags_vertical = SIZE_EXPAND | SIZE_SHRINK_END
	column.add_child(foot)
	return option


## 卡片最下面：數值卡寫「現在幾、選了變幾」，招式卡寫死了也還在；裝備是空的。
func _foot(entry: Dictionary, is_card: bool) -> Label:
	if not is_card:
		return _centered("", 22, LeagueStyle.INK)
	if entry.has("book"):
		return _centered("%s：倒下也還在" % BOOK_TAG, 20, LeagueStyle.RED)
	var stat: StringName = entry["stat"]
	var after_cards := _progress.cards.duplicate()
	after_cards.append(entry["id"])
	var before: float = _progress.player_stats().get(stat)
	var after: float = LeagueData.player_stats(after_cards, _progress.gear).get(stat)
	var format := LeagueData.STAT_FORMATS[stat]
	return _centered("%s → %s" % [format.get_slice(" ", 0) % before, format % after], 26, LeagueStyle.RED, true)


func _centered(text: String, font_size: int, color: Color, title := false) -> Label:
	var made := LeagueStyle.label(text, font_size, color, title)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return made


func _place() -> void:
	var area := SafeArea.rect()
	var middle := area.get_center().x
	_title.reset_size()
	_title.position = Vector2(middle - _title.size.x * 0.5, SafeArea.margin_top(LeagueStyle.MARGIN.y))
	var width := option_buttons.values()[0].size.x as float
	var total := width * _entries.size() + LeagueStyle.GAP_LARGE * (_entries.size() - 1)
	for i in _entries.size():
		var id: String = _entries[i]["id"]
		var option := option_buttons[id]
		var selected := id == chosen
		option.position = Vector2(middle - total * 0.5 + i * (width + LeagueStyle.GAP_LARGE), TOP + (0.0 if selected else LIFT))
		option.add_theme_stylebox_override(&"normal", LeagueStyle.stone(selected))
		option.modulate = Color.WHITE if selected or chosen.is_empty() else Color(0.72, 0.68, 0.64)
	var foot := minf(area.end.y, SafeArea.canvas_size.y - LeagueStyle.MARGIN.y)
	var below := TOP + LIFT + CARD_HEIGHT
	confirm_button.size = CONFIRM_SIZE
	confirm_button.position = Vector2(middle - CONFIRM_SIZE.x * 0.5, below + (foot - below - CONFIRM_SIZE.y) * 0.5)
	_hint.reset_size()
	_hint.position = Vector2(middle - _hint.size.x * 0.5, below + (foot - below - _hint.size.y) * 0.5)
