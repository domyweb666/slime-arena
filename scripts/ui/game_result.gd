class_name GameResult
extends Control
## 對戰結束畫面「場上慶祝」：鏡頭推近真的場地，前幾名在上面慶祝或難過（ResultStage），字與按鈕疊在兩邊。
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：左上一條標題緞帶、右邊一塊米白面板、下面一顆綠色大按鈕與兩顆白色小按鈕。
## 聯賽的場次左邊多一行「還要贏幾場」，贏了大按鈕是去選卡，輸了是再打一次、旁邊可以回聯賽。
## 試玩版「打上去」那一塊是拿到幾個頭盔（CareerLootLine），輸贏大按鈕都是去商店。這兩塊是舊模式的，圖還是舊的。
## 左上緞帶「你贏了！」或「第 N 名」加一句怎麼贏的、倒下時還剩幾人；每隻腳下一塊名牌（名字、擊殺數）；
## 右邊面板：這場的名次表、這局拿到的成就（沒有就放一個快拿到的），高度跟著內容走；下面是「再來一局」「成就」「回主畫面」。
## 東西照 _clock 一個一個出來，點一下畫面就跳到最後。
## 「打進羅馬」只有打贏頭目站（每一大關的最後一步）才會走到這一頁（GameHUD.celebrates）：右邊面板換成「打倒了誰」、這場拿到幾個頭盔、
## 這一場拿到的成就，下面只有一顆「繼續」（發 run_requested，回路線圖那邊選強化或看結算）；看台上的觀眾一直歡呼到離開這一頁。

signal restart_requested
signal home_requested
signal league_requested
## 「打進羅馬」頭目站的慶祝看完了，按了「繼續」。
signal run_requested

const KILL_ICON_PATH := "ui/icon_kill.png"

## 離畫面邊多遠（有瀏海的那邊讓開瀏海）。
const SIDE_MARGIN := 36.0
const TITLE_Y := 22.0
const TITLE_SIZE := 52
const TITLE_TILT := -2.0
## 窄螢幕（16:9）：左邊壓暗淡一點，左邊那隻才不會被蓋住。
const NARROW_WIDTH := 1400.0
const SHADE_NARROW := 0.55
## 標題、一句話、聯賽那一行，上下隔多遠。
const LINE_GAP := 12.0
const WIN_SIDE := 36.0
## 右欄後面的面板比字往外多少。
const BOARD_PAD := Vector2(24.0, 22.0)
const BOARD_RADIUS := 22.0
const REASON_SIZE := 26
const TEXT_OUTLINE := 8
## 右欄：寬、面板離畫面上緣至少多遠；小標題與內文多大。
const COLUMN_WIDTH := 386.0
const BOARD_TOP := 14.0
const COLUMN_GAP := 12
const SECTION_GAP := 16.0
const HEAD_SIZE := 22
const GOT_NAME_SIZE := 24
const GOT_BADGE_SIDE := 60.0
const NEXT_BADGE_SIDE := 56.0
const BAR_HEIGHT := 20.0
## 一次最多列幾個新成就。
const MAX_GOT := 2
## 名次表：一行多高、最多幾行（人多時前幾名，自己沒排進去就佔最後一行；有新成就要列時少兩行）、數字那兩欄多寬。
const PLACE_ROW_HEIGHT := 34.0
const PLACE_ROWS := 6
const PLACE_ROWS_WITH_GOT := 4
const PLACE_COUNT_WIDTH := 56.0
## 自己那一列底下的亮色塊：比那一列左右多出多少、圓角、描邊。
const OWN_ROW_GROW := 8.0
const OWN_ROW_RADIUS := 10.0
const OWN_ROW_BORDER := 3.0
## 大按鈕、兩顆小按鈕多高（含底下的厚度）、字多大、彼此隔多遠。
const AGAIN_HEIGHT := 84.0
const AGAIN_FONT_SIZE := 38
const SMALL_HEIGHT := 64.0
const SMALL_FONT_SIZE := 25
const SMALL_GAP := 14.0
const BUTTON_GAP := 16.0
## 左右壓暗：左邊從邊緣往右淡掉多寬；右邊從右欄往左多寬開始變暗。
const LEFT_SHADE := 470.0
const RIGHT_SHADE_LEAD := 173.0
## 名牌離腳底多遠（自己那隻大一點）、名牌之間至少隔多遠、字多大。
const OWN_TAG_DROP := 26.0
const TAG_DROP := 16.0
const TAG_GAP := 4.0
const TAG_SIZE := 22
## 「打進羅馬」頭目站：面板上「打倒了誰」那行字多大、頭盔圖多大、大按鈕的字。
const ROAD_HEAD_SIZE := 34
const ROAD_HELMET_SIDE := 40.0
const ROAD_BEAT_TEXT := "打倒了%s"
const ROAD_LOOT_TEXT := "拿到 %d 個頭盔"
const ROAD_AGAIN_TEXT := "繼續"
const HELMET := preload("res://assets/league/helmet_loot.png")

