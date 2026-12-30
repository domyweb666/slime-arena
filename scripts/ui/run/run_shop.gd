class_name RunShop
extends Control
## 商人站：拿手上的頭盔換東西，四樣排一排，每樣只能買一次。版面跟選牌那一頁同一套：上面一條標題、中間一排牌、最下面一列手上的牌。
## 每樣是一張小一號的牌（賣的牌看得到牌面圖與說明；雞腿、戰鼓是色塊畫的圖示），牌底下一顆寫價錢的按鈕，按了就買。
## 買不起的那張變暗、按鈕變灰，牌上寫還差幾個；買過的寫「買了」。買了之後：右上的頭盔數字跳一下、那張牌彈一下、左上換成一句買到什麼，
## 買牌會馬上出現在下面手上的牌，吃雞腿右上的血會補上去。
## 這裡只管畫面：賣什麼、多少錢、買不買得了都問 progress.shop_goods()，買是 progress.buy(id)；要離開就發 closed（RunScreen 會呼叫 progress.leave_shop()）。

signal closed

const T := KitColors.Tone
## 牌縮成原本的幾成（四張要排得進一排）、牌跟牌隔多遠。
const CARD_SCALE := 0.83
const CARD_SIZE := (KitCard.CARD_SIZE + Vector2(0.0, KitCard.DEPTH)) * CARD_SCALE
const CARD_GAP := 24.0
## 從這一頁的上緣算：牌、最下面那一列各在哪。跟選牌頁同一組數字。
const CARD_TOP := 116.0
const BOTTOM_TOP := 564.0
## 價錢鈕：多大、離牌多遠、頭盔圖多大、數字多大。
const BUY_SIZE := Vector2(CARD_SIZE.x, 80.0)
const BUY_GAP := 12.0
const PRICE_HELMET := 44.0
const PRICE_FONT_SIZE := 36
const PRICE_GAP := 8.0
const PRICE_OFF := 0.7
const LEAVE_SIZE := Vector2(258.0, 92.0)
## 手上的牌那一列跟「走了」至少隔多遠。
const HAND_GAP := 20.0
const LINE_FONT_SIZE := 21
## 最上面那一排多高：跟路線圖一樣，右上的血與頭盔才會在同一個位置。
const TOP_HEIGHT := RunMap.TOP_HEIGHT
const NOTE := "用頭盔換東西，每樣只能買一次"
const NOTE_FONT_SIZE := 23
## 牌上的小牌子（買了、還差幾個）：字多大、歪幾度、中心在牌上半的哪裡。
const STAMP_FONT_SIZE := 24
const STAMP_TILT := -5.0
const STAMP_AT := 0.56
## 雞腿、戰鼓那兩張牌：上半的底色、圖示多大。
const ITEM_FILL: Dictionary[StringName, Color] = {&"chicken": Color("16958f"), &"drum": Color("2f3fb5")}
const ITEM_ICON_SIDE := 170.0
## 買了：那張牌彈多大、右上的頭盔跳多大、多久彈回來。
const POP_SCALE := 1.1
const COUNT_POP := 1.35
const POP_TIME := 0.32

var progress: RunProgress
var leave_button: TouchButton
## 商品的 id（RunData.GOODS）→ 那張牌底下的價錢鈕。
var buy_buttons: Dictionary[StringName, KitButton] = {}

var _frame: Control
var _title: Control
var _note: Label
var _status_slot: HBoxContainer
var _cards: Dictionary[StringName, KitCard] = {}
var _stamps: Dictionary[StringName, Label] = {}
var _prices: Dictionary[StringName, int] = {}
var _hand: Control
var _hand_width := -1.0
var _hand_count := -1


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame = Control.new()
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_frame)
	_note = Kit.label(NOTE, NOTE_FONT_SIZE)
	_note.position = Vector2(0.0, 24.0)
	_frame.add_child(_note)
	_title = CenterContainer.new()
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	_title.add_child(Kit.ribbon("商人"))
	_frame.add_child(_title)
	_title.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_status_slot = HBoxContainer.new()
	_status_slot.mouse_filter = MOUSE_FILTER_IGNORE
	_status_slot.alignment = BoxContainer.ALIGNMENT_END
	_status_slot.custom_minimum_size.y = TOP_HEIGHT
	_frame.add_child(_status_slot)
	_status_slot.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	var goods := progress.shop_goods()
	if goods.is_empty():
		push_error("[RunShop] 現在不在商人站，沒有東西可以擺")
	for good in goods:
		_add_good(good)
	leave_button = Kit.button("走了", T.WHITE, LEAVE_SIZE, 40)
	leave_button.pressed.connect(func() -> void: closed.emit())
	_frame.add_child(leave_button)
	_frame.resized.connect(_place)
	RunScreen.keep_safe(self, _frame)
	_show_status(-1)
	_show_goods()


## 補 share 那麼多血（RunData.DROPS 雞腿的 heal），現在實際會補幾滴（滿了就補不進去）。只拿來寫在畫面上，真的補是 progress 在做。
static func heal_now(run: RunProgress, share: float) -> int:
	return mini(roundi(run.max_hp() * share), run.max_hp() - run.hp)


