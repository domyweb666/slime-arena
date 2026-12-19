class_name GameResult
extends Control
## 對戰結束畫面（頒獎台）：上面寫誰贏；左邊是前三名站在一、二、三名的台子上（第一名最高、站中間），
## 每個人頭上是名字、擊殺數與剩幾條命（出局寫出局），第四名以後排在台子下面；
## 右邊是趣味獎（MatchStats 挑的，一個獎一行：獎名＋得主＋一句數字說明）；最下面「再來一局」。
## 台子用平塗色票畫（兩種畫風共用），角色用各自的 2D 頭像圖（就是整隻史萊姆的樣子），不是 3D 模型。
## 內容放在一塊紫色面板上（九宮格撐開）。

signal restart_requested

const WIN_COLOR := Color(1.0, 0.86, 0.3)
const LOSE_COLOR := Color(0.85, 0.88, 0.95)

## 結算面板底圖：外框淡紫、內圈金邊、四角金色包角，中間是素色紫，用九宮格撐開。
const PANEL_TEXTURE_PATH := "ui/result_panel.png"
## 九宮格四邊切多寬（原圖 512，包角約 40，切 48 把包角和金邊整個留在角上不被拉）。
const PANEL_SLICE := 48.0
## 字離面板外緣多遠（左右、上下），要大於外框加金邊的寬度，字才不會壓到框。
const PANEL_PAD_X := 60.0
const PANEL_PAD_Y := 44.0

## 頭像：綠色（自己那一格）用綠色那張；AI 照身體顏色對（GameManager.AI_COLORS 的順序：紅、藍、黃）。
## 名字是隨機暱稱，所以照顏色對，不照名字。顏色對不到就不顯示頭像，不拿別人的頂替。
const PLAYER_AVATAR_PATH := "ui/avatar_player.png"
const AI_AVATAR_PATHS: Array[String] = [
	"ui/avatar_red.png",
	"ui/avatar_blue.png",
	"ui/avatar_yellow.png",
]
## 改名（結算畫面「改名」鈕）：下一局開始生效。
const RENAME_TEXT := "改名"
const RENAME_CONFIRM_TEXT := "確定"
const RENAME_SAVED_TEXT := "下一局就叫「%s」"
const CROWN_ICON_PATH := "ui/icon_crown.png"
## 第四名以後那一行、趣味獎那一行的頭像邊長。
const ROW_AVATAR_SIZE := 34.0

## 頒獎台：一、二、三名台子的高度、每座台子多寬、台子之間的空隙、台子外框多粗與圓角、
## 台面上緣一條亮色多高、名次數字多大。站在台上的頭像多大（第一名大一點）、冠軍頭上的皇冠多大。
const PODIUM_HEIGHTS: Array[float] = [130.0, 98.0, 78.0]
## 頒獎台那一排固定多高（要放得下第一名：皇冠＋名字＋擊殺＋頭像＋台子），台子長出來時面板才不會跟著跳。
const PODIUM_ROW_HEIGHT := 360.0
const PODIUM_WIDTH := 150.0
const PODIUM_GAP := 8.0
const PODIUM_BORDER := 4
const PODIUM_CORNER := 6
const PODIUM_TOP_STRIP := 14.0
const PODIUM_NUMBER_SIZE := 40
const PODIUM_AVATAR_SIZES: Array[float] = [110.0, 92.0, 92.0]
const CROWN_SIZE := 40.0
## 台子顏色（本色、台面亮色）：第一名琥珀、第二名淺木色、第三名木色（金銀銅的意思，照平塗色票）。
const PODIUM_COLORS: Array[Color] = [FlatPalette.AMBER, FlatPalette.WALL, FlatPalette.WALL_MID]
const PODIUM_TOP_COLORS: Array[Color] = [FlatPalette.CREAM, FlatPalette.WALL_LIGHT, FlatPalette.WALL]
## 左右兩大塊（頒獎台、趣味獎）之間的空隙。
const BODY_GAP := 40.0
## 台子從底下長出來、頭像彈出來花幾秒；第一名、第二名、第三名依序晚多少出來（真實時間）。
const RISE_TIME := 0.35
const RISE_STAGGER := [0.3, 0.15, 0.0]
## 趣味獎的標題。
const AWARDS_HEADER := "趣味獎"
const AWARDS_NONE := "這場沒有人拿到趣味獎"
## 面板最底下的素材致謝（EEE 葉子包可商用，但授權要求標作者）：字多大、多淡。
const CREDIT_TEXT := "場景素材：Emerald Eel Entertainment"
const CREDIT_FONT_SIZE := 16
const CREDIT_ALPHA := 0.6

