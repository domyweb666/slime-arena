class_name KitButton
extends TouchButton
## 新介面的大按鈕：一塊有厚度的色塊加大字。按下去面往下沉、厚度變薄；disabled = true 變灰、按不到。
## 是 TouchButton，一樣認每一根手指、按到發 pressed。用 Kit.button() 建。
## 大小（custom_minimum_size）含最下面那截厚度。字空白時可以接 draw 訊號自己在面上畫圖示（位置用 face_rect()）。

## 壓到底時還露出多少厚度。
const PRESSED_DEPTH := 2.0
## 字離描邊多遠（左右、上下）。
const PAD := Vector2(18.0, 0.0)

var tone := KitColors.Tone.GREEN
## 細一級的小方鈕（暫停鈕那種）。
var compact := false

var _up: KitBox
var _down: KitBox


static func make(label: String, button_tone: KitColors.Tone, button_size: Vector2, font_size: int, small := false) -> KitButton:
	var made := KitButton.new()
	made.text = label
	made.compact = small
	made.custom_minimum_size = button_size
	made.add_theme_font_size_override(&"font_size", font_size)
	made.set_tone(button_tone)
	return made


## 換顏色。
func set_tone(value: KitColors.Tone) -> void:
	tone = value
	_up = _box(tone)
	_down = _box(tone)
	_down.sink = _down.depth - PRESSED_DEPTH
	Kit.fit_margins(_down, PAD)
	add_theme_stylebox_override(&"disabled", _box(KitColors.Tone.GRAY))
	add_theme_stylebox_override(&"normal", _down if is_held() else _up)
	var light := KitColors.is_light(tone)
	add_theme_color_override(&"font_color", KitColors.ink(tone))
	add_theme_color_override(&"font_disabled_color", Color(KitColors.WHITE, 0.7))
	add_theme_color_override(&"font_outline_color", KitColors.OUTLINE)
	add_theme_constant_override(&"outline_size", 0 if light else Kit.outline_for(get_theme_font_size(&"font_size")))


func _box(box_tone: KitColors.Tone) -> KitBox:
	if compact:
		return Kit.box(box_tone, 18.5, Kit.DEPTH, Kit.LIP, Kit.BORDER, PAD)
	return Kit.box(box_tone, Kit.BIG_RADIUS, Kit.BIG_DEPTH, Kit.BIG_LIP, Kit.BIG_BORDER, PAD)


## 現在的面在按鈕裡的哪一塊（壓下去會跟著往下）。
func face_rect() -> Rect2:
	var shown := get_theme_stylebox(&"disabled" if disabled else &"normal") as KitBox
	return shown.face_rect(Rect2(Vector2.ZERO, size))


## 壓下去：面往下沉，不縮小也不變暗。
func _show_pressed(is_down: bool) -> void:
	add_theme_stylebox_override(&"normal", _down if is_down else _up)
