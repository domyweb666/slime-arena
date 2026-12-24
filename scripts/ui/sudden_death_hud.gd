class_name SuddenDeathHud
extends Control
## 突然死亡的預告大字：時間到同分進突然死亡時，畫面中間蓋出紅色斜帶＋「突然死亡！」，
## 下面一行小字說規則，預告秒數（sudden_death_announce_time）到了就淡掉。
## 由 GameManager 掛在 HUD 底下。兩種畫風共用平塗色票（跟決勝特寫同一套做法）。

const TITLE_TEXT := "突然死亡！"
const SUBTITLE_TEXT := "一擊就倒・小心天上掉下來的炸彈"
const TITLE_FONT_SIZE := 120
const TITLE_OUTLINE := 22
const SUBTITLE_FONT_SIZE := 34
## 字底下往右下錯開一層深色影子。
const TITLE_SHADOW_OFFSET := Vector2(5.0, 8.0)
## 斜帶：高度、比畫面寬多少、斜幾度、上下深色細邊多粗、從中間往兩邊展開花幾秒。
const BAND_HEIGHT := 230.0
const BAND_WIDTH_RATIO := 1.3
const BAND_TILT_DEG := -4.0
const BAND_EDGE := 8.0
const BAND_OPEN_TIME := 0.14
## 大字從幾倍大縮回原大、花幾秒；小字晚幾秒出現。
const TITLE_POP_SCALE := 2.2
const TITLE_POP_TIME := 0.22
const SUBTITLE_DELAY := 0.25
## 整塊放在畫面高度的哪裡（0 上、1 下）；最後幾秒淡掉。
const CENTER_Y := 0.38
const FADE_TIME := 0.3

var _sudden_death: SuddenDeath
var _band: Control
var _title: Label
var _subtitle: Label
var _age := -1.0


func setup(sudden_death: SuddenDeath) -> void:
	_sudden_death = sudden_death


func _ready() -> void:
	assert(_sudden_death != null, "SuddenDeathHud 要先呼叫 setup() 再加進場景")
	name = "SuddenDeathHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	hide()
	_sudden_death.announced.connect(_on_announced)


## 預告大字正在畫面上（測試用）。
func is_showing() -> bool:
	return visible and _age >= 0.0


## 馬上收掉：決勝特寫會把時間停住，等它自己淡掉就會跟「決勝！」疊在一起（GameManager 接到決勝那一刻呼叫）。
func close() -> void:
	_age = -1.0
	hide()


func _process(delta: float) -> void:
	if _age < 0.0:
		return
	_age += delta
	var open := clampf(_age / BAND_OPEN_TIME, 0.0, 1.0)
	_band.scale = Vector2(1.0 - pow(1.0 - open, 3.0), 1.0)
	var pop := clampf(_age / TITLE_POP_TIME, 0.0, 1.0)
	_title.scale = Vector2.ONE * lerpf(TITLE_POP_SCALE, 1.0, _ease_out_back(pop))
	_title.modulate.a = clampf(pop * 3.0, 0.0, 1.0)
	_subtitle.modulate.a = clampf((_age - SUBTITLE_DELAY) / 0.15, 0.0, 1.0)
	var total := Cfg.data.sudden_death_announce_time
	modulate.a = 1.0 - clampf((_age - (total - FADE_TIME)) / FADE_TIME, 0.0, 1.0)
	if _age >= total:
		close()


func _on_announced(_fighters: Array[SlimeCharacter]) -> void:
	_age = 0.0
	modulate.a = 1.0
	_layout()
	show()
	Sfx.play(&"heavy_hit", 0.0, 0.75, 0.0)


func _build() -> void:
	_band = Control.new()
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	var edge := ColorRect.new()
	edge.color = UiStyle.halo()
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.add_child(edge)
	var fill := ColorRect.new()
	fill.color = FlatPalette.FX_RED
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.offset_top = BAND_EDGE
	fill.offset_bottom = -BAND_EDGE
	_band.add_child(fill)

	_title = _make_label(TITLE_TEXT, TITLE_FONT_SIZE, TITLE_OUTLINE, FlatPalette.CREAM)
	_title.name = "Title"
	_title.add_theme_color_override(&"font_shadow_color", UiStyle.halo())
	_title.add_theme_constant_override(&"shadow_offset_x", int(TITLE_SHADOW_OFFSET.x))
	_title.add_theme_constant_override(&"shadow_offset_y", int(TITLE_SHADOW_OFFSET.y))
	_title.add_theme_constant_override(&"shadow_outline_size", TITLE_OUTLINE)
	# 小字跟對戰中其他提示同一套：深色膠囊配淺色字（UiStyle）。
	_subtitle = _make_label(SUBTITLE_TEXT, SUBTITLE_FONT_SIZE, 0, UiStyle.chip_text())
	_subtitle.name = "Subtitle"
	_subtitle.add_theme_stylebox_override(&"normal", UiStyle.capsule())


func _make_label(text: String, font_size: int, outline: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", outline)
	label.add_theme_color_override(&"font_outline_color", UiStyle.halo())
	add_child(label)
	return label


## 照現在的畫面大小擺斜帶與字（置中，縮放、旋轉都以中心為準）。
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var center := Vector2(view.x * 0.5, view.y * CENTER_Y)
	var band_size := Vector2(view.x * BAND_WIDTH_RATIO, BAND_HEIGHT)
	_band.size = band_size
	_band.position = center - band_size * 0.5
	_band.pivot_offset = band_size * 0.5
	_band.rotation = deg_to_rad(BAND_TILT_DEG)
	var title_size := _title.get_combined_minimum_size()
	var title_center := center + Vector2(0.0, -SUBTITLE_FONT_SIZE * 0.7)
	_title.size = title_size
	_title.position = title_center - title_size * 0.5
	_title.pivot_offset = title_size * 0.5
	_title.rotation = deg_to_rad(BAND_TILT_DEG)
	var subtitle_size := _subtitle.get_combined_minimum_size()
	var subtitle_center := center + Vector2(0.0, TITLE_FONT_SIZE * 0.55)
	_subtitle.size = subtitle_size
	_subtitle.position = subtitle_center - subtitle_size * 0.5
	_subtitle.pivot_offset = subtitle_size * 0.5
	_subtitle.rotation = deg_to_rad(BAND_TILT_DEG)


## 回彈緩動：衝過頭一點再回來。
func _ease_out_back(x: float) -> float:
	const OVERSHOOT := 1.70158
	var u := x - 1.0
	return 1.0 + (OVERSHOOT + 1.0) * u * u * u + OVERSHOOT * u * u
