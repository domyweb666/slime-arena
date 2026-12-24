class_name StartScreen
extends Node3D
## 開始畫面（App 一打開就是這裡）：遊戲名、「進聯賽」、「單場練習」。單場練習點開才選幾個人、電腦多強。
## 右下角另有一顆小小的「授權」（LicensePage），打開時選單整個收起來。
## 背景是真的場地（跟對戰同一個 Arena，改了場地這裡也跟著變），上面壓暗一層。
## 遊戲名四個字後面各探出一隻史萊姆，用結算畫面同一套頭像圖；字的畫法跟「決勝！」一樣。
## 命令列有 --autotest 或 --sim 開頭的參數（自動試玩、模擬）就直接進對戰，不停在這裡。

const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const LEAGUE_SCENE_PATH := "res://scenes/main/League.tscn"
const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const SKIP_FLAG_PREFIXES: Array[String] = ["--autotest", "--sim"]
## 選單流程測試（scripts/debug/menu_test.gd）。
const MENU_TEST_FLAG := "--menutest"
const MENU_TEST_SCRIPT := "res://scripts/debug/menu_test.gd"
## 切換整體風格的測試（scripts/debug/look_test.gd）。
const LOOK_TEST_FLAG := "--looktest"
const LOOK_TEST_SCRIPT := "res://scripts/debug/look_test.gd"

const TITLE_TEXT := "跳斬大戰"
const TITLE_FONT_SIZE := 150
const TITLE_OUTLINE := 26
const TITLE_SHADOW_OFFSET := Vector2i(6, 10)
## 字跟字中心隔多遠、字後面的史萊姆多大（下半截被字擋住；中心比字的中心高多少在 LookSkin.title_slime_lift）。
const TITLE_SPACING := 176.0
const SLIME_SIZE := 168.0
const SLIME_TEXTURES: Array[String] = [
	"ui/avatar_player.png", "ui/avatar_red.png", "ui/avatar_blue.png", "ui/avatar_yellow.png",
]
## 一個字的框：比字本身的行高大，字在框裡上下左右置中。
const TITLE_LETTER_BOX := Vector2(TITLE_SPACING, 260.0)
## 標題那一塊多高（含探出來的史萊姆）。
const TITLE_HEIGHT := 280.0
const DIFFICULTY_SIZE := Vector2(180.0, 84.0)
const DIFFICULTY_FONT_SIZE := 32
const DIFFICULTY_GAP := 12.0
const LEAGUE_SIZE := Vector2(564.0, 112.0)
const LEAGUE_FONT_SIZE := 48
const PRACTICE_SIZE := Vector2(564.0, 84.0)
const PRACTICE_FONT_SIZE := 34
## 單場練習那一頁：開始與返回多大、每排前面的小標題多寬。
const START_SIZE := Vector2(372.0, 88.0)
const START_FONT_SIZE := 38
const BACK_SIZE := Vector2(180.0, 88.0)
const CAPTION_WIDTH := 132.0
## 四種人數平分跟三個難度一樣寬的一排。
const FIGHTERS_SIZE := Vector2(132.0, 84.0)
const SECTION_GAP := 20.0
const TITLE_GAP := 44.0
## 角落的授權鈕：大小、字多大、離畫面邊多遠（左右、上下，跟對戰畫面的 HUD 一樣）。
const LICENSE_SIZE := Vector2(96.0, 52.0)
const LICENSE_FONT_SIZE := 22
## 左下角的整體風格鈕：點一下換下一個，後面的場地跟著換，選了會記住。
const LOOK_BUTTON_TEXT := "風格：%s"
const LOOK_BUTTON_SIZE := Vector2(232.0, 60.0)
const LOOK_BUTTON_FONT_SIZE := 26
const CORNER_MARGIN := Vector2(28.0, 18.0)
## 左上角自己的名字與改名（鍵盤從下面跳出來也蓋不到）；右上角的成就。
const TOP_BUTTON_HEIGHT := 60.0
const NAME_FONT_SIZE := 30
const NAME_EDIT_WIDTH := 300.0
const TOP_GAP := 14
const ACHIEVEMENTS_SIZE := Vector2(132.0, 60.0)