# ---------- 擺 ----------

## 四張牌置中排一排，每張底下一顆價錢鈕；最下面左邊是手上的牌，右邊是「走了」。
func _place() -> void:
	var count := buy_buttons.size()
	var wide := CARD_SIZE.x * count + CARD_GAP * (count - 1)
	var left := (_frame.size.x - wide) * 0.5
	var at := 0
	for id in buy_buttons:
		var card_left := left + (CARD_SIZE.x + CARD_GAP) * at
		# 牌是繞著自己的中心縮小的，位置要補回來，縮小後的左上角才會在這裡。
		_cards[id].position = Vector2(card_left, CARD_TOP) - _cards[id].pivot_offset * (1.0 - CARD_SCALE)
		buy_buttons[id].size = BUY_SIZE
		buy_buttons[id].position = Vector2(card_left, CARD_TOP + CARD_SIZE.y + BUY_GAP)
		var stamp := _stamps[id]
		stamp.reset_size()
		stamp.pivot_offset = stamp.size * 0.5
		stamp.position = Vector2(card_left + (CARD_SIZE.x - stamp.size.x) * 0.5, CARD_TOP + KitCard.HERO_HEIGHT * CARD_SCALE * STAMP_AT - stamp.size.y * 0.5)
		at += 1
	leave_button.size = LEAVE_SIZE
	leave_button.position = Vector2(_frame.size.x - LEAVE_SIZE.x, BOTTOM_TOP)
	# 手上的牌：寬度變了、多了一張就重排一次。
	var hand_width := leave_button.position.x - HAND_GAP
	if not is_equal_approx(_hand_width, hand_width) or _hand_count != progress.perks.size():
		_hand_width = hand_width
		_hand_count = progress.perks.size()
		if _hand != null:
			_frame.remove_child(_hand)
			_hand.queue_free()
		_hand = RunTile.hand(progress.perks, hand_width, "手上還沒有牌", progress.boons)
		_frame.add_child(_hand)
	_hand.reset_size()
	_hand.position = Vector2(0.0, BOTTOM_TOP + (LEAVE_SIZE.y - _hand.size.y) * 0.5)


# ---------- 商品 ----------

func _add_good(good: Dictionary) -> void:
	var id: StringName = good["id"]
	var card := _make_card(good)
	card.name = "Card_%s" % id
	card.scale = Vector2.ONE * CARD_SCALE
	card.art_fills_hero = true
	card.set_line_font_size(LINE_FONT_SIZE)
	_frame.add_child(card)
	_cards[id] = card
	_add_art(card.art, good)
	var stamp := Kit.plate("", T.DARK, STAMP_FONT_SIZE)
	stamp.name = "Stamp_%s" % id
	stamp.rotation_degrees = STAMP_TILT
	stamp.z_index = 1
	_frame.add_child(stamp)
	_stamps[id] = stamp
	var buy := Kit.button("", T.GREEN, BUY_SIZE, PRICE_FONT_SIZE)
	buy.name = "Buy_%s" % id
	buy.pressed.connect(_buy.bind(id))
	buy.draw.connect(_draw_price.bind(buy, id))
	_frame.add_child(buy)
	buy_buttons[id] = buy


## 賣的牌照選牌頁的樣子；雞腿、戰鼓左上寫「道具」；那一格沒牌可賣就是一張空的。
func _make_card(good: Dictionary) -> KitCard:
	var perk: StringName = good["perk"]
	if perk != &"":
		var data := RunData.perk(perk)
		var rarity: RunData.Rarity = data["rarity"]
		# 逗號後面換行，一句話才不會斷在奇怪的地方。
		return Kit.card(rarity, data["name"], data["line"].replace("，", "，\n"), RunData.RARITY_NAMES[rarity], RunData.SCHOOLS[data["school"]])
	if good["empty"]:
		return Kit.card(RunData.Rarity.COMMON, "沒有牌了", "這一種的牌\n你都有了", "", "")
	return Kit.card(RunData.Rarity.COMMON, good["name"], _item_line(good), "道具", "")


## 雞腿、戰鼓那一句說明。雞腿寫現在吃會補幾滴；血是滿的就老實說吃了沒用。
func _item_line(good: Dictionary) -> String:
	var drop := RunData.drop(good["id"])
	if not drop.has("heal"):
		return good["line"]
	var gain := heal_now(progress, drop["heal"])
	return "馬上補 %d 滴血" % gain if gain > 0 else "你的血是滿的，\n現在吃沒有用"


## 牌的上半：賣的牌放牌面圖（還沒有圖就只有稀有度的底色，跟選牌頁一樣）；雞腿、戰鼓是一塊底色加色塊畫的圖示。
func _add_art(art: Control, good: Dictionary) -> void:
	var id: StringName = good["id"]
	if good["perk"] != &"":
		RunPick.add_art(art, good["perk"])
		return
	if not ITEM_FILL.has(id):
		return
	var mask := RunPick.art_mask(art, ITEM_FILL[id], true)
	var icon := RunTile.drawn(id, ITEM_ICON_SIDE)
	mask.add_child(icon)
	# 正中間、往下讓一點（左上有「道具」那個小標籤）。
	var lift := KitCard.TAG_HEIGHT * 0.3
	icon.set_anchors_preset(PRESET_CENTER)
	icon.offset_left = -ITEM_ICON_SIDE * 0.5
	icon.offset_right = ITEM_ICON_SIDE * 0.5
	icon.offset_top = -ITEM_ICON_SIDE * 0.5 + lift
	icon.offset_bottom = ITEM_ICON_SIDE * 0.5 + lift


