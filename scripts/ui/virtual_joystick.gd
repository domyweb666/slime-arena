class_name TouchStick
extends Control
## （Godot 4.7 起引擎內建一個同名的 VirtualJoystick 節點，所以這個類別叫 TouchStick。）
## 固定位置的虛擬搖桿。每支搖桿只認「在自己範圍內按下的那根手指」，
## 所以左右兩支可以同時操作、互不干擾（多點觸控）。
## 電腦上因為專案開了「滑鼠模擬觸控」，用滑鼠左鍵拖也能測。

signal pressed
## 放開時送出放開前最後的搖桿值（長度 0～1，未套死區）。
signal released(final_value: Vector2)

## 底盤（甜甜圈環）與搖桿頭的圖都是灰色，畫的時候用 accent 染色。
const BASE_TEXTURE_PATH := "ui/stick_base.png"
const KNOB_TEXTURE_PATH := "ui/stick_knob.png"
const BASE_ALPHA := 0.55
## 平塗模式：新圖已經把顏色與透明度畫進去（底座 45% 描邊色、握把牆石三階），底座不再調淡、不染 accent、不鋪黑底。
const FLAT_BASE_ALPHA := 1.0
## 平塗模式跳斬搖桿的琥珀握把（樣板的跳斬鈕是琥珀色）。卡通版沒有這張，所以不走 Art.tex，直接 load。
const FLAT_JUMP_KNOB_PATH := "res://assets/flat/ui/stick_knob_jump.png"
const KNOB_ALPHA_PRESSED := 0.95
const KNOB_ALPHA_IDLE := 0.7

@export var base_radius := 95.0
@export var knob_radius := 42.0
## 推不到這個比例時 value 視為 0（避免手指微抖就移動）。
@export_range(0.0, 0.9) var deadzone := 0.18
## 手指落在「底盤半徑 × 這個倍數」以內都算按到。
@export var activation_scale := 1.5
@export var accent := Color(1.0, 1.0, 1.0)
## 畫在搖桿頭上的字（瞄準搖桿用）。
@export var caption := ""
## 跳斬搖桿：平塗模式握把換成琥珀色那張（卡通模式不受影響）。
@export var jump_knob := false

## 套過死區的值，移動用。
var value := Vector2.ZERO
## 沒套死區的原始值，瞄準用。
var raw_value := Vector2.ZERO
var is_pressed := false
## 冷卻顯示：0 = 可用，1 = 剛進冷卻。
var cooldown_ratio := 0.0
var cooldown_seconds := 0.0

var _touch_index := -1
## 平塗跳斬搖桿的握把圖（_ready 時載好；其他情況是 null，用 Art.tex 的握把）。
var _flat_jump_knob: Texture2D


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * base_radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if jump_knob and Art.is_flat():
		_flat_jump_knob = load(FLAT_JUMP_KNOB_PATH) as Texture2D
		if _flat_jump_knob == null:
			push_error("[TouchStick] 平塗跳斬握把載入失敗：%s" % FLAT_JUMP_KNOB_PATH)
		assert(_flat_jump_knob != null, "平塗跳斬握把載入失敗：%s" % FLAT_JUMP_KNOB_PATH)


func _process(_delta: float) -> void:
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and _is_in_zone(event.position):
				_touch_index = event.index
				is_pressed = true
				_update_value(event.position)
				pressed.emit()
				get_viewport().set_input_as_handled()
		elif event.index == _touch_index:
			var final_value := raw_value
			release_touch()
			released.emit(final_value)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_update_value(event.position)
		get_viewport().set_input_as_handled()


## 強制放掉（對戰結束收起搖桿時用），不會送出 released。
func release_touch() -> void:
	_touch_index = -1
	is_pressed = false
	value = Vector2.ZERO
	raw_value = Vector2.ZERO


func _center() -> Vector2:
	return global_position + size * 0.5


func _is_in_zone(point: Vector2) -> bool:
	return point.distance_to(_center()) <= base_radius * activation_scale


func _update_value(point: Vector2) -> void:
	raw_value = ((point - _center()) / base_radius).limit_length(1.0)
	value = raw_value if raw_value.length() >= deadzone else Vector2.ZERO


func _draw() -> void:
	var center := size * 0.5
	var flat := Art.is_flat()
	# 平塗的圖自己帶顏色，照原色畫（白色 = 不染色）；卡通的圖是灰色，用 accent 染。
	var tint := Color.WHITE if flat else accent
	if not flat:
		# 底下先鋪一層淡淡的黑，環中間的洞在亮的地板上也看得出搖桿範圍。
		draw_circle(center, base_radius, Color(0.0, 0.0, 0.0, 0.22))
	var base_alpha := FLAT_BASE_ALPHA if flat else BASE_ALPHA
	draw_texture_rect(Art.tex(BASE_TEXTURE_PATH), _square(center, base_radius), false, Color(tint, base_alpha))
	var knob := center + raw_value * (base_radius - knob_radius * 0.4)
	var knob_alpha := KNOB_ALPHA_PRESSED if is_pressed else KNOB_ALPHA_IDLE
	var knob_texture := _flat_jump_knob if _flat_jump_knob != null else Art.tex(KNOB_TEXTURE_PATH)
	draw_texture_rect(knob_texture, _square(knob, knob_radius), false, Color(tint, knob_alpha))

	var font := get_theme_default_font()
	if cooldown_ratio > 0.0:
		_draw_cooldown(knob, font)
	elif caption != "":
		_draw_centered_text(font, knob, caption, 24, Color(0.1, 0.1, 0.15))


## 圓心 center、半徑 r 的圓的外接正方形（圓形圖填滿整張圖，直接畫進去）。
func _square(center: Vector2, r: float) -> Rect2:
	return Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2.0)


## 冷卻中：搖桿頭蓋上一塊扇形陰影（越轉越小），中間寫剩餘秒數。
func _draw_cooldown(knob: Vector2, font: Font) -> void:
	var points := PackedVector2Array([knob])
	var steps := 32
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * cooldown_ratio * float(i) / float(steps)
		points.append(knob + Vector2(cos(angle), sin(angle)) * knob_radius)
	if points.size() >= 3:
		draw_colored_polygon(points, Color(0.0, 0.0, 0.0, 0.62))
	_draw_centered_text(font, knob, "%.1f" % cooldown_seconds, 28, Color.WHITE)


func _draw_centered_text(font: Font, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center + Vector2(-text_size.x * 0.5, font_size * 0.36)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
