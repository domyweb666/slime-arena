class_name RunPick
extends Control
## 打贏之後三張牌選一張：點一張會放大、外面多一圈亮邊，另外兩張變暗；再按「拿走」才算，點別張就換。
## 牌的上半是烘好的牌面圖（真的角色在出這一招），底是稀有度的顏色加放射線；下半是牌名與一句說明。
## 左上是走到第幾站，最下面一列是手上已經有的牌與這一趟帶的強化（跟路線圖同一種大小，RunTile.hand）。
## 右上是剛打贏的那一場拿到的成就（有才放，show_fresh）。
## 樣子照 .uiux/介面重做-2026-12-27/B-選牌.png（新介面 Kit），位置是樣張的數字換算過來的。

signal card_picked(id: StringName)

const T := KitColors.Tone
## 牌多大（含底下的厚度）、牌跟牌隔多遠、左右兩張歪幾度。
const CARD_SIZE := KitCard.CARD_SIZE + Vector2(0.0, KitCard.DEPTH)
const CARD_GAP := 39.0
const TILTS: Array[float] = [-3.0, 0.0, 3.0]
const GROW_TIME := 0.14
## 從這一頁的上緣算：牌、最下面那一列（按鈕）各在哪。
const CARD_TOP := 116.0
const BOTTOM_TOP := 564.0
const TAKE_SIZE := Vector2(258.0, 92.0)
## 手上的牌那一列跟「拿走」至少隔多遠。
const HAND_GAP := 20.0
## 左上第幾站的圓點：多大、描邊多粗、底下的厚度、彼此隔多遠。
const DOT_SIDE := 27.0
const DOT_EDGE := 4.3
const DOT_DEPTH := 3.7
const DOT_GAP := 7.0
## 說明那一行的字級：比牌框預設的小一級，最長的一句（十二個字）才不會被拆成兩行。
const LINE_FONT_SIZE := 21
## 右上剛拿到的成就：離這一頁上緣多遠、圓牌多大、最多列幾個（再多就寫「還有 N 個」）、小字與成就名字多大。
const FRESH_TOP := 6.0
const FRESH_BADGE_SIDE := 46.0
const FRESH_MOST := 2
const FRESH_HEAD_SIZE := 20
const FRESH_NAME_SIZE := 23

var progress: RunProgress
## 牌的 id → 按鈕。
var buttons: Dictionary[StringName, TouchButton] = {}
var take_button: TouchButton
## 現在放大的那張；空的是還沒點。
var selected := &""

var _frame: Control
var _cards: Dictionary[StringName, KitCard] = {}
var _tilts: Dictionary[StringName, float] = {}
var _title: Control
var _hand: Control
var _hand_width := -1.0
var _fresh: Control


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame = Control.new()
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_frame)
	_frame.add_child(_make_steps())
	_title = CenterContainer.new()
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	_title.add_child(Kit.ribbon("選一張牌"))
	_frame.add_child(_title)
	_title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	for i in progress.offer.size():
		_frame.add_child(_make_card(progress.offer[i], TILTS[i] if i < TILTS.size() else 0.0))
	take_button = Kit.button("拿走", T.GREEN, TAKE_SIZE, 40)
	take_button.pressed.connect(func() -> void:
		if selected != &"":
			card_picked.emit(selected)
	)
	_frame.add_child(take_button)
	_frame.resized.connect(_place)
	RunScreen.keep_safe(self, _frame)
	_place()
	select(&"")


func select(id: StringName) -> void:
	if id != &"" and id != selected:
		Sfx.play(&"card_pick")
	selected = id
	take_button.disabled = id == &""
	take_button.text = "點一張牌" if id == &"" else "拿走"
	for other in _cards:
		var card := _cards[other]
		var was := card.scale
		card.selected = other == id
		card.dimmed = id != &"" and other != id
		card.rotation_degrees = 0.0 if other == id else _tilts[other]
		# 牌框自己是直接跳到新的大小，這裡補一小段彈一下。
		var now := card.scale
		if not was.is_equal_approx(now):
			card.scale = was
			card.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(card, ^"scale", now, GROW_TIME)