## 出場的時間表（秒）。按鈕出來以前不收手指：對戰最後還在連點的手指就在同一個地方，會不小心按到「再來一局」。
const TITLE_AT := 0.35
const REASON_AT := 0.6
const BUTTONS_AT := 0.45
const TAGS_AT := 0.75
const COLUMN_AT := 0.95
const COLUMN_EVERY := 0.28
const FADE_TIME := 0.22

var stage: ResultStage
var page: AchievementPage
var again_button: TouchButton
var achievements_button: TouchButton
var home_button: TouchButton
## 名牌，順序同 stage.cast（測試看有沒有疊到）。
var tags: Array[PanelContainer] = []

var _game: GameManager
var _ui: Control
var _title: KitRibbon
var _reason: Label
## 聯賽那一行：贏了幾場的圓牌＋一句話（不是聯賽就收起來）。
var _league_line: HBoxContainer
var _board: Panel
var _column: VBoxContainer
var _left_shade: TextureRect
var _right_shade: TextureRect
var _dot: Control
var _clock := 0.0
var _ranking: Array[SlimeCharacter] = []
## 一個一個出來的東西：{"control", "at", "sound"}。
var _steps: Array[Dictionary] = []


## 這個角色的頭像；對不到就回 null（呼叫的地方要把頭像藏起來）。HUD 排名欄用這個。
static func avatar_of(character: SlimeCharacter) -> Texture2D:
	return TeamPalette.avatar(character.body_color)


static func is_narrow() -> bool:
	return SafeArea.canvas_size.x < NARROW_WIDTH


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_shade = _make_shade(PackedFloat32Array([0.0, 1.0]), PackedFloat32Array([0.8, 0.0]))
	_right_shade = _make_shade(PackedFloat32Array([0.0, 0.3, 1.0]), PackedFloat32Array([0.0, 0.7, 0.82]))
	_ui = Control.new()
	_ui.name = "Ui"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	_title = Kit.ribbon("", KitColors.Tone.RED, TITLE_SIZE)
	_title.name = "Title"
	_title.tilt = TITLE_TILT
	_ui.add_child(_title)
	_reason = _make_label("", REASON_SIZE, ResultSkin.current().text)
	_reason.name = "Reason"
	_ui.add_child(_reason)
	_league_line = HBoxContainer.new()
	_league_line.name = "LeagueLine"
	_league_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_league_line.add_theme_constant_override(&"separation", LeagueStyle.GAP)
	_ui.add_child(_league_line)
	_board = Panel.new()
	_board.name = "Board"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.CREAM, BOARD_RADIUS))
	_ui.add_child(_board)
	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.custom_minimum_size.x = COLUMN_WIDTH
	_column.add_theme_constant_override(&"separation", COLUMN_GAP)
	_ui.add_child(_column)

	var small := Vector2((COLUMN_WIDTH - SMALL_GAP) * 0.5, SMALL_HEIGHT)
	again_button = Kit.button("再來一局", KitColors.Tone.GREEN, Vector2(COLUMN_WIDTH, AGAIN_HEIGHT), AGAIN_FONT_SIZE)
	_add_button(again_button, "AgainButton")
	again_button.pressed.connect(_on_again_pressed)
	achievements_button = Kit.small_button("成就", KitColors.Tone.WHITE, small, SMALL_FONT_SIZE)
	_add_button(achievements_button, "AchievementsButton")
	achievements_button.pressed.connect(_open_page)
	home_button = Kit.small_button("回主畫面", KitColors.Tone.WHITE, small, SMALL_FONT_SIZE)
	_add_button(home_button, "HomeButton")
	home_button.pressed.connect(func() -> void: (league_requested if _game.league != null and not _league_won() else home_requested).emit())
	SafeArea.changed.connect(_on_area_changed)
	# 成就說明折成兩行時內容會變高，面板跟著變。
	_column.minimum_size_changed.connect(func() -> void:
		if _game != null:
			_place()
	)
	hide()


