class_name StartScreen
extends Node3D
## 開始畫面（App 一打開就是這裡）：遊戲名、站在旁邊的大劍客、一顆大大的「打進羅馬」。
## 角落：左上自己的名字與「改名」、右上「設定」（SettingsScreen）與「成就」（AchievementPage）、右下「授權」（LicensePage）；後三個打開時選單整個收起來。
## 背景是真的場地（跟對戰同一個 Arena，改了場地這裡也跟著變），上面淡淡壓暗一層。
## 遊戲名與大劍客在 StartTitle。樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）。
## 舊的三個入口（「新玩法：打上去」「進聯賽」「單場練習」）2026-12-27 起藏起來，見 OLD_MODES_SHOWN；單場練習那一頁還是舊的樣子。
## 命令列有 --autotest 或 --sim 開頭的參數（自動試玩、模擬）就直接進對戰，不停在這裡。

const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const LEAGUE_SCENE_PATH := "res://scenes/main/League.tscn"
const CAREER_SCENE_PATH := "res://scenes/main/Career.tscn"
const RUN_SCENE_PATH := "res://scenes/main/Run.tscn"
const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const SKIP_FLAG_PREFIXES: Array[String] = ["--autotest", "--sim"]
## 這兩個測試也是 --autotest 開頭，但要從開始畫面按進去。
const FROM_START_FLAGS: Array[String] = ["--autotest-career", "--autotest-run"]
## 選單流程測試（scripts/debug/menu_test.gd）。
const MENU_TEST_FLAG := "--menutest"
const MENU_TEST_SCRIPT := "res://scripts/debug/menu_test.gd"

## 2026-12-27 多米定：只留「打進羅馬」一個模式。另外三個入口先藏起來：按鈕照樣建（程式與測試都留著），只是不顯示、手指點不到。
## 要放回來把這個改成 true；確定不要了，再把那三顆按鈕、_build_practice() 與舊模式的場景一起刪。
const OLD_MODES_SHOWN := false

const DIFFICULTY_SIZE := Vector2(180.0, 84.0)
const DIFFICULTY_FONT_SIZE := 32
const DIFFICULTY_GAP := 12.0
## 主按鈕（含底下的厚度）。
const RUN_SIZE := Vector2(440.0, 128.0)
const RUN_FONT_SIZE := 60
## 兩個舊玩法並排一行。
const OLD_SIZE := Vector2(276.0, 84.0)
const OLD_FONT_SIZE := 30
const PRACTICE_SIZE := Vector2(564.0, 84.0)
const PRACTICE_FONT_SIZE := 34
## 單場練習那一頁：開始與返回多大、每排前面的小標題多寬。
const START_SIZE := Vector2(372.0, 88.0)
const START_FONT_SIZE := 38
const BACK_SIZE := Vector2(180.0, 88.0)
const CAPTION_WIDTH := 132.0
## 四種人數平分跟三個難度一樣寬的一排。
const FIGHTERS_SIZE := Vector2(132.0, 84.0)
## 有、沒有平分同樣寬的一排。
const ELITES_SIZE := Vector2(276.0, 84.0)
const SECTION_GAP := 20.0
const TITLE_GAP := 34.0
## 大劍客跟右邊那一欄隔多遠。
const HERO_GAP := 8.0
## 角落的授權鈕：大小、字多大、離畫面邊多遠（左右、上下，跟對戰畫面的 HUD 一樣）。
const LICENSE_SIZE := Vector2(104.0, 60.0)
const LICENSE_FONT_SIZE := 23
const CORNER_MARGIN := Vector2(28.0, 18.0)
## 左上角自己的名字與改名（鍵盤從下面跳出來也蓋不到）；右上角的成就。高度都含按鈕底下的厚度。
const TOP_BUTTON_HEIGHT := 66.0
const NAME_FONT_SIZE := 27
const NAME_EDIT_WIDTH := 300.0
const TOP_GAP := 12
const RENAME_SIZE := Vector2(108.0, TOP_BUTTON_HEIGHT)
const RENAME_FONT_SIZE := 26
const CONFIRM_SIZE := Vector2(124.0, TOP_BUTTON_HEIGHT)
const ACHIEVEMENTS_SIZE := Vector2(132.0, TOP_BUTTON_HEIGHT)
const ACHIEVEMENTS_FONT_SIZE := 28
## 「設定」在「成就」左邊。
const SETTINGS_SIZE := Vector2(108.0, TOP_BUTTON_HEIGHT)

