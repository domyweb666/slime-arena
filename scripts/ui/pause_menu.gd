class_name PauseMenu
extends CanvasLayer
## 暫停選單（GameManager 建、開、關）：畫面壓暗，中間一條「暫停」的標題緞帶，下面四顆大按鈕：繼續／重新開始／回主畫面／設定。
## 「設定」打開設定頁（SettingsScreen，音量與震動）：選單先收起來，設定頁關掉再回來；選單被關掉時設定頁也一起關。
## 停不停住遊戲是 GameManager 的事，這裡只發訊號。
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：只有「繼續」是綠的，其他都是白的。
## 「打進羅馬」一條命、不能重打同一站：GameManager 會叫 use_run_labels()，後兩顆的字換成「整趟重來」「放棄這趟」；
## 再叫 show_hand()，按鈕左邊多一塊米白面板列出這一趟帶著的牌與強化（名字加一句說明，HandStrip.list）。舊模式沒有這一塊。

signal resume_requested
signal restart_requested
signal home_requested

const HandStrip := preload("res://scripts/ui/hand_strip.gd")
## 蓋在 HUD（1）與決勝特寫（2）上面。
const LAYER := 3
const TITLE_TEXT := "暫停"
const RUN_RESTART_TEXT := "整趟重來"
const RUN_HOME_TEXT := "放棄這趟"
const TITLE_FONT_SIZE := 49
## 按鈕多大（含底下的厚度）、主要那顆與其他兩顆的字多大、按鈕彼此隔多遠、標題跟第一顆隔多遠。
const BUTTON_SIZE := Vector2(340.0, 92.0)
const MAIN_FONT_SIZE := 40
const BUTTON_FONT_SIZE := 32
const BUTTON_GAP := 14.0
const TITLE_GAP := 26.0
## 「這一趟帶著的牌」那一塊跟按鈕隔多遠。
const HAND_GAP := 40.0

var resume_button: TouchButton
var restart_button: TouchButton
var home_button: TouchButton
var settings_button: TouchButton
var settings: SettingsScreen
## 「打進羅馬」這一趟帶著的牌與強化那一塊；別的玩法、手上什麼都沒有時是 null。
var hand_list: PanelContainer

var _backdrop: Control
var _safe: Control
## 左邊「帶著的牌」、右邊標題與按鈕，整排放在畫面中間。
var _row: HBoxContainer


func _ready() -> void:
	layer = LAYER
	# 整棵樹停住時，選單自己要能按。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backdrop = Kit.backdrop(false)
	add_child(_backdrop)
	_safe = CenterContainer.new()
	add_child(_safe)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override(&"separation", int(HAND_GAP))
	_safe.add_child(_row)

	var column := VBoxContainer.new()
	column.name = "PausePanel"
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override(&"separation", int(TITLE_GAP))
	_row.add_child(column)

	var title := Kit.ribbon(TITLE_TEXT, KitColors.Tone.RED, TITLE_FONT_SIZE)
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(title)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", int(BUTTON_GAP))
	column.add_child(buttons)
	resume_button = _add_button(buttons, "ResumeButton", "繼續", KitColors.Tone.GREEN, MAIN_FONT_SIZE, resume_requested)
	restart_button = _add_button(buttons, "RestartButton", "重新開始", KitColors.Tone.WHITE, BUTTON_FONT_SIZE, restart_requested)
	home_button = _add_button(buttons, "HomeButton", "回主畫面", KitColors.Tone.WHITE, BUTTON_FONT_SIZE, home_requested)
	settings_button = Kit.button("設定", KitColors.Tone.WHITE, BUTTON_SIZE, BUTTON_FONT_SIZE)
	settings_button.name = "SettingsButton"
	settings_button.pressed.connect(_open_settings)
	buttons.add_child(settings_button)
	settings = SettingsScreen.new()
	settings.name = "SettingsScreen"
	settings.closed.connect(_show_menu.bind(true))
	add_child(settings)

	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()
	hide()


func open() -> void:
	_show_menu(true)
	show()


func close() -> void:
	settings.close()
	hide()


## 設定頁有自己的壓暗與面板：選單的按鈕收起來，才不會兩層疊在一起、手指也點不到底下的按鈕。
func _open_settings() -> void:
	_show_menu(false)
	settings.open()


func _show_menu(shown: bool) -> void:
	_backdrop.visible = shown
	_safe.visible = shown


## 「打進羅馬」的對戰：只換後兩顆的字，按下去發的訊號一樣，做什麼由 GameManager 決定。
func use_run_labels() -> void:
	restart_button.text = RUN_RESTART_TEXT
	home_button.text = RUN_HOME_TEXT


## 「打進羅馬」的對戰：按鈕左邊列出這一趟帶著的牌與強化。一張牌、一個強化都沒有（第 1 站）就不放。
func show_hand(perks: Array[StringName], boon: StringName) -> void:
	assert(hand_list == null, "帶著的牌那一塊只放一次")
	hand_list = HandStrip.list(perks, boon)
	if hand_list == null:
		return
	_row.add_child(hand_list)
	_row.move_child(hand_list, 0)


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2.ZERO)


func _add_button(
	parent: Control, node_name: String, label: String, tone: KitColors.Tone, font_size: int, request: Signal
) -> TouchButton:
	var button := Kit.button(label, tone, BUTTON_SIZE, font_size)
	button.name = node_name
	button.pressed.connect(func() -> void: request.emit())
	parent.add_child(button)
	return button