## winner 是 null：玩家倒下時場上還有好幾個人，還沒有贏家。ranking 裡還活著的排前面（不分先後），玩家接在後面。
func show_result(game: GameManager, winner: SlimeCharacter, ranking: Array[SlimeCharacter]) -> void:
	assert(not ranking.is_empty(), "結算排名不能是空的")
	_game = game
	# 贏家一定排第一（他出局之後才靠先前打飛的人湊滿目標殺數，排名會把他排在後面）。
	if winner != null and ranking[0] != winner:
		ranking = ranking.duplicate()
		ranking.erase(winner)
		ranking.push_front(winner)
	if not ranking.has(game.player):
		push_error("[GameResult] 結算排名裡找不到玩家，當成最後一名")
		ranking = ranking.duplicate()
		ranking.append(game.player)
	_ranking = ranking
	var skin := ResultSkin.current()
	var won := winner == game.player
	_title.text = "你贏了！" if won else "第 %d 名" % (ranking.find(game.player) + 1)
	_title.set_tone(KitColors.Tone.RED if won else KitColors.Tone.NAVY)
	_reason.text = _reason_text(winner)
	if won and game.career != null and game.career_match.stage == CareerData.STAGES.size() - 1:
		_title.text = "%s打通了！" % CareerData.ARENA_NAME
	_fill_league()
	_reason.add_theme_color_override(&"font_color", skin.text if won else skin.gold)

	_steps.clear()
	_clock = 0.0
	_add_step(_title, TITLE_AT, &"win" if won else &"lose")
	_add_step(_reason, REASON_AT)
	_add_step(_league_line, REASON_AT)
	_add_step(_board, BUTTONS_AT)
	# 「打進羅馬」只有一顆「繼續」：另外兩顆收著，也不排進出場的時間表（排進去時間到會被叫出來）。
	var buttons: Array[TouchButton] = [again_button]
	for button: TouchButton in [achievements_button, home_button]:
		button.visible = not _on_road()
		if not _on_road():
			buttons.append(button)
	if _on_road():
		again_button.text = ROAD_AGAIN_TEXT
	for button in buttons:
		_add_step(button, BUTTONS_AT)
	_fill_column()
	stage = ResultStage.new()
	stage.name = "ResultStage"
	game.add_child(stage)
	_place()
	# 還沒有贏家時，台上高興的那一位放排最前面的（還活著的人）。
	stage.begin(game, winner if winner != null else ranking[0], ranking, _column.position.x)
	for actor in stage.cast:
		var tag := _make_tag(actor["character"])
		tags.append(tag)
		_ui.add_child(tag)
		_add_step(tag, TAGS_AT)
	if _dot == null and _progress().has_unseen() and not _on_road():
		_dot = AchievementBadge.add_dot(achievements_button)
	_apply_steps()
	show()
	_cheer()


## 全部都出來了。
func is_settled() -> bool:
	return _clock >= _end_time() and stage.is_settled()


## 直接跳到全部都出來的樣子。
func skip() -> void:
	_clock = maxf(_clock, _end_time())
	stage.skip()
	_apply_steps()


func _progress() -> AchievementProgress:
	return _game.achievements.progress


## 這一場是不是「打進羅馬」（走到這一頁就是打贏了頭目站）。
func _on_road() -> bool:
	return _game.run != null


func _on_again_pressed() -> void:
	if _on_road():
		run_requested.emit()
	elif _league_won() or _game.career != null:
		league_requested.emit()
	else:
		restart_requested.emit()


## 「打進羅馬」頭目站：看台上的觀眾歡呼（CrowdStands 現成的），跳完一輪再叫一輪，一直到離開這一頁。
func _cheer() -> void:
	if not _on_road() or _game.crowd == null:
		return
	if _game.crowd.stands.strength() <= 0.0:
		_game.crowd.stands.cheer()


