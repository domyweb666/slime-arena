class_name GameResult
extends Control
## 對戰結束畫面「場上慶祝」：鏡頭推近真的場地，前幾名在上面慶祝或難過（ResultStage），字與按鈕疊在兩邊。
## 外觀是聯賽那一套（LeagueStyle）：紅布標題、木板右欄。聯賽的場次左邊多一行「還要贏幾場」，
## 贏了大按鈕是去選卡，輸了是再打一次、旁邊可以回聯賽。
## 左上大字「你贏了！」或「第 N 名」加一句怎麼贏的、還差多少；每隻腳下一塊名牌（名字、擊殺數）；
## 右邊這局拿到的成就、快拿到的、「再來一局」「成就」「回主畫面」。
## 東西照 _clock 一個一個出來，點一下畫面就跳到最後。版面照設計稿 .uiux/風格與結算-2026-12-24/results.py。

signal restart_requested
signal home_requested
signal league_requested

const KILL_ICON_PATH := "ui/icon_kill.png"

## 離畫面邊多遠（有瀏海的那邊讓開瀏海）。
const SIDE_MARGIN := 36.0
const TITLE_Y := 26.0
const TITLE_SIZE := 64
## 窄螢幕（16:9）：大字小一點、左邊壓暗淡一點，左邊那隻才不會被蓋住。
const NARROW_WIDTH := 1400.0
const TITLE_SIZE_NARROW := 54
const SHADE_NARROW := 0.55
## 標題、一句話、聯賽那一行，上下隔多遠。
const LINE_GAP := 12.0
const WIN_SIDE := 36.0
## 右欄後面的木板比字往外多少。
const BOARD_PAD := Vector2(26.0, 28.0)
const REASON_SIZE := 26
const TEXT_OUTLINE := 8
## 右欄：寬、上緣；小標題與內文多大。
const COLUMN_WIDTH := 386.0
const COLUMN_Y := 46.0
const COLUMN_GAP := 12
const SECTION_GAP := 16.0
const HEAD_SIZE := 22
const GOT_NAME_SIZE := 30
const GOT_BADGE_SIDE := 104.0
const NEXT_BADGE_SIDE := 74.0
const BAR_HEIGHT := 14.0
## 一次最多列幾個新成就；列了兩個就只放一條「快拿到了」，不然放兩條。
const MAX_GOT := 2
const AGAIN_Y := 500.0
const AGAIN_HEIGHT := 80.0
const SMALL_Y := 600.0
const SMALL_HEIGHT := 60.0
const SMALL_GAP := 16.0
## 左右壓暗：左邊從邊緣往右淡掉多寬；右邊從右欄往左多寬開始變暗。
const LEFT_SHADE := 470.0
const RIGHT_SHADE_LEAD := 173.0
## 名牌離腳底多遠（自己那隻大一點）、名牌之間至少隔多遠、字多大。
const OWN_TAG_DROP := 26.0
const TAG_DROP := 16.0
const TAG_GAP := 4.0
const TAG_SIZE := 22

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
var _title: Label
var _reason: Label
## 聯賽那一行：贏了幾場的圓牌＋一句話（不是聯賽就收起來）。
var _league_line: HBoxContainer
var _board: Panel
var _column: VBoxContainer
var _left_shade: TextureRect
var _right_shade: TextureRect
var _dot: Control
var _clock := 0.0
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
	_left_shade = _make_shade(PackedFloat32Array([0.0, 1.0]), PackedFloat32Array([0.88, 0.0]))
	_right_shade = _make_shade(PackedFloat32Array([0.0, 0.3, 1.0]), PackedFloat32Array([0.0, 0.88, 0.95]))
	_ui = Control.new()
	_ui.name = "Ui"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	_title = _make_label("", TITLE_SIZE, ResultSkin.current().win)
	_title.name = "Title"
	_title.add_theme_font_override(&"font", LeagueStyle.TITLE_FONT)
	_title.add_theme_stylebox_override(&"normal", LeagueStyle.banner("").get_theme_stylebox(&"normal"))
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
	_board.add_theme_stylebox_override(&"panel", LeagueStyle.board())
	_ui.add_child(_board)
	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.custom_minimum_size.x = COLUMN_WIDTH
	_column.add_theme_constant_override(&"separation", COLUMN_GAP)
	_ui.add_child(_column)

	var small := Vector2((COLUMN_WIDTH - SMALL_GAP) * 0.5, SMALL_HEIGHT)
	again_button = _make_button("再來一局", TouchButton.Look.PRIMARY, Vector2(COLUMN_WIDTH, AGAIN_HEIGHT), 34, "AgainButton")
	again_button.pressed.connect(func() -> void: (league_requested if _league_won() else restart_requested).emit())
	achievements_button = _make_button("成就", TouchButton.Look.NORMAL, small, 24, "AchievementsButton")
	achievements_button.pressed.connect(_open_page)
	home_button = _make_button("回主畫面", TouchButton.Look.NORMAL, small, 24, "HomeButton")
	home_button.pressed.connect(func() -> void: (league_requested if _game.league != null and not _league_won() else home_requested).emit())
	SafeArea.changed.connect(_on_area_changed)
	hide()


