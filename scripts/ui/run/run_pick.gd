class_name RunPick
extends Control
## 打贏之後三張牌選一張：點一張會放大，再按「拿走」才算；點別張就換。下面看得到手上已經有的牌。
## 稀有度看整張牌的底色與左上角的寶石（一顆普通、兩顆稀有、三顆傳說），派別的記號在右上角。

signal card_picked(id: StringName)

const CARD_SIZE := Vector2(336.0, 412.0)
const ART_HEIGHT := 184.0
const CARD_GAP := 36.0
const GROW := 1.06
const GROW_TIME := 0.14
const BOTTOM_HEIGHT := 96.0
## 整張牌染什麼色（乘在石板上）。
const TINTS: Dictionary[RunData.Rarity, Color] = {
	RunData.Rarity.COMMON: Color(0.93, 0.88, 0.8),
	RunData.Rarity.RARE: Color(0.56, 0.8, 1.12),
	RunData.Rarity.LEGEND: Color(1.2, 0.82, 0.3),
}
const UNPICKED := Color(0.62, 0.6, 0.6)

var progress: RunProgress
## 牌的 id → 按鈕。
var buttons: Dictionary[StringName, TouchButton] = {}
var take_button: TouchButton
## 現在放大的那張；空的是還沒點。
var selected := &""

var _cards: Dictionary[StringName, Control] = {}


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	add_child(column)
	RunScreen.keep_safe(self, column)
	column.add_child(_make_top())
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", int(CARD_GAP))
	column.add_child(row)
	for id in progress.offer:
		row.add_child(_make_card(id))
	column.add_child(_make_bottom())
	select(&"")


func select(id: StringName) -> void:
	selected = id
	RunScreen.set_ready_look(take_button, id != &"")
	take_button.text = "點一張牌" if id == &"" else "拿走"
	for other in _cards:
		var card := _cards[other]
		var tween := card.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(card, ^"scale", Vector2.ONE * (GROW if other == id else 1.0), GROW_TIME)
		card.modulate = Color.WHITE if id == &"" or other == id else UNPICKED
		(card.get_node(^"Glow") as Control).visible = other == id


func _make_top() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var left := HBoxContainer.new()
	left.mouse_filter = MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	row.add_child(left)
	var bar := RunHpBar.create(progress.hp, progress.max_hp(), Vector2(250.0, 42.0), 24, progress.hp - progress.healed)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	left.add_child(bar)
	if progress.healed > 0:
		var gain := LeagueStyle.label("補了 %d" % progress.healed, 24, LeagueStyle.GOLD)
		gain.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		left.add_child(gain)
		bar.play.call_deferred()
	row.add_child(LeagueStyle.banner("選一張牌"))
	var right := HBoxContainer.new()
	right.mouse_filter = MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_END
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(RunScreen.helmet_count(progress.helmets, 52.0, 32))
	row.add_child(right)
	return row


func _make_card(id: StringName) -> TouchButton:
	var data := RunData.perk(id)
	var rarity: RunData.Rarity = data["rarity"]
	var button := TouchButton.create("", TouchButton.Look.BARE, CARD_SIZE, 20)
	button.name = "Card_%s" % id
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(select.bind(id))
	buttons[id] = button
	# 放大用裡面這一層：按鈕自己按住時會縮，兩個不要搶同一個縮放。
	var card := Control.new()
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	button.add_child(card)
	_cards[id] = card
	var glow := Panel.new()
	glow.name = "Glow"
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	glow.add_theme_stylebox_override(&"panel", UiStyle.flat(Color("ffe08a"), 18))
	card.add_child(glow)
	glow.position = Vector2.ONE * -6.0
	glow.size = CARD_SIZE + Vector2.ONE * 12.0
	var panel := PanelContainer.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	var style := LeagueStyle.stone(false, 28.0)
	style.modulate_color = TINTS[rarity]
	panel.add_theme_stylebox_override(&"panel", style)
	card.add_child(panel)
	panel.size = CARD_SIZE
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	panel.add_child(inside)
	inside.add_child(_make_marks(data))
	inside.add_child(RunTile.create(RunTile.Show.PERK, id, Vector2(0.0, ART_HEIGHT)))
	var title := LeagueStyle.label(data["name"], 34, LeagueStyle.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inside.add_child(title)
	var line := LeagueStyle.label(data["line"].replace("，", "，\n"), 22, LeagueStyle.INK)
	# 不管一行兩行都留兩行高，三張牌才一樣高。
	line.custom_minimum_size.y = 64.0
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inside.add_child(line)
	return button


## 左上寶石加稀有度，右上派別。
func _make_marks(data: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 6)
	var rarity: RunData.Rarity = data["rarity"]
	var gems := Control.new()
	gems.mouse_filter = MOUSE_FILTER_IGNORE
	gems.custom_minimum_size = Vector2(20.0 * (rarity + 1), 32.0)
	gems.draw.connect(_draw_gems.bind(gems, rarity))
	row.add_child(gems)
	var words := LeagueStyle.label(RunData.RARITY_NAMES[rarity], 22, LeagueStyle.INK, true)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	row.add_child(RunTile.create(RunTile.Show.SCHOOL, data["school"], Vector2(34.0, 32.0)))
	row.add_child(LeagueStyle.label(RunData.SCHOOLS[data["school"]], 22, LeagueStyle.INK))
	return row


func _draw_gems(gems: Control, rarity: RunData.Rarity) -> void:
	for i in rarity + 1:
		var center := Vector2(10.0 + 20.0 * i, 16.0)
		for ring: Array in [[11.0, LeagueStyle.INK], [8.0, RunTile.RARITY_COLORS[rarity]]]:
			var r: float = ring[0]
			gems.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r), center + Vector2(r * 0.8, 0), center + Vector2(0, r), center + Vector2(-r * 0.8, 0),
			]), ring[1])


func _make_bottom() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	var slab := PanelContainer.new()
	slab.mouse_filter = MOUSE_FILTER_IGNORE
	slab.size_flags_horizontal = SIZE_EXPAND_FILL
	slab.custom_minimum_size.y = BOTTOM_HEIGHT
	var style := UiStyle.slab()
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	slab.add_theme_stylebox_override(&"panel", style)
	row.add_child(slab)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	slab.add_child(inside)
	var words := LeagueStyle.label("手上的牌" if not progress.perks.is_empty() else "手上還沒有牌", 22, LeagueStyle.SUB)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inside.add_child(words)
	for id in progress.perks:
		inside.add_child(RunTile.named_perk(id, 64.0, 22))
	take_button = LeagueStyle.button("拿走", true, Vector2(300.0, BOTTOM_HEIGHT), 42)
	take_button.pressed.connect(func() -> void:
		if selected != &"":
			card_picked.emit(selected)
	)
	row.add_child(take_button)
	return row