# ---------- 那一句話 ----------

## 贏：怎麼贏的。輸：倒下時還剩幾人。有殺數目標的那兩句只有測試的多命模式（kill_target 大於 0）才會出現。
func _reason_text(winner: SlimeCharacter) -> String:
	var own := _game.player
	var match_manager := _game.match_manager
	var kill_target := match_manager.rules.kill_target
	if winner == own:
		if kill_target > 0 and own.kills >= kill_target:
			return "第一個拿到 %d 殺" % kill_target
		return "最後只剩你還站著"
	if match_manager.is_eliminated(own):
		return "你倒下時，場上還剩 %d 人" % match_manager.survivors().size()
	if kill_target > 0:
		return "再拿 %d 殺就贏了" % (kill_target - own.kills)
	push_error("[GameResult] 沒有殺數目標、玩家沒贏也沒倒下，不該走到結算")
	return ""


# ---------- 聯賽 ----------

func _league_won() -> bool:
	return _game.league != null and _game.match_manager.winner == _game.player


## 聯賽那一行與兩顆按鈕的字。這時這一場已經記進進度了（GameManager）。
func _fill_league() -> void:
	for child in _league_line.get_children():
		_league_line.remove_child(child)
		child.queue_free()
	var league := _game.league
	_league_line.visible = league != null or _game.career != null
	if _game.career != null:
		_league_line.add_child(CareerLootLine.new(_game.career_match))
		again_button.text = "去商店"
		return
	if league == null:
		return
	var venue := league.venue_data()
	var words := "輸了沒關係，卡片和裝備都還在"
	again_button.text = "再打一次"
	home_button.text = "回聯賽"
	if _league_won():
		home_button.text = "回主畫面"
		again_button.text = "看結局" if league.finished else "去選一張卡"
		if league.finished:
			words = "你打贏了整個聯賽"
		elif league.wins_left() == 0:
			words = "%s打完了，可以升級了" % venue["name"]
		else:
			words = "%s，再贏 %d 場就升級" % [venue["name"], league.wins_left()]
	_league_line.add_child(LeagueStyle.win_row(league.wins, venue["win_goal"], WIN_SIDE))
	_league_line.add_child(_make_label(words, REASON_SIZE, ResultSkin.current().text))


# ---------- 右欄 ----------

func _fill_column() -> void:
	_steps.assign(_steps.filter(func(step: Dictionary) -> bool: return not _column.is_ancestor_of(step["control"])))
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	var fresh := _game.achievements.fresh
	var at := COLUMN_AT
	if _on_road():
		_add_road_lines(at)
		at += COLUMN_EVERY
		# 頭目站只列這一場拿到的成就；沒拿到就不放「快拿到了」那些，面板短短的就好。
		if fresh.is_empty():
			return
	else:
		_add_places(PLACE_ROWS if fresh.is_empty() else PLACE_ROWS_WITH_GOT, at)
	at += COLUMN_EVERY
	var gap := Control.new()
	gap.custom_minimum_size.y = maxf(SECTION_GAP - COLUMN_GAP, 0.0)
	_column.add_child(gap)
	if not fresh.is_empty():
		var head := HBoxContainer.new()
		var got := _make_head("拿到 %d 個成就" % fresh.size())
		got.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(got)
		if fresh.size() > MAX_GOT:
			head.add_child(_make_head("還有 %d 個" % (fresh.size() - MAX_GOT)))
		_add_row(head, at)
		for entry in fresh.slice(0, MAX_GOT):
			_add_row(_make_badge_row(entry, true), at, &"pickup")
			at += COLUMN_EVERY
		return
	var next := Achievements.nearest(_progress(), 1)
	if not next.is_empty():
		_add_row(_make_head("快拿到了"), at)
		_add_row(_make_next_row(next[0]), at)
		return
	# 還沒有開始累積的：放一個還沒拿到的，讓人知道下次可以試什麼。
	var idea := _idea()
	if idea.is_empty():
		_add_row(_make_head("%d 個成就都拿到了" % Achievements.LIST.size()), at)
	else:
		_add_row(_make_head("下次試試看"), at)
		_add_row(_make_badge_row(idea, false), at)


