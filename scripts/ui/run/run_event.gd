class_name RunEvent
extends Control
## 怪事站：左邊一張圖，右邊一段短故事加兩個選項（每顆按鈕底下寫按了會怎樣）。選了之後同一頁換成「結果」，再按「繼續」才離開。
## 「換牌的人」要交出哪一張牌：故事底下排出手上的牌，先點一張，「換」才按得下去。
## 這裡只管畫面：是哪一件問 progress.event()，選不選得了問 progress.can_choose(i)。按了選項發 option_chosen，
## RunScreen 呼叫 progress.choose_event 結算存好之後，回頭呼叫 show_outcome() 換成結果；按「繼續」發 closed。
## 圖放 assets/run/events/<怪事的 id>.png（1024×768，會照 4：3 鋪滿那一格）；還沒有圖就是一塊深色底加問號。
## 畫面上的字（故事、選項底下那一行、結果）在 WORDS，數字都從資料列帶進來，不寫死。

signal option_chosen(option: int, card: StringName)
signal closed

const T := KitColors.Tone
const ART_DIR := "res://assets/run/events/"
## 最上面那一排多高：跟路線圖一樣，右上的血與頭盔才會在同一個位置。
const TOP_HEIGHT := RunMap.TOP_HEIGHT
## 圖那一格（4：3）、還沒有圖時的底色與問號多大。
const PICTURE_SIZE := Vector2(528.0, 396.0)
const PICTURE_FILL := Color("3a2f55")
const PLACEHOLDER_SIDE := 220.0
## 右邊那一欄多寬、圖跟它隔多遠。
const SIDE_WIDTH := 640.0
const BODY_GAP := 24
const PANEL_PAD := Vector2(24.0, 18.0)
const STORY_FONT_SIZE := 27
const OPTION_SIZE := Vector2(300.0, 92.0)
const OPTION_FONT_SIZE := 38
const HINT_FONT_SIZE := 20
const HINT_GAP := 6
## 換牌的人：手上的牌排一排讓他點，牌跟牌隔多遠；點到的放大一點，其他的變淡。
const CARD_GAP := 8.0
const CARD_PICKED_SCALE := 1.12
const CARD_OTHER := Color(1.0, 1.0, 1.0, 0.6)
const PROMPT_FONT_SIZE := 22
## 結果：那幾行字多大、血有變的時候那條血多大。
const AFTER_FONT_SIZE := 28
const AFTER_BAR_SIZE := Vector2(440.0, 46.0)
const CONTINUE_SIZE := Vector2(300.0, 92.0)
## 每一件怪事畫面上的字：story 是那段短故事；hints 是每個選項按了會怎樣（寫在按鈕底下）；after 是選了之後的結果。
## 大括號會換掉：{hp_cost}、{goal}、{win}、{lose} 是 RunData.EVENTS 那一筆的數字；{heal} 是現在吃雞腿會補幾滴、{slashes} 是戰鼓管幾次跳斬；{card} 是交出去的那張牌。
const WORDS := {
	&"veteran": {
		"story": "路邊坐著一個老兵。\n「讓我打一下，我就教你一招。」",
		"hints": ["扣 {hp_cost} 滴血，\n換一張稀有以上的牌", "什麼事都不會發生"],
		"after": ["你挨了老兵一下，扣了 {hp_cost} 滴血。", "你沒理他，繼續往前走。"],
	},
	&"gambler": {
		"story": "一個賭徒把你攔下來。\n「我賭你下一場打不倒 {goal} 個人！」",
		"hints": ["打倒 {goal} 個人拿 {win} 個頭盔，\n沒做到賠 {lose} 個", "什麼事都不會發生"],
		"after": ["賭了！下一場要自己打倒 {goal} 個人。\n做到拿 {win} 個頭盔，沒做到賠 {lose} 個。", "你沒跟他賭，繼續往前走。"],
	},
	&"gift": {
		"story": "看台上的貴族很喜歡你，\n叫人送禮物下來：「兩樣選一樣。」",
		"hints": ["馬上補 {heal} 滴血", "下一場前 {slashes} 次跳斬\n不用等"],
		"after": ["你吃了雞腿，補了 {healed} 滴血。", "你拿了戰鼓。\n下一場前 {slashes} 次跳斬不用等。"],
	},
	&"trader": {
		"story": "有個人背著一大包牌。\n「給我一張，我讓你從三張裡挑一張。」",
		"hints": ["交出這張牌，\n換三張牌選一張", "什麼事都不會發生"],
		"after": ["你交出了「{card}」。", "你沒有換，繼續往前走。"],
	},
	&"follower": {
		"story": "一個新兵追上來。\n「帶我一起打好不好？」",
		"hints": ["下一場他幫你打，\n那一場的頭盔少拿一半", "什麼事都不會發生"],
		"after": ["新兵跟著你走。\n下一場他會幫你打。", "你沒帶他，繼續往前走。"],
	},
}
## 選了會去挑牌的那幾件（第一個選項）：結果後面多接一句。
const PICK_AFTER: Array[StringName] = [&"veteran", &"trader"]

