class_name SettingsScreen
extends CanvasLayer
## 設定頁（開始畫面右上「設定」、暫停選單「設定」打開）：音樂音量、音效音量、震動開關，最下面一行版本號。
## 改了馬上生效（Prefs），放開滑桿、按開關、關掉這一頁時存檔。音效滑桿放開會播一聲，聽得出現在多大聲。
## 暫停中也能用（整棵樹停住時照樣收手指）。打開它的人自己把底下的按鈕收起來，關掉時接 closed 再放回來。
## 樣子是新介面（Kit）：場地壓暗，中間一塊米白面板、深色字，左上白色的「返回」與標題緞帶。

signal closed

## 蓋在暫停選單（3）上面。
const LAYER := 4
const TITLE_TEXT := "設定"
const TITLE_FONT_SIZE := 36
const TITLE_TILT := -1.5
const BACK_SIZE := Vector2(140.0, 64.0)
const BACK_FONT_SIZE := 28
## 每一排前面的字多大、佔多寬；滑桿多寬；開關多大。
const CAPTION_FONT_SIZE := 32
const CAPTION_WIDTH := 100.0
const SLIDER_WIDTH := 380.0
const TOGGLE_SIZE := Vector2(150.0, 76.0)
const TOGGLE_FONT_SIZE := 32
const VERSION_FONT_SIZE := 20
## 排與排隔多遠（滑桿的點擊範圍上下各會多出一點，太近會互相搶）、標題跟第一排隔多遠、字跟滑桿隔多遠。
const ROW_GAP := 26
const HEADER_GAP := 20
const CAPTION_GAP := 16
const PANEL_PAD := Vector2(40.0, 26.0)
const PANEL_RADIUS := 24.0
## 音效滑桿放開時播哪一聲。
const SAMPLE_SOUND := &"hit"
## 把震動打開時震一下（毫秒、強度），知道有開到。
const SAMPLE_BUZZ_MS := 35
const SAMPLE_BUZZ_AMPLITUDE := 0.7
const VERSION_SETTING := "application/config/version"

var back_button: TouchButton
var music_slider: KitSlider
var sfx_slider: KitSlider
var haptics_button: KitButton
var version_label: Label

var _safe: CenterContainer


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(Kit.backdrop(false))
	_safe = CenterContainer.new()
	add_child(_safe)
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.CREAM, PANEL_RADIUS, Kit.DEPTH, Kit.LIP, Kit.BORDER, PANEL_PAD))
	_safe.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ROW_GAP)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", HEADER_GAP)
	column.add_child(header)
	back_button = Kit.small_button("返回", KitColors.Tone.WHITE, BACK_SIZE, BACK_FONT_SIZE)
	back_button.name = "BackButton"
	back_button.pressed.connect(close)
	header.add_child(back_button)
	var title := Kit.ribbon(TITLE_TEXT, KitColors.Tone.RED, TITLE_FONT_SIZE)
	title.tilt = TITLE_TILT
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(title)

	music_slider = Kit.slider(SLIDER_WIDTH, Prefs.music_volume)
	music_slider.name = "MusicSlider"
	music_slider.value_changed.connect(Prefs.set_music_volume)
	music_slider.released.connect(func(_value: float) -> void: Prefs.save())
	_add_row(column, "音樂", music_slider)

	sfx_slider = Kit.slider(SLIDER_WIDTH, Prefs.sfx_volume)
	sfx_slider.name = "SfxSlider"
	sfx_slider.value_changed.connect(Prefs.set_sfx_volume)
	sfx_slider.released.connect(_on_sfx_released)
	_add_row(column, "音效", sfx_slider)

	haptics_button = Kit.button("", KitColors.Tone.GREEN, TOGGLE_SIZE, TOGGLE_FONT_SIZE)
	haptics_button.name = "HapticsButton"
	haptics_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	haptics_button.pressed.connect(_on_haptics_pressed)
	_add_row(column, "震動", haptics_button)

	version_label = Label.new()
	version_label.name = "VersionLabel"
	version_label.text = "版本 %s" % str(ProjectSettings.get_setting(VERSION_SETTING, ""))
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Kit.style_text(version_label, VERSION_FONT_SIZE, KitColors.CARD_TEXT, 0)
	column.add_child(version_label)

	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()
	hide()


func open() -> void:
	music_slider.value = Prefs.music_volume
	sfx_slider.value = Prefs.sfx_volume
	_show_haptics()
	show()


## 關掉並存檔。本來就沒開著的話什麼都不做。
func close() -> void:
	if not visible:
		return
	Prefs.save()
	hide()
	closed.emit()


func _add_row(parent: Control, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", CAPTION_GAP)
	parent.add_child(row)
	var words := Label.new()
	words.text = caption
	words.custom_minimum_size.x = CAPTION_WIDTH
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Kit.style_text(words, CAPTION_FONT_SIZE, KitColors.OUTLINE, 0)
	row.add_child(words)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)


func _on_sfx_released(_value: float) -> void:
	Prefs.save()
	Sfx.play(SAMPLE_SOUND, 0.0, 1.0, 0.0)


func _on_haptics_pressed() -> void:
	Prefs.set_haptics(not Prefs.haptics)
	Prefs.save()
	_show_haptics()
	if Prefs.haptics:
		Input.vibrate_handheld(SAMPLE_BUZZ_MS, SAMPLE_BUZZ_AMPLITUDE)


## 開是綠的，關是白的。
func _show_haptics() -> void:
	haptics_button.text = "開" if Prefs.haptics else "關"
	haptics_button.set_tone(KitColors.Tone.GREEN if Prefs.haptics else KitColors.Tone.WHITE)


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2.ZERO)
