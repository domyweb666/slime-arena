class_name KitRoundButton
extends TouchButton
## 新介面的小圓鈕：圓的面上一個字或符號（返回、關閉、加減）。按下去面往下沉；disabled = true 變灰。
## 是 TouchButton，按到發 pressed。用 Kit.round_button() 建。要畫圖示就把 glyph 留空、接 draw 訊號，位置用 face_center()。

const DEPTH := 6.0
const LIP := 8.0
const PRESSED_DEPTH := 2.0

var tone := KitColors.Tone.WHITE
## 面的半徑（含描邊）。
var radius := 34.0
## 面上的字。
var glyph := ""
var glyph_size := 30

var _sunk := false


static func make(label: String, button_tone: KitColors.Tone, face_radius: float, font_size: int) -> KitRoundButton:
	var made := KitRoundButton.new()
	made.glyph = label
	made.tone = button_tone
	made.radius = face_radius
	made.glyph_size = font_size
	made.custom_minimum_size = Vector2(face_radius * 2.0, face_radius * 2.0 + DEPTH)
	made.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	made.add_theme_stylebox_override(&"disabled", StyleBoxEmpty.new())
	return made


## 現在面的中心（壓下去會跟著往下）。
func face_center() -> Vector2:
	return Vector2(size.x * 0.5, radius + (DEPTH - PRESSED_DEPTH if _sunk else 0.0) - LIP * 0.5)


func _show_pressed(is_down: bool) -> void:
	_sunk = is_down
	queue_redraw()


func _draw() -> void:
	var shown := KitColors.Tone.GRAY if disabled else tone
	var at := Kit.draw_ball(self, Vector2(size.x * 0.5, radius), radius, shown, DEPTH - PRESSED_DEPTH if _sunk else 0.0, DEPTH, LIP)
	if glyph.is_empty():
		return
	var light := KitColors.is_light(shown)
	Kit.draw_text(self, get_theme_default_font(), at, glyph, glyph_size, KitColors.ink(shown), 0 if light else -1)