var progress: RunProgress
## 選項的按鈕，照順序。選了之後是空的。
var option_buttons: Array[TouchButton] = []
## 換牌的人：牌的 id → 點它的按鈕。別件怪事是空的。
var card_buttons: Dictionary[StringName, TouchButton] = {}
## 選了之後的「繼續」；還沒選是 null。
var continue_button: TouchButton
## 選了哪一個；還沒選是 -1。
var chosen := -1

var _data: Dictionary = {}
var _column: VBoxContainer
## 換牌的人：現在點的是哪一張、交出去的是哪一張。
var _card := &""
var _given := &""
var _hp_before := 0
var _card_words: Label
var _hints: Array[Label] = []


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_data = progress.event()
	if _data.is_empty():
		push_error("[RunEvent] 這一趟沒有抽到怪事，這一頁擺不出來")
		return
	_hp_before = progress.hp
	_column = VBoxContainer.new()
	_column.mouse_filter = MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override(&"separation", RunScreen.GAP)
	add_child(_column)
	RunScreen.keep_safe(self, _column)
	_build()


## 這一件怪事的圖；還沒有圖回傳 null（畫面改放問號）。
static func picture_for(event_id: StringName) -> Texture2D:
	var path := ART_DIR + "%s.png" % event_id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## 已經結算好了（RunScreen 呼叫）：換成結果。option 是選了哪一個，card 是「換牌的人」交出去的那張。
func show_outcome(option: int, card: StringName) -> void:
	chosen = option
	_given = card
	_build()


# ---------- 整頁 ----------

## 照現在是「還沒選」還是「選了」把整頁重擺一次。
func _build() -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	option_buttons.clear()
	card_buttons.clear()
	_hints.clear()
	_card_words = null
	continue_button = null
	var hp_changed := chosen >= 0 and _hp_before != progress.hp
	_column.add_child(_make_top(_hp_before if hp_changed else -1))
	var body := HBoxContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", BODY_GAP)
	_column.add_child(body)
	body.add_child(_make_picture())
	var side := VBoxContainer.new()
	side.mouse_filter = MOUSE_FILTER_IGNORE
	side.custom_minimum_size.x = SIDE_WIDTH
	side.size_flags_vertical = SIZE_SHRINK_CENTER
	side.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	body.add_child(side)
	if chosen < 0:
		_fill_story(side)
	else:
		_fill_outcome(side, hp_changed)


## 最上面一排：中間是這件怪事的名字，右邊是血與手上的頭盔。
func _make_top(hp_from: int) -> Control:
	var top := Control.new()
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.custom_minimum_size.y = TOP_HEIGHT
	var middle := CenterContainer.new()
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	middle.add_child(Kit.ribbon(_data["name"], T.PURPLE))
	var right := HBoxContainer.new()
	right.mouse_filter = MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(right)
	right.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var status := RunScreen.status(progress, hp_from)
	right.add_child(status)
	if hp_from >= 0:
		(status.get_node(^"Hp") as RunHpBar).play()
	return top


