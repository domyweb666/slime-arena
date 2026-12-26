class_name CareerCard
extends PanelContainer
## 商店的一樣東西：圖、名字、有什麼用、下面一顆鈕（價錢／換上）或一行字（使用中、一直有效、最高級了）。
## 只有那顆鈕按得到，免得滑過去就花掉。

## 買得起、按了價錢；買不起也按了；買過的要換上。
signal buy_pressed
signal poor_pressed
signal use_pressed

const BUTTON_HEIGHT := 56.0
const PIP_SIDE := 12.0
## 卡片裡上下兩行隔多遠：有瀏海的手機兩排卡片要剛好放得下。
const CARD_GAP := 6
const PRICE_ICON := 38.0
## 買不起的價錢、還差幾個的字。
const POOR_COLOR := Color("ff9d86")
const FOOT_IN_USE := {
	CareerData.Kind.SKILL: "使用中", CareerData.Kind.GEAR: "使用中", CareerData.Kind.BOOK: "一直有效", CareerData.Kind.ABILITY: "最高級了",
}

var id := ""
## 沒有鈕的時候是 null。
var button: TouchButton
var foot_label: Label
## 價錢，沒有在賣就是 null。
var price_label: Label

var _icon_side := 80.0


func _init(item_id: String, progress: CareerProgress, icon_side: float) -> void:
	id = item_id
	_icon_side = icon_side
	name = "Card_%s" % id
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	# 一排裡字有長有短，寬度還是平分。
	custom_minimum_size.x = 1.0
	var kind := CareerData.kind(id)
	var entry := CareerData.item(id)
	var full := progress.is_full(id)
	var using := progress.in_use(id) and kind != CareerData.Kind.ABILITY
	var frame := LeagueStyle.stone(using, 18.0)
	# 左右多讓一點，折行的說明才不會壓到金框。
	frame.content_margin_left = 27.0
	frame.content_margin_right = 27.0
	frame.content_margin_top = 22.0
	add_theme_stylebox_override(&"panel", frame)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", CARD_GAP)
	add_child(column)
	column.add_child(LeagueStyle.picture(_icon(kind, entry), Vector2.ONE * icon_side))
	column.add_child(_words(entry["name"], 26, LeagueStyle.INK, true))
	match kind:
		CareerData.Kind.ABILITY:
			_add_ability(column, entry, progress)
		CareerData.Kind.GEAR:
			for line: String in entry["lines"]:
				column.add_child(_words(line, 20, LeagueStyle.RED if "多等" in line or "-3%" in line else LeagueStyle.INK_SUB))
		_:
			var desc := _words(entry["desc"], 20, LeagueStyle.INK_SUB)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(desc)

	var foot: Control
	if using or full and kind == CareerData.Kind.ABILITY:
		foot_label = _words(FOOT_IN_USE[kind], 24, LeagueStyle.RED, true)
		foot_label.custom_minimum_size.y = BUTTON_HEIGHT
		foot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		foot = foot_label
	elif full:
		button = LeagueStyle.button("換上", false, Vector2(0.0, BUTTON_HEIGHT), 26)
		button.pressed.connect(func() -> void: use_pressed.emit())
		foot = button
	else:
		_make_price(progress)
		foot = button
	foot.size_flags_vertical = SIZE_EXPAND | SIZE_SHRINK_END
	column.add_child(foot)


## 價錢鈕：買得起是紅布，買不起是暗的木頭、字變紅。
func _make_price(progress: CareerProgress) -> void:
	var price := CareerData.price(id, progress.bought(id))
	var enough := progress.can_buy(id)
	button = LeagueStyle.button("", enough, Vector2(0.0, BUTTON_HEIGHT), 30)
	# 按鈕自己的圖示會貼在最左邊，所以頭盔跟數字另外排在正中間。
	var middle := HBoxContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	button.add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	middle.offset_bottom = -LeagueStyle.PRESS_DEPTH
	middle.add_child(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * PRICE_ICON))
	price_label = LeagueStyle.label(str(price), 30, LeagueStyle.CREAM if enough else POOR_COLOR, true)
	price_label.add_theme_constant_override(&"outline_size", 6)
	price_label.add_theme_color_override(&"font_outline_color", LeagueStyle.INK)
	middle.add_child(price_label)
	if not enough:
		button.modulate = Color(0.78, 0.74, 0.7)
	button.pressed.connect(func() -> void: (buy_pressed if enough else poor_pressed).emit())


## 現在多少 → 買了變多少，下面一排點是買了幾級。
func _add_ability(column: VBoxContainer, entry: Dictionary, progress: CareerProgress) -> void:
	var stat: StringName = entry["stat"]
	var format := LeagueData.STAT_FORMATS[stat]
	var before: float = progress.player_stats().get(stat)
	var level := progress.bought(id)
	var text := format % before
	if not progress.is_full(id):
		var next := progress.levels.duplicate()
		next[id] = level + 1
		text = "%s → %s" % [format.get_slice(" ", 0) % before, format % float(CareerData.player_stats(next, progress.worn_gear()).get(stat))]
	column.add_child(_words(text, 24, LeagueStyle.INK_SUB, true))
	var pips := HBoxContainer.new()
	pips.mouse_filter = MOUSE_FILTER_IGNORE
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	pips.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	for i in CareerData.most(id):
		var pip := Panel.new()
		pip.mouse_filter = MOUSE_FILTER_IGNORE
		pip.custom_minimum_size = Vector2.ONE * PIP_SIDE
		pip.add_theme_stylebox_override(&"panel", UiStyle.flat(LeagueStyle.RED if i < level else Color(LeagueStyle.INK_SUB, 0.35), int(PIP_SIDE * 0.5)))
		pips.add_child(pip)
	column.add_child(pips)


func _icon(kind: CareerData.Kind, entry: Dictionary) -> Texture2D:
	match kind:
		CareerData.Kind.GEAR:
			return LeagueStyle.gear_icon(entry)
		CareerData.Kind.SKILL:
			# 招式表多了新的、圖還沒畫好，先用大劍的圖。
			return LeagueStyle.card_icon(id if ResourceLoader.exists(LeagueStyle.DIR + "icon_%s.png" % id) else "sword")
	return LeagueStyle.card_icon(id)


func _words(text: String, font_size: int, color: Color, title := false) -> Label:
	var made := LeagueStyle.label(text, font_size, color, title)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return made


## 剛買下來：彈一下、亮一下。
func celebrate() -> void:
	pivot_offset = size * 0.5
	scale = Vector2.ONE * 1.1
	z_index = 1
	var light := Panel.new()
	light.mouse_filter = MOUSE_FILTER_IGNORE
	light.add_theme_stylebox_override(&"panel", UiStyle.flat(Color(LeagueStyle.GOLD, 0.85), 14))
	add_child(light)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, ^"scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(light, ^"modulate:a", 0.0, 0.45)
	tween.chain().tween_callback(light.queue_free)


## 買不起：鈕左右晃一下。
func refuse() -> void:
	var tween := create_tween()
	var rest := button.position.x
	for offset: float in [-8.0, 8.0, -5.0, 5.0, 0.0]:
		tween.tween_property(button, ^"position:x", rest + offset, 0.05)
