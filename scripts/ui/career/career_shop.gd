class_name CareerShop
extends Control
## 商店：上面三個分頁與手上的頭盔，左邊是穿著現在裝備的自己、打到第幾關、「開打」，右邊是商品。
## 按價錢就買，招式與裝備買了直接換上。打通之後多一顆「從頭開始」，要再按一次確認。

signal fight_requested
signal home_requested

enum Tab { SKILL, GEAR, ABILITY }

const TAB_NAMES := {Tab.SKILL: "招式", Tab.GEAR: "裝備", Tab.ABILITY: "能力"}
const TOP_HEIGHT := LeagueStyle.BUTTON_HEIGHT
const TAB_WIDTH := 168.0
const LEFT_WIDTH := 330.0
const FIGHT_HEIGHT := 88.0
const PURSE_ICON := 46.0
const PIP_SIDE := 38.0
## 招式的圖大一點，其他的小一點。
const SKILL_ICON := 84.0
const ICON := 64.0
const POOR_TIME := 1.4

var home_button: TouchButton
var fight_button: TouchButton
var restart_button: TouchButton
var tab_buttons: Dictionary[Tab, TouchButton] = {}
## 商品 id → 那張卡（只有現在這一頁的）。
var cards: Dictionary[String, CareerCard] = {}
var purse_label: Label
var stage_label: Label
var notice_label: Label
var hero: CareerHero
var confirm: Control
var confirm_yes: TouchButton
var confirm_no: TouchButton
var board: Control
var tab := Tab.SKILL

var _progress: CareerProgress
## 分頁右上角的小點：那一頁有買得起的。
var _dots: Dictionary[Tab, Control] = {}
var _purse: PanelContainer
var _shelf: VBoxContainer
var _left: VBoxContainer
var _info: PanelContainer
var _shown_helmets := 0
var _purse_tween: Tween


func _init(progress: CareerProgress) -> void:
	_progress = progress


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	board = Control.new()
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(board)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	board.add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	column.add_child(_make_top())
	var halves := HBoxContainer.new()
	halves.mouse_filter = MOUSE_FILTER_IGNORE
	halves.size_flags_vertical = SIZE_EXPAND_FILL
	halves.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(halves)
	halves.add_child(_make_left())
	_shelf = VBoxContainer.new()
	_shelf.name = "Shelf"
	_shelf.mouse_filter = MOUSE_FILTER_IGNORE
	_shelf.size_flags_horizontal = SIZE_EXPAND_FILL
	_shelf.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	halves.add_child(_shelf)
	_build_confirm()
	show_tab(tab)
	SafeArea.changed.connect(_place)
	_place()


func _place() -> void:
	SafeArea.inset(board, LeagueStyle.MARGIN)


# ---------- 最上面一排 ----------

func _make_top() -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	home_button = LeagueStyle.button("回主畫面", false, Vector2(168.0, TOP_HEIGHT), 26)
	home_button.name = "HomeButton"
	home_button.pressed.connect(func() -> void: home_requested.emit())
	row.add_child(home_button)
	# 分頁跟右邊的商品對齊。
	var gap := Control.new()
	gap.custom_minimum_size.x = LEFT_WIDTH + LeagueStyle.GAP_LARGE - 168.0 - LeagueStyle.GAP * 2
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(gap)
	for value: Tab in TAB_NAMES:
		var button := LeagueStyle.button(TAB_NAMES[value], false, Vector2(TAB_WIDTH, TOP_HEIGHT), 30)
		button.name = "Tab_%d" % value
		button.pressed.connect(show_tab.bind(value))
		row.add_child(button)
		tab_buttons[value] = button
		_dots[value] = AchievementBadge.add_dot(button)
	var space := Control.new()
	space.mouse_filter = MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(space)
	_purse = PanelContainer.new()
	_purse.name = "Purse"
	_purse.mouse_filter = MOUSE_FILTER_IGNORE
	var style := UiStyle.slab()
	style.content_margin_left = 16.0
	style.content_margin_right = 18.0
	_purse.add_theme_stylebox_override(&"panel", style)
	row.add_child(_purse)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	_purse.add_child(inside)
	inside.add_child(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * PURSE_ICON))
	_shown_helmets = _progress.helmets
	purse_label = LeagueStyle.label(str(_shown_helmets), 38, LeagueStyle.CREAM, true)
	inside.add_child(purse_label)
	return row


# ---------- 左邊：自己、第幾關、開打 ----------

