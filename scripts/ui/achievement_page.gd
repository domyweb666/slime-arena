class_name AchievementPage
extends CanvasLayer
## 成就頁：一排 5 個，點一個在最下面看怎麼拿；一場一場累積的還會寫現在幾分之幾。
## 新拿到的右上角有小紅點，打開過這一頁就算看過，下次就沒有了。開始畫面與結算都能進來，返回發 closed，由叫它的人接回去。
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：深紫的頁面底色、上面一條標題緞帶、左上白色的「返回」、
## 選到的那一格墊一塊有亮邊的深色塊、最下面一塊米白的牌子寫怎麼拿。

signal closed

## 蓋在 HUD（1）、決勝特寫（2）、暫停（3）上面。
const LAYER := 4
const COLUMNS := 5
const CELL := Vector2(259.0, 172.0)
const FIRST_ROW_Y := 176.0
const BADGE_SIDE := 96.0
## 圓牌的中心比那一格的中心高多少；名字的中心低多少。
const BADGE_LIFT := 6.0
const NAME_DROP := 80.0
const NAME_SIZE := 23
## 選到的那一格的框（從那一格的中心量）；框外面的亮邊、亮邊外的深色邊多粗。
const FRAME := Rect2(-98.0, -62.0, 196.0, 166.0)
const FRAME_RADIUS := 20.0
const FRAME_RING := 4.0
const FRAME_RING_EDGE := 3.0
## 標題緞帶的上緣離畫面上緣多遠、字多大、斜幾度。
const TITLE_TOP := 8.0
const TITLE_SIZE := 38
const TITLE_TILT := -1.5
## 最下面那塊說明：中心多高、整塊多高、字多大、字離左右描邊多遠。
const DETAIL_Y := 655.0
const DETAIL_HEIGHT := 46.0
const DETAIL_SIZE := 24
const DETAIL_PAD := 22.0
const BACK_SIZE := Vector2(132.0, 64.0)
const BACK_FONT_SIZE := 26
const MARGIN := Vector2(28.0, 18.0)

var progress: AchievementProgress
var back_button: TouchButton
var picked := 0
## 這次打開時還沒看過的 id（小紅點）。
var dots: Dictionary[String, bool] = {}

var _board: Control
var _title: KitRibbon
var _frame: KitBox
var _detail: KitBox


func _ready() -> void:
	layer = LAYER
	add_child(Kit.backdrop())
	_frame = Kit.box(KitColors.Tone.DARK, FRAME_RADIUS, Kit.DEPTH, 0.0)
	_frame.ring = FRAME_RING
	_frame.ring_edge = FRAME_RING_EDGE
	_detail = Kit.box(KitColors.Tone.CREAM, 14.0, 4.0, 4.0, 3.7)
	_board = Control.new()
	_board.name = "Board"
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.draw.connect(_paint)
	add_child(_board)
	_title = Kit.ribbon("成就", KitColors.Tone.RED, TITLE_SIZE)
	_title.name = "Title"
	_title.tilt = TITLE_TILT
	add_child(_title)
	back_button = Kit.small_button("返回", KitColors.Tone.WHITE, BACK_SIZE, BACK_FONT_SIZE)
	back_button.name = "BackButton"
	back_button.pressed.connect(close)
	add_child(back_button)
	SafeArea.changed.connect(_place)
	_place()
	hide()


## 先選剛拿到的；沒有就選第一個還沒拿到的；全部拿到了選第一個。
func open(save: AchievementProgress) -> void:
	progress = save
	dots.clear()
	picked = -1
	var first_missing := 0
	for i in range(Achievements.LIST.size() - 1, -1, -1):
		var id: String = Achievements.LIST[i]["id"]
		if progress.is_unseen(id):
			dots[id] = true
			picked = i
		if not progress.has(id):
			first_missing = i
	if picked < 0:
		picked = first_missing
	if progress.has_unseen():
		progress.mark_all_seen()
		progress.save()
	_title.text = "成就　%d / %d" % [progress.got_count(), Achievements.LIST.size()]
	_place()
	show()


func close() -> void:
	hide()
	closed.emit()


func cell_center(index: int) -> Vector2:
	var area := SafeArea.rect()
	var step := minf(CELL.x, (area.size.x - MARGIN.x * 2.0) / COLUMNS)
	@warning_ignore("integer_division")
	return Vector2(area.get_center().x + step * (index % COLUMNS - (COLUMNS - 1) * 0.5), FIRST_ROW_Y + CELL.y * (index / COLUMNS))


func detail_text() -> String:
	var entry := Achievements.LIST[picked]
	var line := "%s：%s" % [entry["name"], entry["desc"]]
	if Achievements.shows_progress(progress, entry):
		line += "（現在 %d / %d）" % [Achievements.amount(progress, entry), entry["goal"]]
	return line


func _place() -> void:
	back_button.position = Vector2(SafeArea.margin_left(MARGIN.x), SafeArea.margin_top(MARGIN.y))
	_title.reset_size()
	_title.position = Vector2(SafeArea.rect().get_center().x - _title.size.x * 0.5, SafeArea.margin_top(TITLE_TOP))
	_board.queue_redraw()


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if not visible or touch == null:
		return
	# 整頁蓋住後面，手指不往下傳。
	get_viewport().set_input_as_handled()
	if not touch.pressed:
		return
	for i in Achievements.LIST.size():
		if Rect2(cell_center(i) + FRAME.position, FRAME.size).has_point(touch.position):
			picked = i
			dots.erase(Achievements.LIST[i]["id"])
			_board.queue_redraw()


func _paint() -> void:
	if progress == null:
		return
	var skin := ResultSkin.current()
	var font := _board.get_theme_default_font()
	for i in Achievements.LIST.size():
		var entry := Achievements.LIST[i]
		var got := progress.has(entry["id"])
		var center := cell_center(i)
		if i == picked:
			_board.draw_style_box(_frame, Rect2(center + FRAME.position, FRAME.size))
		AchievementBadge.paint(_board, center - Vector2(0.0, BADGE_LIFT), BADGE_SIDE, entry["icon"], got)
		if dots.has(entry["id"]):
			AchievementBadge.paint_dot(_board, center + Vector2(40.0, -44.0))
		Kit.draw_text(_board, font, center + Vector2(0.0, NAME_DROP), entry["name"], NAME_SIZE, skin.text if got else skin.name_off)
	# 最下面：一塊米白的牌子，深色字寫選到的那一個怎麼拿。
	var words := detail_text()
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, DETAIL_SIZE).x + (DETAIL_PAD + _detail.border) * 2.0
	var plate := Rect2(SafeArea.rect().get_center().x - width * 0.5, DETAIL_Y - DETAIL_HEIGHT * 0.5, width, DETAIL_HEIGHT)
	_board.draw_style_box(_detail, plate)
	Kit.draw_text(_board, font, _detail.face_rect(plate).get_center(), words, DETAIL_SIZE, KitColors.OUTLINE, 0)