## 三張牌置中排一排，手上的牌對齊第一張的左邊，「拿走」對齊最後一張的右邊。
func _place() -> void:
	var count := buttons.size()
	var wide := CARD_SIZE.x * count + CARD_GAP * (count - 1)
	var left := (_frame.size.x - wide) * 0.5
	var at := 0
	for id in buttons:
		buttons[id].position = Vector2(left + (CARD_SIZE.x + CARD_GAP) * at, CARD_TOP)
		buttons[id].size = CARD_SIZE
		at += 1
	take_button.size = TAKE_SIZE
	take_button.position = Vector2(left + wide - TAKE_SIZE.x, BOTTOM_TOP)
	# 手上的牌：寬度變了就重排一次（放不放得下名字要看寬度）。牌不到三張時那一排太窄，改從頁面左邊排起。
	var hand_left := left if count >= RunData.OFFER_COUNT else 0.0
	var hand_width := take_button.position.x - HAND_GAP - hand_left
	if not is_equal_approx(_hand_width, hand_width):
		_hand_width = hand_width
		if _hand != null:
			_frame.remove_child(_hand)
			_hand.queue_free()
		_hand = RunTile.hand(progress.perks, hand_width, "手上還沒有牌", progress.boons)
		_frame.add_child(_hand)
	_hand.reset_size()
	_hand.position = Vector2(hand_left, BOTTOM_TOP + (TAKE_SIZE.y - _hand.size.y) * 0.5)
	if _fresh != null:
		_fresh.reset_size()
		_fresh.position = Vector2(_frame.size.x - _fresh.size.x, FRESH_TOP)


## 右上放剛打贏的那一場拿到的成就：一行「拿到 N 個成就」，下面一個一個圓牌加名字（跟結算頁同一種圓牌）。
## entries 是 Achievements.LIST 的那幾行；一頁只放一次。
func show_fresh(entries: Array[Dictionary]) -> void:
	assert(_fresh == null and not entries.is_empty(), "剛拿到的成就一頁只放一次，而且要有東西")
	var column := VBoxContainer.new()
	column.name = "Fresh"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	var head := Kit.label("拿到 %d 個成就" % entries.size(), FRESH_HEAD_SIZE, KitColors.SUB_TEXT)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(head)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", RunScreen.GAP)
	column.add_child(row)
	for entry in entries.slice(0, FRESH_MOST):
		var got := HBoxContainer.new()
		got.name = "Got_%s" % entry["id"]
		got.mouse_filter = MOUSE_FILTER_IGNORE
		got.add_theme_constant_override(&"separation", RunScreen.GAP_SMALL)
		got.add_child(AchievementBadge.make(entry, true, FRESH_BADGE_SIDE))
		got.add_child(Kit.label(entry["name"], FRESH_NAME_SIZE))
		row.add_child(got)
	if entries.size() > FRESH_MOST:
		row.add_child(Kit.label("還有 %d 個" % (entries.size() - FRESH_MOST), FRESH_HEAD_SIZE, KitColors.SUB_TEXT))
	_fresh = column
	_frame.add_child(column)
	_place()


## 左上：這一大關一步一顆圓點（走過的亮起來），底下一行「第幾大關　第幾站／共幾站」。
## 分兩行：排成一行在 16:9 會伸到中間的標題緞帶底下。
func _make_steps() -> Control:
	var row := VBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 2)
	row.position = Vector2(0.0, 20.0)
	# 剛走完的那一站在第幾大關、是那一大關的第幾步。
	var walked := maxi(progress.path.size(), 1)
	var done := RunData.step_at(walked)
	var steps := RunData.STEPS_PER_ACT
	var dots := Control.new()
	dots.mouse_filter = MOUSE_FILTER_IGNORE
	dots.custom_minimum_size = Vector2(DOT_SIDE * steps + DOT_GAP * (steps - 1), DOT_SIDE + DOT_DEPTH)
	dots.size_flags_horizontal = SIZE_SHRINK_BEGIN
	dots.draw.connect(_draw_dots.bind(dots, done))
	row.add_child(dots)
	var words := Kit.label("%s　第 %d 站／共 %d 站" % [RunData.ACT_NAMES[RunData.act_at(walked)], done, steps], 23)
	words.size_flags_horizontal = SIZE_SHRINK_BEGIN
	row.add_child(words)
	return row