## 左邊那張圖：粗描邊的框，圖鋪滿、四個角是圓的。還沒有圖就是深色底加一個問號。
func _make_picture() -> Control:
	var frame := PanelContainer.new()
	frame.name = "Picture"
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override(&"panel", Kit.box(T.DARK, Kit.BIG_RADIUS, Kit.BIG_DEPTH, 0.0, Kit.BIG_BORDER, Vector2.ZERO))
	var shape := StyleBoxFlat.new()
	shape.bg_color = PICTURE_FILL
	shape.set_corner_radius_all(roundi(Kit.BIG_RADIUS - Kit.BIG_BORDER))
	shape.corner_detail = 12
	var mask := Panel.new()
	mask.mouse_filter = MOUSE_FILTER_IGNORE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	mask.custom_minimum_size = PICTURE_SIZE
	mask.add_theme_stylebox_override(&"panel", shape)
	frame.add_child(mask)
	var texture := picture_for(_data["id"])
	if texture == null:
		var mark := RunTile.drawn(&"event", PLACEHOLDER_SIDE)
		mask.add_child(mark)
		mark.set_anchors_preset(PRESET_CENTER)
		mark.offset_left = -PLACEHOLDER_SIDE * 0.5
		mark.offset_right = PLACEHOLDER_SIDE * 0.5
		mark.offset_top = -PLACEHOLDER_SIDE * 0.5
		mark.offset_bottom = PLACEHOLDER_SIDE * 0.5
		return frame
	var shot := TextureRect.new()
	shot.texture = texture
	shot.mouse_filter = MOUSE_FILTER_IGNORE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mask.add_child(shot)
	shot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return frame


# ---------- 還沒選 ----------

func _fill_story(side: VBoxContainer) -> void:
	var inside := _add_panel(side)
	RunScreen.add_line(inside, _words("story", 0, _data["line"]), STORY_FONT_SIZE)
	var needs_card: bool = _data["id"] == &"trader" and not progress.perks.is_empty()
	if needs_card:
		_add_cards(inside)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", RunScreen.GAP_LARGE)
	side.add_child(row)
	var options: Array = _data["options"]
	for i in options.size():
		var box := VBoxContainer.new()
		box.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", HINT_GAP)
		row.add_child(box)
		var button := Kit.button(options[i], T.GREEN if i == 0 else T.WHITE, OPTION_SIZE, OPTION_FONT_SIZE)
		button.name = "Option_%d" % i
		button.size_flags_horizontal = SIZE_SHRINK_CENTER
		button.pressed.connect(_choose.bind(i))
		box.add_child(button)
		option_buttons.append(button)
		var hint := Kit.label("", HINT_FONT_SIZE, KitColors.SUB_TEXT)
		hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		box.add_child(hint)
		_hints.append(hint)
	_show_options()


## 每顆選項按不按得下去、底下那一行寫什麼。換牌的人點了牌之後再叫一次。
func _show_options() -> void:
	var waits_for_card: bool = _data["id"] == &"trader" and not progress.perks.is_empty() and _card == &""
	for i in option_buttons.size():
		var can := progress.can_choose(i)
		var hint := _hints[i]
		hint.add_theme_color_override(&"font_color", KitColors.SUB_TEXT if can else KitColors.DANGER_TEXT)
		hint.text = _words("hints", i, "") if can else _blocked_words(i)
		if can and i == 0 and waits_for_card:
			can = false
			hint.text = "先點上面的一張牌"
		# 血是滿的還是可以選雞腿，只是老實說吃了沒用。
		if can and i == 0 and _data["id"] == &"gift" and progress.hp >= progress.max_hp():
			hint.text = "你的血是滿的，\n吃了沒有用"
		option_buttons[i].disabled = not can


## 這個選項為什麼不能選。
func _blocked_words(option: int) -> String:
	if option == 0 and _data["id"] == &"veteran":
		return "你的血不夠，\n挨不起這一下"
	if option == 0 and _data["id"] == &"trader":
		return "你手上沒有牌可以換"
	return "現在不能選"