func _make_left() -> Control:
	_left = VBoxContainer.new()
	_left.mouse_filter = MOUSE_FILTER_IGNORE
	_left.custom_minimum_size.x = LEFT_WIDTH
	_left.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	hero = CareerHero.new(_progress.worn_gear())
	hero.size_flags_vertical = SIZE_EXPAND_FILL
	_left.add_child(hero)
	_info = _make_info()
	_left.add_child(_info)
	fight_button = LeagueStyle.button("再打第 %d 關" % (_progress.stage + 1) if _progress.cleared else "開打", true, Vector2(0.0, FIGHT_HEIGHT), 32 if _progress.cleared else 44)
	fight_button.name = "FightButton"
	fight_button.pressed.connect(func() -> void: fight_requested.emit())
	_left.add_child(fight_button)
	return _left


func _make_info() -> PanelContainer:
	var stage := _progress.stage_data()
	var panel := PanelContainer.new()
	panel.name = "Info"
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(22.0))
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	panel.add_child(column)
	stage_label = _centered(
		"%s打通了" % CareerData.ARENA_NAME if _progress.cleared else "%s 第 %d 關／共 %d 關" % [CareerData.ARENA_NAME, _progress.stage + 1, CareerData.STAGES.size()],
		26, LeagueStyle.GOLD, true,
	)
	column.add_child(stage_label)
	column.add_child(_make_pips())
	var elites: Array = stage["elites"]
	var last := CareerData.STAGES.size()
	var words := "這關 %d 人，第 %d 關%s守關" % [stage["fighters"], last, EliteData.entry(CareerData.STAGES[last - 1]["elites"][0])["name"]]
	if _progress.cleared:
		words = "後面的場地還在做"
	elif not elites.is_empty():
		words = "%s守關，打贏他就打通" % EliteData.entry(elites[0])["name"]
	column.add_child(_centered(words, 20, LeagueStyle.CREAM))
	if not _progress.notice.is_empty():
		notice_label = _centered(_progress.notice, 18, LeagueStyle.GOLD)
		notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(notice_label)
	if _progress.cleared:
		restart_button = LeagueStyle.button("從頭開始", false, Vector2(0.0, 56.0), 24)
		restart_button.name = "RestartButton"
		restart_button.pressed.connect(_show_confirm.bind(true))
		column.add_child(restart_button)
	return panel


## 五關排一排：打過的亮著，現在這一關有金框，有菁英守關的放他的頭像。
func _make_pips() -> Control:
	var row := HBoxContainer.new()
	row.name = "Stages"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	for i in CareerData.STAGES.size():
		var passed := i < _progress.stage or _progress.cleared
		var here := i == _progress.stage and not _progress.cleared
		var frame := PanelContainer.new()
		frame.mouse_filter = MOUSE_FILTER_IGNORE
		var style := UiStyle.flat(Color.TRANSPARENT, 10)
		style.border_color = LeagueStyle.GOLD if here else Color.TRANSPARENT
		style.set_border_width_all(3)
		style.set_content_margin_all(4.0)
		frame.add_theme_stylebox_override(&"panel", style)
		var elites: Array = CareerData.STAGES[i]["elites"]
		var picture := EliteBadge.texture_for(elites[0]) if not elites.is_empty() else LeagueStyle.texture("win_on" if passed else "win_off")
		frame.add_child(LeagueStyle.picture(picture, Vector2.ONE * PIP_SIDE))
		row.add_child(frame)
	return row


# ---------- 右邊：商品 ----------

func show_tab(value: Tab) -> void:
	tab = value
	for key in tab_buttons:
		LeagueStyle.dress_button(tab_buttons[key], key == value)
	_fill_shelf()


## 每一頁賣什麼，照擺的順序。
func _ids_in(which: Tab) -> Array[String]:
	var ids: Array[String] = []
	match which:
		Tab.SKILL:
			for entry in PlayerSkill.SKILLS:
				ids.append(entry["id"])
			ids.append_array(CareerData.BOOK_PRICES.keys())
		Tab.GEAR:
			# 直的看是同一格的兩件。
			for index in 2:
				for slot in LeagueData.SLOTS:
					ids.append(LeagueData.gear_choices(slot)[index]["id"])
		Tab.ABILITY:
			for entry in CareerData.ABILITIES:
				ids.append(entry["id"])
	return ids


func _fill_shelf() -> void:
	for child in _shelf.get_children():
		_shelf.remove_child(child)
		child.queue_free()
	cards.clear()
	for key in _dots:
		_dots[key].visible = key != tab and _ids_in(key).any(_progress.can_buy)
	var ids := _ids_in(tab)
	if tab == Tab.SKILL:
		# 招式最前面、最大。
		var skills := PlayerSkill.SKILLS.size()
		_add_rows(ids.slice(0, skills), 3, SKILL_ICON, 1.12)
		_add_rows(ids.slice(skills), 3, ICON, 1.0)
	else:
		_add_rows(ids, 2 if tab == Tab.ABILITY else 3, ICON, 1.0)