## 頒獎台上的人，照名次 1、2、3（測試看順序用）。
var podium_characters: Array[SlimeCharacter] = []
## 這次發出去的趣味獎（MatchStats.pick_awards 的結果）。
var awards: Array[Dictionary] = []

var _match: MatchManager
var _stats: MatchStats
var _title: Label
var _podium_row: HBoxContainer
var _others: VBoxContainer
var _award_list: VBoxContainer
## 改名鈕與輸入框（自動試玩要點）。
var rename_button: Button
var name_edit: LineEdit


## 這個角色的頭像；對不到就回 null（呼叫的地方要把頭像藏起來）。HUD 排名欄也用這個。
static func avatar_of(character: SlimeCharacter) -> Texture2D:
	if character.is_local_player or character.body_color == GameManager.player_color():
		return Art.tex(PLAYER_AVATAR_PATH)
	var look := GameManager.ai_colors().find(character.body_color)
	if look < 0 or look >= AI_AVATAR_PATHS.size():
		return null
	return Art.tex(AI_AVATAR_PATHS[look])


## 由 HUD 在對戰開始時交進來：命數要問 MatchManager，趣味獎要問 MatchStats。
func setup(match_manager: MatchManager, stats: MatchStats) -> void:
	_match = match_manager
	_stats = stats


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "ResultPanel"
	panel.add_theme_stylebox_override(&"panel", _make_panel_style())
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", 14)
	panel.add_child(column)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", 56)
	_title.add_theme_constant_override(&"outline_size", 10)
	_title.add_theme_color_override(&"font_outline_color", Color.BLACK)
	column.add_child(_title)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", int(BODY_GAP))
	column.add_child(body)

	# 左邊：頒獎台（台子底部對齊），底下是第四名以後。
	var left := VBoxContainer.new()
	left.add_theme_constant_override(&"separation", 8)
	body.add_child(left)
	_podium_row = HBoxContainer.new()
	_podium_row.name = "Podium"
	_podium_row.add_theme_constant_override(&"separation", int(PODIUM_GAP))
	_podium_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_podium_row.custom_minimum_size.y = PODIUM_ROW_HEIGHT
	left.add_child(_podium_row)
	_others = VBoxContainer.new()
	_others.name = "Others"
	_others.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(_others)

	# 右邊：趣味獎，上下置中。
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override(&"separation", 10)
	body.add_child(right)
	var header := _make_label(AWARDS_HEADER, 28, FlatPalette.AMBER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(header)
	_award_list = VBoxContainer.new()
	_award_list.name = "Awards"
	_award_list.add_theme_constant_override(&"separation", 8)
	right.add_child(_award_list)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", 20)
	column.add_child(buttons)
	var again := Button.new()
	again.text = "再來一局"
	again.custom_minimum_size = Vector2(280.0, 72.0)
	again.add_theme_font_size_override(&"font_size", 32)
	again.pressed.connect(func() -> void: restart_requested.emit())
	buttons.add_child(again)
	_build_rename(buttons)
	# 場景素材致謝（EEE 葉子包授權要求標作者）：面板最底下一行小字，淡一點不搶畫面。
	var credit := _make_label(CREDIT_TEXT, CREDIT_FONT_SIZE, FlatPalette.CREAM)
	credit.name = "Credit"
	credit.modulate.a = CREDIT_ALPHA
	column.add_child(credit)
	hide()


## 改名：按「改名」換成輸入框＋「確定」，存起來下一局生效。
func _build_rename(buttons: HBoxContainer) -> void:
	rename_button = Button.new()
	rename_button.name = "RenameButton"
	rename_button.text = RENAME_TEXT
	rename_button.custom_minimum_size = Vector2(160.0, 72.0)
	rename_button.add_theme_font_size_override(&"font_size", 28)
	buttons.add_child(rename_button)

	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = PlayerNames.MAX_LENGTH
	name_edit.custom_minimum_size = Vector2(260.0, 72.0)
	name_edit.add_theme_font_size_override(&"font_size", 28)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.hide()
	buttons.add_child(name_edit)

	var confirm := Button.new()
	confirm.name = "RenameConfirm"
	confirm.text = RENAME_CONFIRM_TEXT
	confirm.custom_minimum_size = Vector2(120.0, 72.0)
	confirm.add_theme_font_size_override(&"font_size", 28)
	confirm.hide()
	buttons.add_child(confirm)

	rename_button.pressed.connect(func() -> void:
		rename_button.hide()
		name_edit.text = PlayerNames.player_name()
		name_edit.show()
		confirm.show()
		name_edit.grab_focus()
		name_edit.select_all()
	)
	var submit := func(_text: String = "") -> void:
		if PlayerNames.save_player_name(name_edit.text):
			rename_button.text = RENAME_SAVED_TEXT % PlayerNames.player_name()
		name_edit.hide()
		confirm.hide()
		rename_button.show()
	confirm.pressed.connect(submit)
	name_edit.text_submitted.connect(submit)


func show_result(winner: SlimeCharacter, ranking: Array[SlimeCharacter]) -> void:
	assert(_match != null and _stats != null, "GameResult 要先呼叫 setup() 才能顯示結算")
	assert(not ranking.is_empty(), "結算排名不能是空的")
	var player_won := winner.is_local_player
	_title.text = "你贏了！" if player_won else "%s 獲勝" % winner.display_name
	_title.add_theme_color_override(&"font_color", WIN_COLOR if player_won else LOSE_COLOR)
	for container: Node in [_podium_row, _others, _award_list]:
		for child in container.get_children():
			child.queue_free()

	podium_characters = ranking.slice(0, mini(3, ranking.size()))
	# 由左到右：第二名、第一名、第三名。
	for place: int in [1, 0, 2]:
		if place < podium_characters.size():
			_podium_row.add_child(_make_podium_slot(place, podium_characters[place]))
	for i in range(podium_characters.size(), ranking.size()):
		_others.add_child(_make_other_row(i, ranking[i]))

	awards = _stats.pick_awards()
	for award in awards:
		_award_list.add_child(_make_award_row(award))
	if awards.is_empty():
		_award_list.add_child(_make_label(AWARDS_NONE, 22, FlatPalette.CREAM))
	show()


## 一座台子：最上面名字、擊殺與命數，中間頭像（冠軍頭上戴皇冠），底下台子（名次數字），由下往上長出來。
func _make_podium_slot(place: int, character: SlimeCharacter) -> VBoxContainer:
	var slot := VBoxContainer.new()
	slot.name = "PodiumSlot%d" % (place + 1)
	slot.alignment = BoxContainer.ALIGNMENT_END
	slot.size_flags_vertical = Control.SIZE_SHRINK_END
	slot.custom_minimum_size.x = PODIUM_WIDTH
	slot.add_theme_constant_override(&"separation", 2)

	if place == 0:
		var crown := TextureRect.new()
		crown.texture = Art.tex(CROWN_ICON_PATH)
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crown.custom_minimum_size = Vector2.ONE * CROWN_SIZE
		slot.add_child(crown)
	var name_label := _make_label(character.display_name, 28, character.body_color.lerp(Color.WHITE, 0.35))
	slot.add_child(name_label)
	slot.add_child(_make_label(_score_text(character), 20, FlatPalette.CREAM))

	var avatar := TextureRect.new()
	avatar.name = "Avatar"
	avatar.texture = avatar_of(character)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.custom_minimum_size = Vector2.ONE * PODIUM_AVATAR_SIZES[place]
	slot.add_child(avatar)

	var block := Panel.new()
	block.name = "Block"
	block.custom_minimum_size = Vector2(PODIUM_WIDTH, PODIUM_HEIGHTS[place])
	block.clip_contents = true
	block.add_theme_stylebox_override(&"panel", _block_style(PODIUM_COLORS[place]))
	slot.add_child(block)
	var strip := Panel.new()
	strip.add_theme_stylebox_override(&"panel", _strip_style(PODIUM_TOP_COLORS[place]))
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.offset_left = PODIUM_BORDER
	strip.offset_right = -PODIUM_BORDER
	strip.offset_top = PODIUM_BORDER
	strip.offset_bottom = PODIUM_BORDER + PODIUM_TOP_STRIP
	block.add_child(strip)
	var number := _make_label(str(place + 1), PODIUM_NUMBER_SIZE, FlatPalette.CREAM)
	number.add_theme_constant_override(&"outline_size", 12)
	number.add_theme_color_override(&"font_outline_color", FlatPalette.INK)
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.offset_top = PODIUM_TOP_STRIP
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	block.add_child(number)

	# 台子從 0 長到原本的高度、頭像從小彈到原大（真實時間，不受慢動作影響）。
	var full_height: float = PODIUM_HEIGHTS[place]
	block.custom_minimum_size.y = 0.0
	avatar.pivot_offset = avatar.custom_minimum_size * 0.5
	avatar.scale = Vector2.ZERO
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_interval(RISE_STAGGER[place])
	tween.tween_property(block, ^"custom_minimum_size:y", full_height, RISE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(avatar, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return slot


## 第四名以後：一行「名次. 頭像 名字　擊殺　命數」。
func _make_other_row(index: int, character: SlimeCharacter) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.add_child(_make_label("%d." % (index + 1), 24, FlatPalette.CREAM))
	row.add_child(_make_avatar(character))
	row.add_child(_make_label(
		"%s　%s" % [character.display_name, _score_text(character)], 24,
		character.body_color.lerp(Color.WHITE, 0.35),
	))
	return row


## 趣味獎一行：獎名（琥珀色）、得主頭像與名字、一句數字說明。
func _make_award_row(award: Dictionary) -> HBoxContainer:
	var winner: SlimeCharacter = award["winner"]
	var row := HBoxContainer.new()
	row.name = "Award_%s" % award["id"]
	row.add_theme_constant_override(&"separation", 10)
	var title := _make_label(award["title"], 26, FlatPalette.AMBER)
	title.custom_minimum_size.x = 112.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(title)
	row.add_child(_make_avatar(winner))
	row.add_child(_make_label(winner.display_name, 24, winner.body_color.lerp(Color.WHITE, 0.35)))
	row.add_child(_make_label(award["detail"], 22, FlatPalette.CREAM))
	return row


## 「N 殺｜剩 N 條命」，出局的寫「N 殺｜出局」。
func _score_text(character: SlimeCharacter) -> String:
	var life_text := "出局" if _match.is_eliminated(character) else "剩 %d 條命" % _match.lives_left(character)
	return "%d 殺｜%s" % [character.kills, life_text]


## 對不到頭像時留一格同寬的空位，字才不會跟別行錯開。
func _make_avatar(character: SlimeCharacter) -> TextureRect:
	var avatar := TextureRect.new()
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.custom_minimum_size = Vector2.ONE * ROW_AVATAR_SIZE
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar.texture = avatar_of(character)
	return avatar


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 6)
	label.add_theme_color_override(&"font_outline_color", FlatPalette.INK)
	return label


## 台子：本色、深色粗外框、上面兩角小圓角。
func _block_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = FlatPalette.INK
	style.set_border_width_all(PODIUM_BORDER)
	style.corner_radius_top_left = PODIUM_CORNER
	style.corner_radius_top_right = PODIUM_CORNER
	return style


## 台面上緣那條亮色（沒有外框）。
func _strip_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style


func _make_panel_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = Art.tex(PANEL_TEXTURE_PATH)
	style.set_texture_margin_all(PANEL_SLICE)
	style.content_margin_left = PANEL_PAD_X
	style.content_margin_right = PANEL_PAD_X
	style.content_margin_top = PANEL_PAD_Y
	style.content_margin_bottom = PANEL_PAD_Y
	return style