func show_result(game: GameManager, winner: SlimeCharacter, ranking: Array[SlimeCharacter]) -> void:
	assert(not ranking.is_empty(), "結算排名不能是空的")
	_game = game
	# 贏家一定排第一（他出局之後才靠先前打飛的人湊滿目標殺數，排名會把他排在後面）。
	if ranking[0] != winner:
		ranking = ranking.duplicate()
		ranking.erase(winner)
		ranking.push_front(winner)
	var skin := ResultSkin.current()
	var won := winner == game.player
	_title.text = "你贏了！" if won else "第 %d 名" % (ranking.find(game.player) + 1)
	_title.add_theme_color_override(&"font_color", skin.win if won else skin.text)
	_reason.text = _reason_text(winner, ranking)
	_fill_league()
	_reason.add_theme_color_override(&"font_color", skin.text if won else skin.gold)

	_steps.clear()
	_clock = 0.0
	_add_step(_title, TITLE_AT, &"kill" if won else &"")
	_add_step(_reason, REASON_AT)
	_add_step(_league_line, REASON_AT)
	_add_step(_board, BUTTONS_AT)
	for button: TouchButton in [again_button, achievements_button, home_button]:
		_add_step(button, BUTTONS_AT)
	_fill_column()
	stage = ResultStage.new()
	stage.name = "ResultStage"
	game.add_child(stage)
	_place()
	stage.begin(game, winner, ranking, _column.position.x)
	for actor in stage.cast:
		var tag := _make_tag(actor["character"])
		tags.append(tag)
		_ui.add_child(tag)
		_add_step(tag, TAGS_AT)
	if _dot == null and _progress().has_unseen():
		_dot = AchievementBadge.add_dot(achievements_button)
	_apply_steps()
	show()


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


# ---------- 那一句話 ----------

## 贏：怎麼贏的。輸：還差多少。
func _reason_text(winner: SlimeCharacter, ranking: Array[SlimeCharacter]) -> String:
	var own := _game.player
	var match_manager := _game.match_manager
	var won := winner == own
	if won:
		if own.kills >= match_manager.rules.kill_target:
			return "第一個打倒 %d 個人" % match_manager.rules.kill_target
		if match_manager.survivors().size() <= 1:
			return "最後只剩你還站著"
		return "時間到，你打倒的最多"
	if match_manager.is_eliminated(own):
		return "你的命用完了"
	return "再打倒 %d 個人就贏了" % (match_manager.rules.kill_target - own.kills)


# ---------- 聯賽 ----------

func _league_won() -> bool:
	return _game.league != null and _game.match_manager.winner == _game.player


## 聯賽那一行與兩顆按鈕的字。這時這一場已經記進進度了（GameManager）。
func _fill_league() -> void:
	for child in _league_line.get_children():
		_league_line.remove_child(child)
		child.queue_free()
	var league := _game.league
	_league_line.visible = league != null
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
	if fresh.is_empty():
		# 沒有新的：右欄不空著，改放一個還沒拿到的，讓人知道下次可以試什麼。
		var idea := _idea()
		if idea.is_empty():
			_add_row(_make_head("15 個成就都拿到了"), at)
			for i in MAX_GOT:
				_add_row(_make_badge_row(Achievements.LIST[i], true), at)
		else:
			_add_row(_make_head("下次試試看"), at)
			_add_row(_make_badge_row(idea, false), at)
	else:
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
	at += COLUMN_EVERY
	var next := Achievements.nearest(_progress(), 1 if fresh.size() >= MAX_GOT else 2)
	if next.is_empty():
		return
	var gap := Control.new()
	gap.custom_minimum_size.y = maxf(SECTION_GAP - COLUMN_GAP, 0.0)
	_column.add_child(gap)
	_add_row(_make_head("快拿到了"), at)
	for entry in next:
		_add_row(_make_next_row(entry), at)
		at += COLUMN_EVERY * 0.5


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
	return _make_label(text, HEAD_SIZE, ResultSkin.current().head)