var league_button: TouchButton
var practice_button: TouchButton
## 單場練習那一頁的「開始」「返回」與人數（人數 → 按鈕）。
var start_button: TouchButton
var practice_back: TouchButton
var fighter_buttons: Dictionary[int, TouchButton] = {}
var license_button: TouchButton
var look_button: TouchButton
var license_page: LicensePage
var achievements_button: TouchButton
var achievement_page: AchievementPage
var name_label: Label
var rename_button: TouchButton
var name_edit: LineEdit
var rename_confirm: TouchButton
## 難度 → 那顆按鈕。
var difficulty_buttons: Dictionary[MatchSetup.Difficulty, TouchButton] = {}

var _menu: Control
var _safe: CenterContainer
var _corner: Control
var _difficulty := MatchSetup.Difficulty.NORMAL
var _fighters := 4
var _main_page: VBoxContainer
var _practice_page: VBoxContainer


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	for argument in arguments:
		for prefix in SKIP_FLAG_PREFIXES:
			if argument.begins_with(prefix):
				_enter_match.call_deferred()
				return
	_build_background()
	_build_menu()
	_select(MatchSetup.load_difficulty())
	_select_fighters(_fighters)
	if MENU_TEST_FLAG in arguments:
		_start_test("MenuTest", MENU_TEST_SCRIPT)
	if LOOK_TEST_FLAG in arguments:
		_start_test("LookTest", LOOK_TEST_SCRIPT)


func _build_background() -> void:
	# 上一場可能是大場地：開始畫面一律用預設的大小。
	ArenaBounds.set_diameter(Cfg.data.arena_diameter)
	add_child(ARENA_SCENE.instantiate())
	var camera_rig := CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)


func _build_menu() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "Menu"
	add_child(canvas)
	var dim := ColorRect.new()
	dim.color = UiStyle.skin().start_dim
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(dim)
	_menu = Control.new()
	_menu.name = "Root"
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(_menu)
	_safe = CenterContainer.new()
	_menu.add_child(_safe)
	_build_license()
	_build_look_button()
	_build_name()
	_build_achievements()
	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(TITLE_GAP))
	_safe.add_child(column)
	column.add_child(_make_title())

	_main_page = _add_page(column, "MainPage")
	league_button = LeagueStyle.button("進聯賽", true, LEAGUE_SIZE, LEAGUE_FONT_SIZE)
	league_button.name = "LeagueButton"
	league_button.pressed.connect(_change_scene.bind(LEAGUE_SCENE_PATH))
	_main_page.add_child(league_button)
	practice_button = LeagueStyle.button("單場練習", false, PRACTICE_SIZE, PRACTICE_FONT_SIZE)
	practice_button.name = "PracticeButton"
	practice_button.pressed.connect(_show_practice.bind(true))
	_main_page.add_child(practice_button)
	_build_practice(column)


func _add_page(parent: Control, page_name: String) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.name = page_name
	made.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	made.add_theme_constant_override(&"separation", int(SECTION_GAP))
	parent.add_child(made)
	return made


## 單場練習：幾個人（場地大小與要打倒幾個照聯賽那一級）、電腦多強。不吃聯賽的卡片與裝備。
func _build_practice(column: Control) -> void:
	_practice_page = _add_page(column, "PracticePage")
	_practice_page.hide()
	var people := _add_choice_row("幾個人", "Fighters")
	for venue in LeagueData.VENUES:
		var count: int = venue["fighters"]
		var button := TouchButton.create("%d 人" % count, TouchButton.Look.OPTION, FIGHTERS_SIZE, DIFFICULTY_FONT_SIZE)
		button.pressed.connect(_select_fighters.bind(count))
		people.add_child(button)
		fighter_buttons[count] = button
	var row := _add_choice_row("電腦多強", "Difficulty")
	for value: MatchSetup.Difficulty in MatchSetup.DIFFICULTY_NAMES:
		var button := TouchButton.create(
			MatchSetup.DIFFICULTY_NAMES[value], TouchButton.Look.OPTION, DIFFICULTY_SIZE, DIFFICULTY_FONT_SIZE
		)
		button.pressed.connect(_on_difficulty_pressed.bind(value))
		row.add_child(button)
		difficulty_buttons[value] = button

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override(&"separation", int(DIFFICULTY_GAP))
	_practice_page.add_child(foot)
	practice_back = LeagueStyle.button("返回", false, BACK_SIZE, PRACTICE_FONT_SIZE)
	practice_back.name = "PracticeBack"
	practice_back.pressed.connect(_show_practice.bind(false))
	foot.add_child(practice_back)
	start_button = LeagueStyle.button("開始", true, START_SIZE, START_FONT_SIZE)
	start_button.name = "StartButton"
	start_button.pressed.connect(_start_practice)
	foot.add_child(start_button)