## 「打進羅馬」頭目站：「打倒了瘋牛」一行大字，下面頭盔圖加這一場拿到幾個（打倒人拿的加上這一站多給的）。
func _add_road_lines(at: float) -> void:
	var boss := RunData.kind(_game.station["kinds"][0])
	assert(not boss.is_empty(), "頭目站的第一個對手查不到：%s" % _game.station["id"])
	var head := _make_ink(ROAD_BEAT_TEXT % boss["name"], ROAD_HEAD_SIZE, KitColors.OUTLINE)
	head.name = "Beat"
	_add_row(head, at)
	var loot := HBoxContainer.new()
	loot.name = "Loot"
	loot.add_theme_constant_override(&"separation", 10)
	loot.add_child(LeagueStyle.picture(HELMET, Vector2.ONE * ROAD_HELMET_SIDE))
	var count: int = _game.run_match.loot + (_game.station["helmets"] as int)
	var words := _make_ink(ROAD_LOOT_TEXT % count, GOT_NAME_SIZE, KitColors.CARD_TEXT)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	loot.add_child(words)
	_add_row(loot, at + COLUMN_EVERY)


## 名次表：第幾名、頭像、名字、打倒幾個。倒下幾次只有每人不只一條命（測試）才列：一條命時不是 0 就是 1，沒資訊。
func _add_places(most: int, at: float) -> void:
	var table := VBoxContainer.new()
	table.name = "Places"
	table.add_theme_constant_override(&"separation", 0)
	_add_row(table, at)
	var head := _make_place_row(null, false)
	head.add_child(_place_words("這場名次", HEAD_SIZE, KitColors.CARD_TEXT, 0.0))
	var with_deaths := _game.match_manager.max_lives() > 1
	for words: String in ["打倒", "倒下"] if with_deaths else ["打倒"]:
		head.add_child(_place_words(words, HEAD_SIZE, KitColors.CARD_TEXT, PLACE_COUNT_WIDTH))
	table.add_child(head)
	var shown := _ranking.slice(0, most)
	if not shown.has(_game.player):
		shown[most - 1] = _game.player
	for character: SlimeCharacter in shown:
		var own := character == _game.player
		var row := _make_place_row(character, own)
		row.add_child(_place_words(str(_ranking.find(character) + 1), HEAD_SIZE, KitColors.OUTLINE, 26.0))
		row.add_child(LeagueStyle.picture(avatar_of(character), Vector2.ONE * 28.0))
		row.add_child(_place_words(character.display_name, HEAD_SIZE, KitColors.OUTLINE, 0.0))
		var shown_kills := _game.match_manager.shown_kills(character)
		for count: int in [shown_kills, character.deaths] if with_deaths else [shown_kills]:
			row.add_child(_place_words(str(count), HEAD_SIZE, KitColors.OUTLINE, PLACE_COUNT_WIDTH))
		table.add_child(row)