func _draw_dots(dots: Control, done: int) -> void:
	var radius := DOT_SIDE * 0.5
	for i in RunData.STEPS_PER_ACT:
		var center := Vector2(radius + (DOT_SIDE + DOT_GAP) * i, radius)
		dots.draw_circle(center + Vector2(0.0, DOT_DEPTH), radius, KitColors.OUTLINE, true, -1.0, true)
		dots.draw_circle(center, radius, KitColors.OUTLINE, true, -1.0, true)
		var inner := radius - DOT_EDGE
		if i >= done:
			dots.draw_circle(center, inner, KitColors.SLOT, true, -1.0, true)
			continue
		# 亮的：下面一彎深一點的黃，上面是亮黃（往上錯開一點的同一個圓，只留跟原本重疊的那一塊）。
		dots.draw_circle(center, inner, KitColors.PIP_SHADE, true, -1.0, true)
		var lift := inner * 0.5
		var from := asin(lift * 0.5 / inner)
		var face := PackedVector2Array()
		for step in 13:
			face.append(center - Vector2(0.0, lift) + Vector2.from_angle(lerpf(from, PI - from, step / 12.0)) * inner)
		for step in range(1, 12):
			face.append(center + Vector2.from_angle(lerpf(PI + from, TAU - from, step / 12.0)) * inner)
		dots.draw_colored_polygon(face, KitColors.PIP)


func _make_card(id: StringName, tilt: float) -> TouchButton:
	var data := RunData.perk(id)
	var rarity: RunData.Rarity = data["rarity"]
	var button := TouchButton.create("", TouchButton.Look.BARE, CARD_SIZE, 20)
	button.name = "Card_%s" % id
	button.pressed.connect(select.bind(id))
	buttons[id] = button
	# 逗號後面換行，一句話才不會斷在奇怪的地方。
	var card := Kit.card(rarity, data["name"], data["line"].replace("，", "，\n"), RunData.RARITY_NAMES[rarity], RunData.SCHOOLS[data["school"]])
	card.art_fills_hero = true
	card.set_line_font_size(LINE_FONT_SIZE)
	card.rotation_degrees = tilt
	button.add_child(card)
	_cards[id] = card
	_tilts[id] = tilt
	add_art(card.art, id)
	return button


## 牌面圖鋪滿牌的上半塊；上面兩個角跟著牌框是圓的，超出去的切掉。商人頁賣的牌也用這個。
static func add_art(art: Control, id: StringName) -> void:
	var texture := RunTile.perk_texture(id)
	if texture == null:
		return
	var mask := art_mask(art, KitColors.WHITE, false)
	var shot := TextureRect.new()
	shot.texture = texture
	shot.mouse_filter = MOUSE_FILTER_IGNORE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mask.add_child(shot)
	shot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## 鋪滿牌上半塊的一塊遮罩（上面兩個角跟著牌框是圓的），放進去的東西超出去會被切掉。shown 是遮罩自己要不要畫出來（fill 那個顏色的底）。
static func art_mask(art: Control, fill: Color, shown: bool) -> Panel:
	var corner := roundi(KitCard.RADIUS - KitCard.BORDER)
	var shape := StyleBoxFlat.new()
	shape.bg_color = fill
	shape.corner_radius_top_left = corner
	shape.corner_radius_top_right = corner
	shape.corner_detail = 12
	var mask := Panel.new()
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW if shown else CanvasItem.CLIP_CHILDREN_ONLY
	mask.add_theme_stylebox_override(&"panel", shape)
	art.add_child(mask)
	mask.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return mask