var run_button: TouchButton
var career_button: TouchButton
var league_button: TouchButton
var practice_button: TouchButton
## 單場練習那一頁的「開始」「返回」與人數（人數 → 按鈕）。
var start_button: TouchButton
var practice_back: TouchButton
var fighter_buttons: Dictionary[int, TouchButton] = {}
var license_button: TouchButton
var license_page: LicensePage
var achievements_button: TouchButton
var achievement_page: AchievementPage
var settings_button: TouchButton
var settings_page: SettingsScreen
var name_label: Label
var rename_button: TouchButton
var name_edit: LineEdit
var rename_confirm: TouchButton
## 難度 → 那顆按鈕。
var difficulty_buttons: Dictionary[MatchSetup.Difficulty, TouchButton] = {}

## 單場練習有沒有菁英 → 那顆按鈕。
var elite_buttons: Dictionary[bool, TouchButton] = {}

var _menu: Control
var _safe: CenterContainer
var _corner: Control
var _difficulty := MatchSetup.Difficulty.NORMAL
var _fighters := 4
var _elites := true
var _title: Control
var _main_page: VBoxContainer
var _practice_page: VBoxContainer


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	for argument in arguments:
		for prefix in SKIP_FLAG_PREFIXES:
			if argument.begins_with(prefix) and not argument in FROM_START_FLAGS:
				_enter_match.call_deferred()
				return
	_build_background()
	_build_menu()
	_select(MatchSetup.load_difficulty())
	_select_fighters(_fighters)
	_select_elites(MatchSetup.load_elites())
	if MENU_TEST_FLAG in arguments:
		_start_test("MenuTest", MENU_TEST_SCRIPT)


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
	dim.color = KitColors.START_DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_build_name()
	_build_achievements()
	_build_settings()
	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(TITLE_GAP))
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var front := HBoxContainer.new()
	front.add_theme_constant_override(&"separation", int(HERO_GAP))
	_safe.add_child(front)
	front.add_child(StartTitle.make_hero())
	front.add_child(column)
	_title = StartTitle.make_title()
	column.add_child(_title)

	_main_page = _add_page(column, "MainPage")
	run_button = Kit.button("打進羅馬", KitColors.Tone.GREEN, RUN_SIZE, RUN_FONT_SIZE)
	run_button.name = "RunButton"
	run_button.add_theme_font_override(&"font", Kit.spaced_font(4))
	run_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	run_button.pressed.connect(_change_scene.bind(RUN_SCENE_PATH))
	_main_page.add_child(run_button)
	# 舊的三個入口：照樣建，OLD_MODES_SHOWN 是 false 時不顯示（看不到的按鈕不收手指）。
	var old := HBoxContainer.new()
	old.name = "OldModes"
	old.visible = OLD_MODES_SHOWN
	old.add_theme_constant_override(&"separation", int(DIFFICULTY_GAP))
	_main_page.add_child(old)
	career_button = LeagueStyle.button("新玩法：打上去", false, OLD_SIZE, OLD_FONT_SIZE)
	career_button.name = "CareerButton"
	career_button.pressed.connect(_enter_career)
	old.add_child(career_button)
	league_button = LeagueStyle.button("進聯賽", false, OLD_SIZE, OLD_FONT_SIZE)
	league_button.name = "LeagueButton"
	league_button.pressed.connect(_change_scene.bind(LEAGUE_SCENE_PATH))
	old.add_child(league_button)
	practice_button = LeagueStyle.button("單場練習", false, PRACTICE_SIZE, PRACTICE_FONT_SIZE)
	practice_button.name = "PracticeButton"
	practice_button.visible = OLD_MODES_SHOWN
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