## 照現在買不買得了，把每一張牌、牌上的小牌子、價錢鈕換成對的樣子。
func _show_goods() -> void:
	for good in progress.shop_goods():
		var id: StringName = good["id"]
		var card := _cards[id]
		var stamp := _stamps[id]
		var buy := buy_buttons[id]
		var price: int = good["price"]
		_prices[id] = price
		card.dimmed = not good["can_buy"]
		buy.disabled = not good["can_buy"]
		buy.text = ""
		stamp.visible = not good["can_buy"]
		if good["sold"]:
			buy.text = "買了"
			_set_stamp(stamp, "買了", T.GREEN)
		elif good["empty"]:
			buy.text = "沒有了"
			stamp.visible = false
		elif not good["can_buy"]:
			_set_stamp(stamp, "還差 %d 個頭盔" % (price - progress.helmets_total), T.DARK)
		buy.queue_redraw()
	_place()


func _set_stamp(stamp: Label, text: String, tone: KitColors.Tone) -> void:
	stamp.text = text
	stamp.add_theme_stylebox_override(&"normal", Kit.box(tone, 12.0, 4.0, 4.0, 3.7, Vector2(14.0, 1.0)))


## 價錢鈕的面上：頭盔圖加幾個。買過、沒貨的鈕上是字，不畫這個。
func _draw_price(buy: KitButton, id: StringName) -> void:
	if not buy.text.is_empty() or not _prices.has(id):
		return
	var words := str(_prices[id])
	var font := buy.get_theme_default_font()
	var words_width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PRICE_FONT_SIZE).x
	var middle := buy.face_rect().get_center()
	var left := middle.x - (PRICE_HELMET + PRICE_GAP + words_width) * 0.5
	var alpha := PRICE_OFF if buy.disabled else 1.0
	buy.draw_texture_rect(RunTile.HELMET, Rect2(left, middle.y - PRICE_HELMET * 0.5, PRICE_HELMET, PRICE_HELMET), false, Color(1.0, 1.0, 1.0, alpha))
	Kit.draw_text(buy, font, Vector2(left + PRICE_HELMET + PRICE_GAP + words_width * 0.5, middle.y), words, PRICE_FONT_SIZE, Color(KitColors.WHITE, alpha))


# ---------- 買 ----------

func _buy(id: StringName) -> void:
	var hp_before := progress.hp
	var perk: StringName = &""
	for good in progress.shop_goods():
		if good["id"] == id:
			perk = good["perk"]
	if not progress.buy(id):
		push_error("[RunShop] 這一樣現在買不了：%s" % id)
		_show_goods()
		return
	Sfx.play(&"coin")
	_show_status(hp_before)
	_show_goods()
	_say(_bought_words(id, perk))
	_pop(_cards[id], CARD_SCALE, POP_SCALE)
	_pop(_status_slot.get_node(^"Status/Helmets") as Control, 1.0, COUNT_POP)


## 買到之後左上那一句。
func _bought_words(id: StringName, perk: StringName) -> String:
	if perk != &"":
		return "買到「%s」，放進手上的牌了" % RunData.perk(perk)["name"]
	var drop := RunData.drop(id)
	if drop.has("heal"):
		return "吃了雞腿，補了 %d 滴血" % progress.healed if progress.healed > 0 else "吃了雞腿，可是血本來就是滿的"
	return "戰鼓帶著了，下一場一開打就用"


func _say(words: String) -> void:
	_note.text = words
	_note.add_theme_color_override(&"font_color", KitColors.NUMBER)
	_note.reset_size()
	_note.pivot_offset = Vector2(0.0, _note.size.y * 0.5)
	_pop(_note, 1.0, POP_SCALE)


## 右上的血與頭盔重擺一次。hp_from 不是負的就是血剛從那個數字補上來，條子會慢慢補。
func _show_status(hp_from: int) -> void:
	for child in _status_slot.get_children():
		_status_slot.remove_child(child)
		child.queue_free()
	var status := RunScreen.status(progress, hp_from)
	status.name = "Status"
	_status_slot.add_child(status)
	if hp_from >= 0 and hp_from != progress.hp:
		(status.get_node(^"Hp") as RunHpBar).play()


## 從 big 倍彈回 normal 倍。
func _pop(target: Control, normal: float, big: float) -> void:
	if target == null:
		return
	# 牌與左上那句自己有設好的中心；其他的繞著正中間彈。
	if target != _note and not target is KitCard:
		target.pivot_offset = target.size * 0.5
	target.scale = Vector2.ONE * normal * big
	target.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(target, ^"scale", Vector2.ONE * normal, POP_TIME)