## 圖、名字、怎麼拿的。
func _make_badge_row(entry: Dictionary, lit: bool) -> HBoxContainer:
	var skin := ResultSkin.current()
	var row := HBoxContainer.new()
	row.name = "Got_%s" % entry["id"]
	row.add_theme_constant_override(&"separation", 14)
	row.add_child(AchievementBadge.make(entry, lit, GOT_BADGE_SIDE))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(_make_label(entry["name"], GOT_NAME_SIZE, skin.gold if lit else skin.text))
	var desc := _make_label(entry["desc"], HEAD_SIZE, skin.text)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(desc)
	return row


## 圖、名字、幾分之幾、進度條。
func _make_next_row(entry: Dictionary) -> HBoxContainer:
	var skin := ResultSkin.current()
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
	var entry_name := _make_label(entry["name"], HEAD_SIZE, skin.text)
	entry_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(entry_name)
	line.add_child(_make_label("%d / %d" % [amount, entry["goal"]], HEAD_SIZE, skin.text))
	var bar := Panel.new()
	bar.name = "Bar"
	bar.custom_minimum_size.y = BAR_HEIGHT
	bar.add_theme_stylebox_override(&"panel", UiStyle.flat(skin.bar_back, 7))
	words.add_child(bar)
	var fill := Panel.new()
	fill.add_theme_stylebox_override(&"panel", UiStyle.flat(skin.bar, 7))
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.anchor_right = float(amount) / float(entry["goal"])
	bar.add_child(fill)
	return row


# ---------- 名牌 ----------

func _make_tag(character: SlimeCharacter) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = "Tag"
	tag.add_theme_stylebox_override(&"panel", UiStyle.capsule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	tag.add_child(row)
	var color := ResultSkin.current().own if character == _game.player else UiStyle.skin().count_text
	row.add_child(_make_plain(character.display_name, color))
	var icon := TextureRect.new()
	icon.texture = Art.tex(KILL_ICON_PATH)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * 24.0
	row.add_child(icon)
	row.add_child(_make_plain(str(character.kills), color))
	return tag


## 名牌貼在腳下，左右不出安全區、不壓到右欄；疊到了就把別人的往上挪（自己那塊不動）。
func _place_tags() -> void:
	var camera := _game.camera_rig.camera
	var left := maxf(SafeArea.left, 0.0) + TAG_GAP
	var right := _column.position.x - TAG_GAP * 2.0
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
	_title.add_theme_font_size_override(&"font_size", TITLE_SIZE_NARROW if is_narrow() else TITLE_SIZE)
	_title.position = Vector2(left, TITLE_Y)
	_title.reset_size()
	_reason.reset_size()
	_reason.position = Vector2(left + 4.0, _title.position.y + _title.size.y + LINE_GAP)
	_league_line.position = Vector2(left + 4.0, _reason.position.y + _reason.size.y + LINE_GAP)
	_board.position = Vector2(column_x, COLUMN_Y) - BOARD_PAD
	_board.size = Vector2(COLUMN_WIDTH, AGAIN_Y - LeagueStyle.GAP_LARGE - COLUMN_Y - BOARD_PAD.y) + BOARD_PAD * Vector2(2.0, 2.0)
	_column.position = Vector2(column_x, COLUMN_Y)
	again_button.position = Vector2(column_x, AGAIN_Y)
	achievements_button.position = Vector2(column_x, SMALL_Y)
	home_button.position = Vector2(column_x + (COLUMN_WIDTH + SMALL_GAP) * 0.5, SMALL_Y)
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


func _make_button(label: String, look: TouchButton.Look, button_size: Vector2, font_size: int, button_name: String) -> TouchButton:
	var button := TouchButton.create(label, look, button_size, font_size)
	button.name = button_name
	LeagueStyle.dress_button(button, look == TouchButton.Look.PRIMARY)
	button.size = button_size
	_ui.add_child(button)
	return button


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	UiStyle.plain_text(label, color)
	# 壓在場地上，描一圈跟壓暗同色的邊才看得清楚。
	label.add_theme_constant_override(&"outline_size", TEXT_OUTLINE)
	label.add_theme_color_override(&"font_outline_color", ResultSkin.current().shade)
	return label


func _make_plain(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", TAG_SIZE)
	UiStyle.plain_text(label, color)
	return label