## 單場練習：幾個人（場地大小與要打倒幾個照聯賽那一級）、電腦多強、要不要有菁英。不吃聯賽的卡片與裝備。
## 三排選項加大標題放不下，這一頁換成小橫幅。
func _build_practice(column: Control) -> void:
	_practice_page = _add_page(column, "PracticePage")
	_practice_page.hide()
	var heading := LeagueStyle.banner("單場練習")
	heading.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_practice_page.add_child(heading)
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
	var elites := _add_choice_row("菁英對手", "Elites")
	for value: bool in [true, false]:
		var button := TouchButton.create("有" if value else "沒有", TouchButton.Look.OPTION, ELITES_SIZE, DIFFICULTY_FONT_SIZE)
		button.pressed.connect(_on_elites_pressed.bind(value))
		elites.add_child(button)
		elite_buttons[value] = button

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
	_title.visible = not shown
	_main_page.visible = not shown
	_practice_page.visible = shown


func _select_fighters(count: int) -> void:
	_fighters = count
	for key in fighter_buttons:
		fighter_buttons[key].set_look(TouchButton.Look.OPTION_SELECTED if key == count else TouchButton.Look.OPTION)


func _start_practice() -> void:
	LeagueProgress.playing = false
	CareerProgress.playing = false
	RunProgress.playing = false
	for venue in LeagueData.VENUES:
		if venue["fighters"] == _fighters:
			MatchRules.next = LeagueData.match_rules(venue, _elites)
	_enter_match()


func _build_license() -> void:
	_corner = Control.new()
	_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(_corner)
	license_button = Kit.small_button("授權", KitColors.Tone.WHITE, LICENSE_SIZE, LICENSE_FONT_SIZE)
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


## 自己的名字與改名：按「改名」換成輸入框＋「確定」，存起來下一場就用新的。
func _build_name() -> void:
	var row := HBoxContainer.new()
	row.name = "NameRow"
	row.add_theme_constant_override(&"separation", TOP_GAP)
	_corner.add_child(row)
	# 名字：一塊深色小牌。
	name_label = Kit.plate(PlayerNames.player_name(), KitColors.Tone.DARK, NAME_FONT_SIZE)
	name_label.name = "NameLabel"
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	rename_button = Kit.small_button("改名", KitColors.Tone.WHITE, RENAME_SIZE, RENAME_FONT_SIZE)
	rename_button.name = "RenameButton"
	row.add_child(rename_button)
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.max_length = PlayerNames.MAX_LENGTH
	name_edit.custom_minimum_size = Vector2(NAME_EDIT_WIDTH, TOP_BUTTON_HEIGHT)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.style_field(name_edit)
	row.add_child(name_edit)
	rename_confirm = Kit.small_button("確定", KitColors.Tone.GREEN, CONFIRM_SIZE, ACHIEVEMENTS_FONT_SIZE)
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
	achievements_button = Kit.small_button("成就", KitColors.Tone.WHITE, ACHIEVEMENTS_SIZE, ACHIEVEMENTS_FONT_SIZE)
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


## 右上角「成就」左邊的「設定」：音量與震動。
func _build_settings() -> void:
	settings_button = Kit.small_button("設定", KitColors.Tone.WHITE, SETTINGS_SIZE, ACHIEVEMENTS_FONT_SIZE)
	settings_button.name = "SettingsButton"
	_corner.add_child(settings_button)
	settings_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	settings_button.offset_right = -ACHIEVEMENTS_SIZE.x - TOP_GAP
	settings_button.offset_left = settings_button.offset_right - SETTINGS_SIZE.x
	settings_button.offset_top = 0.0
	settings_button.offset_bottom = SETTINGS_SIZE.y

	settings_page = SettingsScreen.new()
	settings_page.name = "SettingsScreen"
	add_child(settings_page)
	settings_button.pressed.connect(func() -> void:
		_menu.hide()
		settings_page.open()
	)
	settings_page.closed.connect(_menu.show)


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


func _select_elites(value: bool) -> void:
	_elites = value
	for key in elite_buttons:
		elite_buttons[key].set_look(TouchButton.Look.OPTION_SELECTED if key == value else TouchButton.Look.OPTION)


func _on_elites_pressed(value: bool) -> void:
	_select_elites(value)
	MatchSetup.save_elites(value)


## 第一次玩直接開打（身上一個頭盔都沒有，商店什麼都買不起）；之後先到商店。
func _enter_career() -> void:
	var progress := CareerProgress.current()
	if progress.is_new():
		progress.start_match()
		_enter_match()
	else:
		_change_scene(CAREER_SCENE_PATH)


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