## 名次表的一列。自己那一列底下墊一塊亮黃的色塊。
func _make_place_row(character: SlimeCharacter, own: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Place_%s" % ("head" if character == null else character.name)
	row.custom_minimum_size.y = PLACE_ROW_HEIGHT
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	if own:
		var back := Kit.flat_box(KitColors.PIP, OWN_ROW_RADIUS, OWN_ROW_BORDER)
		row.draw.connect(func() -> void: row.draw_style_box(back, Rect2(Vector2(-OWN_ROW_GROW, 0.0), row.size + Vector2(OWN_ROW_GROW * 2.0, 0.0))))
	return row


## 名次表的一格字；width 是 0 就把剩下的寬度佔滿、靠左，太長就切掉。
func _place_words(text: String, font_size: int, color: Color, width: float) -> Label:
	var label := _make_ink(text, font_size, color)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.custom_minimum_size.x = width
	if width > 0.0:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
	return label


## 一場就拿得到、還沒拿到的，照玩過幾場輪流；都拿到了就給累積的；全部拿到是空的。
func _idea() -> Dictionary:
	var quick: Array[Dictionary] = []
	var slow: Array[Dictionary] = []
	for entry in Achievements.LIST:
		if _progress().has(entry["id"]):
			continue
		if Achievements.shows_progress(_progress(), entry):
			slow.append(entry)
		else:
			quick.append(entry)
	var pool := slow if quick.is_empty() else quick
	return {} if pool.is_empty() else pool[_progress().plays % pool.size()]


func _add_row(row: Control, at: float, sound := &"") -> void:
	_column.add_child(row)
	_add_step(row, at, sound)


func _make_head(text: String) -> Label:
	return _make_ink(text, HEAD_SIZE, KitColors.CARD_TEXT)


## 圖、名字、怎麼拿的。
func _make_badge_row(entry: Dictionary, lit: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Got_%s" % entry["id"]
	row.add_theme_constant_override(&"separation", 14)
	row.add_child(AchievementBadge.make(entry, lit, GOT_BADGE_SIDE))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(_make_ink(entry["name"], GOT_NAME_SIZE, KitColors.OUTLINE))
	var desc := _make_ink(entry["desc"], HEAD_SIZE, KitColors.CARD_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(desc)
	return row


## 圖、名字、幾分之幾、進度條。
func _make_next_row(entry: Dictionary) -> HBoxContainer:
	var amount := Achievements.amount(_progress(), entry)
	var row := HBoxContainer.new()
	row.name = "Next_%s" % entry["id"]
	row.add_theme_constant_override(&"separation", 14)
	row.add_child(AchievementBadge.make(entry, false, NEXT_BADGE_SIDE))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var line := HBoxContainer.new()
	words.add_child(line)
	var entry_name := _make_ink(entry["name"], HEAD_SIZE, KitColors.OUTLINE)
	entry_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(entry_name)
	line.add_child(_make_ink("%d / %d" % [amount, entry["goal"]], HEAD_SIZE, KitColors.OUTLINE))
	var bar := Kit.bar(Vector2(0.0, BAR_HEIGHT), KitColors.face(KitColors.Tone.YELLOW))
	bar.name = "Bar"
	bar.ratio = float(amount) / float(entry["goal"])
	words.add_child(bar)
	return row


# ---------- 名牌 ----------

## 腳下的名牌：一塊深色小牌，名字、擊殺的圖、幾個。自己那塊的字是淺綠的。
func _make_tag(character: SlimeCharacter) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = "Tag"
	tag.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.DARK, 12.0, 4.0, 4.0, 3.7, Vector2(12.0, 1.0)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	tag.add_child(row)
	var color := ResultSkin.current().own if character == _game.player else KitColors.WHITE
	row.add_child(_make_plain(character.display_name, color))
	var icon := TextureRect.new()
	icon.texture = Art.tex(KILL_ICON_PATH)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * 24.0
	row.add_child(icon)
	row.add_child(_make_plain(str(_game.match_manager.shown_kills(character)), color))
	return tag


## 名牌貼在腳下，左右不出安全區、不壓到右欄；疊到了就把別人的往上挪（自己那塊不動）。
func _place_tags() -> void:
	var camera := _game.camera_rig.camera
	var left := maxf(SafeArea.left, 0.0) + TAG_GAP
	var right := _board.position.x - TAG_GAP * 2.0
	var placed: Array[Rect2] = []
	for i in tags.size():
		var tag := tags[i]
		var at := camera.unproject_position(stage.foot_of(i))
		var box := Rect2(at + Vector2(-tag.size.x * 0.5, OWN_TAG_DROP if i == 0 else TAG_DROP), tag.size)
		box.position.x = clampf(box.position.x, left, maxf(right - tag.size.x, left))
		for other in placed:
			if other.grow(TAG_GAP).intersects(box):
				box.position.y = other.position.y - TAG_GAP - box.size.y
		placed.append(box)
		tag.position = box.position


# ---------- 出場 ----------

func _add_step(control: Control, at: float, sound := &"") -> void:
	_steps.append({"control": control, "at": at, "sound": sound})


func _end_time() -> float:
	var last := 0.0
	for step in _steps:
		last = maxf(last, step["at"])
	return last + FADE_TIME


func _process(delta: float) -> void:
	if not visible:
		return
	var before := _clock
	_clock += delta / maxf(Engine.time_scale, 0.001)
	for step in _steps:
		if step["sound"] != &"" and before < step["at"] and _clock >= step["at"]:
			Sfx.play(step["sound"], -3.0)
	_apply_steps()
	_place_tags()
	_cheer()


func _apply_steps() -> void:
	for step in _steps:
		var control: Control = step["control"]
		var ratio := clampf((_clock - step["at"]) / FADE_TIME, 0.0, 1.0)
		control.modulate.a = ratio
		if control is TouchButton:
			# 看不見的按鈕不收手指。
			control.visible = _clock >= step["at"]
		elif control == _title:
			_title.pivot_offset = _title.size * 0.5
			_title.scale = Vector2.ONE * lerpf(1.5, 1.0, 1.0 - pow(1.0 - ratio, 3.0))


## 點在按鈕外面：跳到最後。按鈕先收到手指，收了就不會傳到這裡。
func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or not is_visible_in_tree() or not _ui.visible:
		return
	if _clock >= BUTTONS_AT and not is_settled():
		skip()


# ---------- 成就頁 ----------

func _open_page() -> void:
	if page == null:
		page = AchievementPage.new()
		page.name = "AchievementPage"
		add_child(page)
		page.closed.connect(_ui.show)
	skip()
	_ui.hide()
	if _dot != null:
		_dot.hide()
	page.open(_progress())


# ---------- 版面 ----------

func _on_area_changed() -> void:
	if not visible:
		return
	_place()
	stage.frame_camera(_column.position.x, 0.0)


func _place() -> void:
	var canvas := SafeArea.canvas_size
	var left := SafeArea.margin_left(SIDE_MARGIN)
	var column_x := canvas.x - SafeArea.margin_right(SIDE_MARGIN) - COLUMN_WIDTH
	_title.position = Vector2(left, TITLE_Y)
	_title.reset_size()
	_reason.reset_size()
	_reason.position = Vector2(left + 4.0, _title.position.y + _title.size.y + LINE_GAP)
	_league_line.position = Vector2(left + 4.0, _reason.position.y + _reason.size.y + LINE_GAP)
	# 面板跟著內容長高（最下面多一截自己的厚度），連同下面的按鈕整疊放在畫面中間。
	_column.size = Vector2(COLUMN_WIDTH, 0.0)
	var board_height := _column.get_combined_minimum_size().y + BOARD_PAD.y * 2.0 + Kit.LIP + Kit.DEPTH
	var buttons_height := AGAIN_HEIGHT if _on_road() else AGAIN_HEIGHT + BUTTON_GAP + SMALL_HEIGHT
	var top := maxf((canvas.y - board_height - BUTTON_GAP - buttons_height) * 0.5, BOARD_TOP)
	_board.position = Vector2(column_x - BOARD_PAD.x, top)
	_board.size = Vector2(COLUMN_WIDTH + BOARD_PAD.x * 2.0, board_height)
	_column.position = Vector2(column_x, top + BOARD_PAD.y)
	var again_y := top + board_height + BUTTON_GAP
	var small_y := again_y + AGAIN_HEIGHT + BUTTON_GAP
	again_button.position = Vector2(column_x, again_y)
	achievements_button.position = Vector2(column_x, small_y)
	home_button.position = Vector2(column_x + (COLUMN_WIDTH + SMALL_GAP) * 0.5, small_y)
	_left_shade.position = Vector2.ZERO
	_left_shade.modulate.a = SHADE_NARROW if is_narrow() else 1.0
	_left_shade.size = Vector2(left - 112.0 + LEFT_SHADE, canvas.y)
	_right_shade.position = Vector2(column_x - RIGHT_SHADE_LEAD, 0.0)
	_right_shade.size = Vector2(canvas.x - _right_shade.position.x, canvas.y)


func _make_shade(offsets: PackedFloat32Array, alphas: PackedFloat32Array) -> TextureRect:
	var gradient := Gradient.new()
	var colors := PackedColorArray()
	for alpha in alphas:
		colors.append(Color(ResultSkin.current().shade, alpha))
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	return shade


func _add_button(button: TouchButton, button_name: String) -> void:
	button.name = button_name
	button.size = button.custom_minimum_size
	_ui.add_child(button)


## 壓在場地上的字：白字（或別的亮色）加深色描邊。
func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	Kit.style_text(label, font_size, color)
	return label


## 米白面板上的字：深色、不描邊。
func _make_ink(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	Kit.style_text(label, font_size, color, 0)
	return label


## 名牌（深色小牌）上的字。
func _make_plain(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	Kit.style_text(label, TAG_SIZE, color)
	return label
