class_name SuddenDeathHud
extends Control
## 突然死亡的預告大字：時間到同分進突然死亡時，畫面中間彈出一條紅色的標題緞帶「突然死亡！」，
## 下面一塊深色小牌說規則，預告秒數（sudden_death_announce_time）到了就淡掉。
## 由 GameManager 掛在 HUD 底下。樣子是新介面（Kit，2026-12-27 B 粗描邊卡通），跟暫停、選牌的標題同一種緞帶。

const TITLE_TEXT := "突然死亡！"
const SUBTITLE_TEXT := "一擊就倒・小心天上掉下來的炸彈"
const TITLE_FONT_SIZE := 92
const SUBTITLE_FONT_SIZE := 30
## 緞帶斜幾度；從幾倍大縮回原大、花幾秒；小牌晚幾秒出現。
const TITLE_TILT := -3.0
const TITLE_POP_SCALE := 1.9
const TITLE_POP_TIME := 0.22
const SUBTITLE_DELAY := 0.25
## 小牌的上緣離緞帶的下緣多遠。
const SUBTITLE_GAP := 14.0
## 整塊放在畫面高度的哪裡（0 上、1 下）；最後幾秒淡掉。
const CENTER_Y := 0.41
const FADE_TIME := 0.3

var _sudden_death: SuddenDeath
var _overlay: WorldOverlay
var _band: KitRibbon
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
	var pop := clampf(_age / TITLE_POP_TIME, 0.0, 1.0)
	_band.scale = Vector2.ONE * lerpf(TITLE_POP_SCALE, 1.0, _ease_out_back(pop))
	_band.modulate.a = clampf(pop * 3.0, 0.0, 1.0)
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
	_band = Kit.ribbon(TITLE_TEXT, KitColors.Tone.RED, TITLE_FONT_SIZE)
	_band.name = "Band"
	_band.tilt = TITLE_TILT
	add_child(_band)
	_subtitle = Kit.plate(SUBTITLE_TEXT, KitColors.Tone.DARK, SUBTITLE_FONT_SIZE)
	_subtitle.name = "Subtitle"
	add_child(_subtitle)


## 照現在的畫面大小擺緞帶與小牌（置中，縮放以中心為準）。
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var center := Vector2(view.x * 0.5, view.y * CENTER_Y)
	var band_size := _band.get_combined_minimum_size()
	_band.size = band_size
	_band.position = center - band_size * 0.5
	_band.pivot_offset = band_size * 0.5
	_overlay.banner_area = Rect2(_band.position, band_size)
	var subtitle_size := _subtitle.get_combined_minimum_size()
	_subtitle.size = subtitle_size
	_subtitle.position = Vector2(center.x - subtitle_size.x * 0.5, _band.position.y + band_size.y + SUBTITLE_GAP)


## 回彈緩動：衝過頭一點再回來。
func _ease_out_back(x: float) -> float:
	const OVERSHOOT := 1.70158
	var u := x - 1.0
	return 1.0 + (OVERSHOOT + 1.0) * u * u * u + OVERSHOOT * u * u