## 換牌的人：手上的牌排一排，點哪張就交出哪張；底下一行寫點到的那張是什麼。
func _add_cards(inside: VBoxContainer) -> void:
	RunScreen.add_line(inside, "要交出哪一張？點一張", PROMPT_FONT_SIZE, RunScreen.INK_SUB)
	var count := progress.perks.size()
	var room := SIDE_WIDTH - (PANEL_PAD.x + Kit.BIG_BORDER) * 2.0
	var wide := floorf(minf((room - CARD_GAP * (count - 1)) / count, RunTile.HAND_CHIP_SIZE.x))
	var chip_size := Vector2(wide, floorf(wide * RunTile.HAND_CHIP_SIZE.y / RunTile.HAND_CHIP_SIZE.x))
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(CARD_GAP))
	inside.add_child(row)
	for id in progress.perks:
		var button := TouchButton.create("", TouchButton.Look.BARE, chip_size, 20)
		button.name = "Give_%s" % id
		button.pressed.connect(_pick_card.bind(id))
		var chip := RunTile.perk_chip(id, chip_size)
		chip.pivot_offset = chip_size * 0.5
		button.add_child(chip)
		row.add_child(button)
		card_buttons[id] = button
	_card_words = RunScreen.add_line(inside, " ", PROMPT_FONT_SIZE)
	# 牌的說明太長就換行，不要把面板撐寬。
	_card_words.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


func _pick_card(id: StringName) -> void:
	_card = id
	for other in card_buttons:
		var chip := card_buttons[other].get_child(0) as Control
		chip.scale = Vector2.ONE * (CARD_PICKED_SCALE if other == id else 1.0)
		chip.modulate = Color.WHITE if other == id else CARD_OTHER
		card_buttons[other].z_index = 1 if other == id else 0
	var data := RunData.perk(id)
	_card_words.text = "「%s」：%s" % [data["name"], data["line"]]
	_show_options()


func _choose(option: int) -> void:
	if chosen >= 0:
		return
	_hp_before = progress.hp
	option_chosen.emit(option, _card)


# ---------- 選了之後 ----------

func _fill_outcome(side: VBoxContainer, hp_changed: bool) -> void:
	var inside := _add_panel(side)
	RunScreen.add_line(inside, _after_words(), AFTER_FONT_SIZE)
	if hp_changed:
		var bar := RunHpBar.create(progress.hp, progress.max_hp(), AFTER_BAR_SIZE, 26, _hp_before)
		bar.size_flags_horizontal = SIZE_SHRINK_CENTER
		inside.add_child(bar)
		bar.play()
	# 接下來是去挑牌還是回路線圖，看結算完的進度。
	var to_pick := progress.state == RunProgress.State.PICK
	continue_button = Kit.button("去挑牌" if to_pick else "繼續", T.GREEN, CONTINUE_SIZE, 40)
	continue_button.name = "Continue"
	continue_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	continue_button.pressed.connect(func() -> void: closed.emit())
	side.add_child(continue_button)


## 結果那幾行字。雞腿沒補到血、換到挑牌的機會卻沒牌可挑，都照實寫。
func _after_words() -> String:
	var id: StringName = _data["id"]
	if id == &"gift" and chosen == 0 and progress.healed <= 0:
		return "你吃了雞腿，\n可是血本來就是滿的。"
	var words := _words("after", chosen, "你選了「%s」。" % _data["options"][chosen])
	if chosen == 0 and id in PICK_AFTER:
		words += "\n換到一次挑牌的機會！" if progress.state == RunProgress.State.PICK else "\n可是你已經有全部的牌，沒得挑了。"
	return words


# ---------- 小東西 ----------

## 右邊那塊米白面板，回傳裡面放東西的那一欄。
func _add_panel(side: VBoxContainer) -> VBoxContainer:
	var panel := RunScreen.make_panel(PANEL_PAD)
	side.add_child(panel)
	var inside := VBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", RunScreen.GAP)
	panel.add_child(inside)
	return inside


## WORDS 裡這一件怪事的某一句（story 不分選項，index 給 0），大括號換成數字。這一件沒寫就用 fallback。
func _words(kind: String, index: int, fallback: String) -> String:
	var entry: Dictionary = WORDS.get(_data["id"], {})
	if not entry.has(kind):
		return fallback
	var text: String = entry[kind] if entry[kind] is String else (entry[kind][index] if index < entry[kind].size() else fallback)
	var given := RunData.perk(_given)
	return text.format({
		"hp_cost": _data.get("hp_cost", 0), "goal": _data.get("goal", 0), "win": _data.get("win", 0), "lose": _data.get("lose", 0),
		"heal": RunShop.heal_now(progress, RunData.drop(&"chicken")["heal"]), "healed": progress.healed,
		"slashes": RunData.drop(&"drum")["slashes"], "card": given.get("name", ""),
	})