func _add_rows(ids: Array[String], columns: int, icon_side: float, stretch: float) -> void:
	for start in range(0, ids.size(), columns):
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.size_flags_vertical = SIZE_EXPAND_FILL
		row.size_flags_stretch_ratio = stretch
		row.add_theme_constant_override(&"separation", LeagueStyle.GAP)
		_shelf.add_child(row)
		for id in ids.slice(start, start + columns):
			var card := CareerCard.new(id, _progress, icon_side)
			card.buy_pressed.connect(_buy.bind(id))
			card.poor_pressed.connect(_refuse.bind(id))
			card.use_pressed.connect(_use.bind(id))
			row.add_child(card)
			cards[id] = card


func _buy(id: String) -> void:
	var before := _progress.helmets
	if not _progress.buy(id):
		return
	_float_words("-%d" % (before - _progress.helmets), LeagueStyle.GOLD)
	_changed(id)
	hero.cheer()
	Sfx.play(&"pickup")


func _use(id: String) -> void:
	if _progress.use(id):
		_changed(id)


## 買了或換了：價錢、已有的、身上穿的都重擺，動到的那張亮一下。
func _changed(id: String) -> void:
	hero.wear(_progress.worn_gear())
	_fill_shelf()
	_roll_purse()
	# 等排好版才知道要從哪裡彈。
	await get_tree().process_frame
	if cards.has(id):
		cards[id].celebrate()


func _refuse(id: String) -> void:
	var short := CareerData.price(id, _progress.bought(id)) - _progress.helmets
	cards[id].refuse()
	_float_words("還差 %d 個" % short, CareerCard.POOR_COLOR)


## 頭盔數一路數到現在的數字。
func _roll_purse() -> void:
	if _purse_tween != null:
		_purse_tween.kill()
	_purse_tween = create_tween()
	_purse_tween.tween_method(func(value: int) -> void:
		_shown_helmets = value
		purse_label.text = str(value)
	, _shown_helmets, _progress.helmets, 0.35)


## 頭盔數下面冒一句字，往下飄走。
func _float_words(text: String, color: Color) -> void:
	var old := get_node_or_null(^"Float")
	if old != null:
		old.free()
	var words := LeagueStyle.label(text, 32, color, true)
	words.name = "Float"
	words.add_theme_constant_override(&"outline_size", 10)
	words.add_theme_color_override(&"font_outline_color", LeagueStyle.INK)
	words.z_index = 2
	add_child(words)
	words.reset_size()
	var purse := _purse.get_global_rect()
	# 放在頭盔數左邊，不會蓋到下面的商品。
	words.position = Vector2(purse.position.x - words.size.x - LeagueStyle.GAP, purse.get_center().y - words.size.y * 0.5)
	var tween := words.create_tween()
	tween.tween_interval(POOR_TIME * 0.6)
	tween.tween_property(words, ^"modulate:a", 0.0, POOR_TIME * 0.4)
	tween.tween_callback(words.queue_free)


# ---------- 從頭開始的確認 ----------

func _build_confirm() -> void:
	confirm = CenterContainer.new()
	confirm.name = "Confirm"
	confirm.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(confirm)
	confirm.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", LeagueStyle.board(48.0))
	confirm.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	panel.add_child(column)
	column.add_child(_centered("真的要從頭開始嗎？", 38, LeagueStyle.CREAM, true))
	column.add_child(_centered("頭盔和買過的東西都會清掉，救不回來。", 24, LeagueStyle.GOLD))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	confirm_yes = LeagueStyle.button("全部清掉", false, Vector2(240.0, 76.0), 30)
	confirm_yes.pressed.connect(_restart)
	row.add_child(confirm_yes)
	confirm_no = LeagueStyle.button("先不要", true, Vector2(240.0, 76.0), 30)
	confirm_no.pressed.connect(_show_confirm.bind(false))
	row.add_child(confirm_no)
	confirm.hide()


func _show_confirm(shown: bool) -> void:
	board.visible = not shown
	confirm.visible = shown


func _restart() -> void:
	_progress.restart()
	get_tree().reload_current_scene()


func _centered(text: String, font_size: int, color: Color, title := false) -> Label:
	var made := LeagueStyle.label(text, font_size, color, title)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return made
