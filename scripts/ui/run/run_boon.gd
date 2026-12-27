class_name RunBoon
extends Control
## 打贏瘋牛之後：擺三個跳斬的強化，選一個這一趟帶著。版面跟選牌那一頁（RunPick）同一套：上面一條標題、中間三張大牌。
## 不一樣的地方：每張牌底下各有一顆「拿走」，按了就是它（選牌是先點牌再按拿走；這裡只有三選一、沒有手上的牌要對照）。
## 牌的上半是強化的顏色加那個強化的圖；圖還沒做好之前先放技能書的小圖示（Boons.texture 是 null 時）。
## 另外給別頁用的小牌子 chip()：這一趟帶著哪個強化（路線圖、選牌頁「手上的牌」旁邊）。

signal boon_picked(id: StringName)

const T := KitColors.Tone
const CARD_SIZE := KitCard.CARD_SIZE + Vector2(0.0, KitCard.DEPTH)
const CARD_GAP := 39.0
const TILTS: Array[float] = [-3.0, 0.0, 3.0]
## 從這一頁的上緣算：牌、最下面那一列（按鈕）各在哪。跟選牌頁同一組數字。
const CARD_TOP := 116.0
const BOTTOM_TOP := 564.0
const TAKE_SIZE := Vector2(258.0, 92.0)
const LINE_FONT_SIZE := 21
const NOTE := "這一趟接下來都帶著"
const NOTE_FONT_SIZE := 23
## 還沒有圖時，技能書的小圖示在牌的上半放多大。
const ICON_SIDE := 150.0
## 牌上半的底色：強化的顏色壓暗一點，白色的圖示才跳得出來。
const HERO_DARKEN := 0.18
## 小牌子：預設跟手上的牌的小圖（RunTile.CHIP_SIZE）一樣大；圖跟名字隔多遠。
const CHIP_RADIUS := 12.0
const CHIP_BORDER := 4.3
const CHIP_PAD := 6.0
const CHIP_NAME_GAP := 10

var progress: RunProgress
## 強化的 id → 那張牌底下的「拿走」。
var buttons: Dictionary[StringName, TouchButton] = {}

var _frame: Control
var _cards: Dictionary[StringName, KitCard] = {}
var _title: Control


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame = Control.new()
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_frame)
	var note := Kit.label(NOTE, NOTE_FONT_SIZE)
	note.position = Vector2(0.0, 24.0)
	_frame.add_child(note)
	_title = CenterContainer.new()
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	_title.add_child(Kit.ribbon("選一個強化", T.YELLOW))
	_frame.add_child(_title)
	_title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	var offer := progress.boon_offer()
	for i in offer.size():
		_add_card(offer[i], TILTS[i] if i < TILTS.size() else 0.0)
	_frame.resized.connect(_place)
	RunScreen.keep_safe(self, _frame)
	_place()


## 這一趟帶著的強化：小圖加名字，跟 RunTile.named_perk 同一個樣子，可以直接排在「手上的牌」那一列。沒帶（或不認得）回傳 null。
## chip_size 是小圖那一塊多大；with_name 給 false 就只有圖（那一列太擠的時候）。
static func chip(boon_id: StringName, font_size := 23, on_light := false, chip_size := RunTile.CHIP_SIZE, with_name := true) -> HBoxContainer:
	if not Boons.is_known(boon_id):
		return null
	var row := HBoxContainer.new()
	row.name = "BoonChip"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", CHIP_NAME_GAP)
	var plate := PanelContainer.new()
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	plate.custom_minimum_size = chip_size
	# 那一列比它高的時候不要被拉高（跟旁邊的牌一樣置中）。
	plate.size_flags_vertical = SIZE_SHRINK_CENTER
	plate.add_theme_stylebox_override(&"panel", Kit.flat_box(_hero_color(boon_id), CHIP_RADIUS, CHIP_BORDER, Vector2(CHIP_PAD, CHIP_PAD)))
	var small := Boons.texture(boon_id, true)
	plate.add_child(RunScreen.picture(small if small != null else Boons.icon(boon_id), chip_size - Vector2.ONE * (CHIP_BORDER + CHIP_PAD) * 2.0))
	row.add_child(plate)
	if with_name:
		row.add_child(Kit.label(Boons.display_name(boon_id), font_size, KitColors.OUTLINE if on_light else KitColors.WHITE, 0 if on_light else -1))
	return row


## 三張牌置中排一排，每張牌底下正中間一顆「拿走」。
func _place() -> void:
	var count := buttons.size()
	var wide := CARD_SIZE.x * count + CARD_GAP * (count - 1)
	var left := (_frame.size.x - wide) * 0.5
	var at := 0
	for id in buttons:
		var card_left := left + (CARD_SIZE.x + CARD_GAP) * at
		_cards[id].position = Vector2(card_left, CARD_TOP)
		buttons[id].size = TAKE_SIZE
		buttons[id].position = Vector2(card_left + (CARD_SIZE.x - TAKE_SIZE.x) * 0.5, BOTTOM_TOP)
		at += 1


func _add_card(id: StringName, tilt: float) -> void:
	# 逗號後面換行，一句話才不會斷在奇怪的地方。
	var card := Kit.card(RunData.Rarity.LEGEND, Boons.display_name(id), Boons.description(id).replace("，", "，\n"), "強化", "")
	card.name = "Card_%s" % id
	card.art_fills_hero = true
	card.set_line_font_size(LINE_FONT_SIZE)
	card.rotation_degrees = tilt
	_frame.add_child(card)
	_cards[id] = card
	_add_art(card.art, id)
	var take := Kit.button("拿走", T.GREEN, TAKE_SIZE, 40)
	take.name = "Take_%s" % id
	take.pressed.connect(func() -> void: boon_picked.emit(id))
	_frame.add_child(take)
	buttons[id] = take


## 牌的上半：強化的顏色鋪滿（上面兩個角跟著牌框是圓的），上面放圖；圖還沒有就放技能書的小圖示。
func _add_art(art: Control, id: StringName) -> void:
	var corner := roundi(KitCard.RADIUS - KitCard.BORDER)
	var shape := StyleBoxFlat.new()
	shape.bg_color = _hero_color(id)
	shape.corner_radius_top_left = corner
	shape.corner_radius_top_right = corner
	shape.corner_detail = 12
	var mask := Panel.new()
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	mask.add_theme_stylebox_override(&"panel", shape)
	art.add_child(mask)
	mask.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var texture := Boons.texture(id)
	var shot := TextureRect.new()
	shot.mouse_filter = MOUSE_FILTER_IGNORE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mask.add_child(shot)
	if texture != null:
		shot.texture = texture
		shot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		return
	shot.texture = Boons.icon(id)
	# 正中間、往下讓一點（左上有「強化」那個小標籤）。
	var lift := KitCard.TAG_HEIGHT * 0.4
	shot.set_anchors_preset(PRESET_CENTER)
	shot.offset_left = -ICON_SIDE * 0.5
	shot.offset_right = ICON_SIDE * 0.5
	shot.offset_top = -ICON_SIDE * 0.5 + lift
	shot.offset_bottom = ICON_SIDE * 0.5 + lift


static func _hero_color(boon_id: StringName) -> Color:
	return Boons.color(boon_id).darkened(HERO_DARKEN)