func _add_choice_row(caption: String, row_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override(&"separation", int(DIFFICULTY_GAP))
	_practice_page.add_child(row)
	var words := LeagueStyle.label(caption, 28, UiStyle.skin().field_text)
	UiStyle.outlined_text(words, UiStyle.skin().field_text, UiStyle.skin().field_outline)
	words.custom_minimum_size.x = CAPTION_WIDTH
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	return row


func _show_practice(shown: bool) -> void:
	_main_page.visible = not shown
	_practice_page.visible = shown


func _select_fighters(count: int) -> void:
	_fighters = count
	for key in fighter_buttons:
		fighter_buttons[key].set_look(TouchButton.Look.OPTION_SELECTED if key == count else TouchButton.Look.OPTION)


func _start_practice() -> void:
	LeagueProgress.playing = false
	for venue in LeagueData.VENUES:
		if venue["fighters"] == _fighters:
			MatchRules.next = MatchRules.create(venue["fighters"], venue["kills"], venue["diameter"])
	_enter_match()


func _build_license() -> void:
	_corner = Control.new()
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(_corner)
	license_button = TouchButton.create("授權", TouchButton.Look.OPTION, LICENSE_SIZE, LICENSE_FONT_SIZE)
	license_button.name = "LicenseButton"
	_corner.add_child(license_button)
	license_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	license_button.offset_left = -LICENSE_SIZE.x
	license_button.offset_top = -LICENSE_SIZE.y
	license_button.offset_right = 0.0
	license_button.offset_bottom = 0.0

	license_page = LicensePage.new()
	license_page.name = "LicensePage"
	add_child(license_page)
	license_button.pressed.connect(func() -> void:
		_menu.hide()
		license_page.open()
	)
	license_page.closed.connect(_menu.show)


## 整體風格鈕：寫著現在是哪個風格。卡通、新場景沒有別的風格可換，就不放。
func _build_look_button() -> void:
	if not Art.is_flat() or Art.is_new_scene():
		return
	look_button = TouchButton.create(
		LOOK_BUTTON_TEXT % Art.skin().label, TouchButton.Look.OPTION, LOOK_BUTTON_SIZE, LOOK_BUTTON_FONT_SIZE
	)
	look_button.name = "LookButton"
	_corner.add_child(look_button)
	look_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	look_button.offset_left = 0.0
	look_button.offset_top = -LOOK_BUTTON_SIZE.y
	look_button.offset_right = LOOK_BUTTON_SIZE.x
	look_button.offset_bottom = 0.0
	look_button.pressed.connect(Art.next_look)


## 自己的名字與改名：按「改名」換成輸入框＋「確定」，存起來下一場就用新的。
func _build_name() -> void:
	var row := HBoxContainer.new()
	row.name = "NameRow"
	row.add_theme_constant_override(&"separation", TOP_GAP)
	_corner.add_child(row)
	name_label = Label.new()
	name_label.name = "NameLabel"
	name_label.text = PlayerNames.player_name()
	name_label.add_theme_font_size_override(&"font_size", NAME_FONT_SIZE)
	UiStyle.outlined_text(name_label, UiStyle.skin().field_text, UiStyle.skin().field_outline)
	row.add_child(name_label)
	rename_button = TouchButton.create("改名", TouchButton.Look.OPTION, Vector2(104.0, TOP_BUTTON_HEIGHT), 26)
	rename_button.name = "RenameButton"
	row.add_child(rename_button)
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = PlayerNames.MAX_LENGTH
	name_edit.custom_minimum_size = Vector2(NAME_EDIT_WIDTH, TOP_BUTTON_HEIGHT)
	name_edit.add_theme_font_size_override(&"font_size", 28)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.style_line_edit(name_edit)
	row.add_child(name_edit)
	rename_confirm = TouchButton.create("確定", TouchButton.Look.PRIMARY, Vector2(120.0, TOP_BUTTON_HEIGHT), 28)
	rename_confirm.name = "RenameConfirm"
	row.add_child(rename_confirm)
	_show_rename(false)
	rename_button.pressed.connect(func() -> void:
		name_edit.text = PlayerNames.player_name()
		_show_rename(true)
		# 只拿焦點不會進入輸入狀態（手機鍵盤不會跳出來），要再叫 edit()。
		name_edit.grab_focus()
		name_edit.edit()
		name_edit.select_all()
	)
	rename_confirm.pressed.connect(_submit_name)
	name_edit.text_submitted.connect(func(_text: String) -> void: _submit_name())


func _submit_name() -> void:
	if PlayerNames.save_player_name(name_edit.text):
		name_label.text = PlayerNames.player_name()
	_show_rename(false)


func _show_rename(editing: bool) -> void:
	name_label.visible = not editing
	rename_button.visible = not editing
	name_edit.visible = editing
	rename_confirm.visible = editing


func _build_achievements() -> void:
	achievements_button = TouchButton.create("成就", TouchButton.Look.OPTION, ACHIEVEMENTS_SIZE, 28)
	achievements_button.name = "AchievementsButton"
	_corner.add_child(achievements_button)
	achievements_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	achievements_button.offset_left = -ACHIEVEMENTS_SIZE.x
	achievements_button.offset_top = 0.0
	achievements_button.offset_right = 0.0
	achievements_button.offset_bottom = ACHIEVEMENTS_SIZE.y
	var progress := AchievementProgress.load_saved()
	var dot := AchievementBadge.add_dot(achievements_button)
	dot.visible = progress.has_unseen()

	achievement_page = AchievementPage.new()
	achievement_page.name = "AchievementPage"
	add_child(achievement_page)
	achievements_button.pressed.connect(func() -> void:
		_menu.hide()
		dot.hide()
		achievement_page.open(progress)
	)
	achievement_page.closed.connect(_menu.show)


## 遊戲名：一個字一個字擺，每個字後面一隻史萊姆。先畫全部史萊姆再畫字，字才不會被隔壁的蓋到。
func _make_title() -> Control:
	var holder := Control.new()
	holder.name = "Title"
	holder.custom_minimum_size = Vector2(TITLE_SPACING * TITLE_TEXT.length(), TITLE_HEIGHT)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var text_y := TITLE_HEIGHT - TITLE_FONT_SIZE * 0.5
	for i in TITLE_TEXT.length():
		var slime := TextureRect.new()
		slime.texture = Art.tex(SLIME_TEXTURES[i])
		slime.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slime.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slime.size = Vector2.ONE * SLIME_SIZE
		slime.position = Vector2(TITLE_SPACING * (i + 0.5), text_y - UiStyle.skin().title_slime_lift) - slime.size * 0.5
		holder.add_child(slime)
	for i in TITLE_TEXT.length():
		var letter := Label.new()
		letter.text = TITLE_TEXT[i]
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		letter.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
		letter.add_theme_color_override(&"font_color", UiStyle.skin().title)
		letter.add_theme_constant_override(&"outline_size", TITLE_OUTLINE)
		letter.add_theme_color_override(&"font_outline_color", UiStyle.skin().title_halo)
		letter.add_theme_color_override(&"font_shadow_color", UiStyle.skin().title_halo)
		letter.add_theme_constant_override(&"shadow_offset_x", TITLE_SHADOW_OFFSET.x)
		letter.add_theme_constant_override(&"shadow_offset_y", TITLE_SHADOW_OFFSET.y)
		letter.add_theme_constant_override(&"shadow_outline_size", TITLE_OUTLINE)
		holder.add_child(letter)
		letter.size = TITLE_LETTER_BOX
		letter.position = Vector2(TITLE_SPACING * (i + 0.5), text_y) - letter.size * 0.5
	return holder


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2.ZERO)
	SafeArea.inset(_corner, CORNER_MARGIN)


func _select(value: MatchSetup.Difficulty) -> void:
	_difficulty = value
	for key in difficulty_buttons:
		difficulty_buttons[key].set_look(
			TouchButton.Look.OPTION_SELECTED if key == value else TouchButton.Look.OPTION
		)


## 選了就存，下次打開還是這個。
func _on_difficulty_pressed(value: MatchSetup.Difficulty) -> void:
	_select(value)
	MatchSetup.save_difficulty(value)


func _enter_match() -> void:
	_change_scene(MATCH_SCENE_PATH)


func _change_scene(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("[StartScreen] 換不了場景 %s：%s" % [path, error_string(error)])


## 測試掛在整棵樹的最上層，換場景時才不會跟著不見；回到開始畫面時它已經在了，不重複掛。
func _start_test(node_name: String, script_path: String) -> void:
	if get_tree().root.has_node(NodePath(node_name)):
		return
	var test := Node.new()
	test.name = node_name
	test.set_script(load(script_path))
	get_tree().root.add_child.call_deferred(test)
