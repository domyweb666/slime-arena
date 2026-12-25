class_name SuddenDeathHud
extends Control
## 突然死亡的預告大字：時間到同分進突然死亡時，畫面中間展開一條紅布＋「突然死亡！」，
## 下面一行小字說規則，預告秒數（sudden_death_announce_time）到了就淡掉。
## 由 GameManager 掛在 HUD 底下。紅布、明體字跟「贏了！選一張卡」「你贏了！」同一套（LeagueStyle）。

const TITLE_TEXT := "突然死亡！"
const SUBTITLE_TEXT := "一擊就倒・小心天上掉下來的炸彈"
const TITLE_FONT_SIZE := 120
const TITLE_OUTLINE := 16
const SUBTITLE_FONT_SIZE := 34
## 字底下往右下錯開一層深色影子。
const TITLE_SHADOW_OFFSET := Vector2(5.0, 8.0)
## 紅布：比大字左右各多多少（含燕尾）、從中間往兩邊展開花幾秒。
const BAND_SIDE_ROOM := 116.0
const BAND_OPEN_TIME := 0.14
## 大字從幾倍大縮回原大、花幾秒；小字晚幾秒出現。
const TITLE_POP_SCALE := 2.2
const TITLE_POP_TIME := 0.22
const SUBTITLE_DELAY := 0.25
## 大字的中心比紅布的中心高多少（在上下兩條金線的正中間）；驚嘆號只占一格的左半邊，整行字往右挪這麼多看起來才在正中間。
const TITLE_LIFT := 14.0
const TITLE_SHIFT := 12.0
## 小字的中心比紅布的中心低多少（掛在紅布下緣）。
const SUBTITLE_DROP := 82.0
## 整塊放在畫面高度的哪裡（0 上、1 下）；最後幾秒淡掉。
const CENTER_Y := 0.41
const FADE_TIME := 0.3

var _sudden_death: SuddenDeath
var _overlay: WorldOverlay
var _band: Control
var _title: Label
var _subtitle: Label
var _age := -1.0


func setup(sudden_death: SuddenDeath) -> void:
	_sudden_death = sudden_death


func _ready() -> void:
	assert(_sudden_death != null, "SuddenDeathHud 要先呼叫 setup() 再加進場景")
	_overlay = get_parent().find_child("WorldOverlay", true, false) as WorldOverlay
	assert(_overlay != null, "SuddenDeathHud：HUD 上找不到血條層")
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
	_overlay.banner_area = Rect2()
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
	_band = Panel.new()
	_band.add_theme_stylebox_override(&"panel", LeagueStyle.big_ribbon())
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)

	_title = _make_label(TITLE_TEXT, TITLE_FONT_SIZE, TITLE_OUTLINE, LeagueStyle.CREAM)
	_title.name = "Title"
	_title.add_theme_font_override(&"font", LeagueStyle.TITLE_FONT)
	_title.add_theme_color_override(&"font_outline_color", LeagueStyle.INK)
	_title.add_theme_color_override(&"font_shadow_color", LeagueStyle.INK)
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


## 照現在的畫面大小擺紅布與字（置中，縮放以中心為準）。
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var center := Vector2(view.x * 0.5, view.y * CENTER_Y)
	var title_size := _title.get_combined_minimum_size()
	var band_size := Vector2(title_size.x + BAND_SIDE_ROOM * 2.0, LeagueStyle.BIG_RIBBON_HEIGHT)
	_band.size = band_size
	_band.position = center - band_size * 0.5
	_band.pivot_offset = band_size * 0.5
	_overlay.banner_area = Rect2(_band.position, band_size)
	var title_center := center + Vector2(TITLE_SHIFT, -TITLE_LIFT)
	_title.size = title_size
	_title.position = title_center - title_size * 0.5
	_title.pivot_offset = title_size * 0.5
	var subtitle_size := _subtitle.get_combined_minimum_size()
	var subtitle_center := center + Vector2(0.0, SUBTITLE_DROP)
	_subtitle.size = subtitle_size
	_subtitle.position = subtitle_center - subtitle_size * 0.5


## 回彈緩動：衝過頭一點再回來。
func _ease_out_back(x: float) -> float:
	const OVERSHOOT := 1.70158
	var u := x - 1.0
	return 1.0 + (OVERSHOOT + 1.0) * u * u * u + OVERSHOOT * u * u
