class_name ItemButton
extends Control
## 道具鈕：跳斬搖桿左下方的圓形按鈕，點一下就用掉身上的道具（不用瞄準）。
## 沒道具時畫一個灰色空框；有道具時畫那個道具的圓形圖示，下緣寫上道具短名。
## 跟搖桿一樣只認「在自己範圍內按下的那根手指」，所以可以一邊推搖桿一邊按（多點觸控）。
## 電腦上因為專案開了「滑鼠模擬觸控」，用滑鼠左鍵點也可以；鍵盤是 Q（在 PlayerController）。

## 按下去的那一刻送出（手指還沒放開就用掉道具，反應比較快）。
signal tapped

## 空框圖是淺灰色，用 modulate 染成跟以前一樣的灰。
const SLOT_TEXTURE_PATH := "ui/item_slot.png"
const EMPTY_FILL := Color(0.25, 0.27, 0.32, 0.55)
## 空框圖的圓環內緣大約在半徑 0.73 的地方，底色只鋪到環裡面一點，不要從環外露出來。
const EMPTY_FILL_RATIO := 0.8
const EMPTY_SLOT_TINT := Color(0.78, 0.8, 0.86, 0.75)
const EMPTY_TEXT_COLOR := Color(0.7, 0.72, 0.78, 0.8)
const EMPTY_TEXT := "道具"
const FONT_SIZE := 24
## 有道具時，短名用小一點的白字加深色描邊，壓在圖示下緣也看得清楚。
const NAME_FONT_SIZE := 18
const NAME_COLOR := Color.WHITE
const NAME_OUTLINE_COLOR := Color(0.05, 0.05, 0.08)
const NAME_OUTLINE_SIZE := 6
## 平塗模式：新圖已經畫好顏色，空框不染色；空框底是描邊色六成；字一律奶油白加描邊色字框（含空框的「道具」）。
const FLAT_EMPTY_FILL := Color(FlatPalette.INK, 0.6)
const FLAT_EMPTY_SLOT_TINT := Color.WHITE
## 短名的中心放在圓心往下「半徑 × 這個比例」的地方。
const NAME_DROP_RATIO := 0.62
const POP_SCALE := 1.35
const POP_TIME := 0.25
## 虛化（2026-12-19 多米：比照荒野亂鬥）：沒道具時很淡、有道具時亮起、按住時全實；漸變幾秒。
const EMPTY_OPACITY := 0.4
const HELD_OPACITY := 0.9
const PRESSED_OPACITY := 1.0
const FADE_TIME := 0.1

@export var radius := 46.0
## 手指落在「半徑 × 這個倍數」以內都算按到。
@export var activation_scale := 1.2

## 目前身上的道具（PowerItem.Type），沒有就是 ItemSlot.NONE。由 HUD 每幀寫入。
var item_type := ItemSlot.NONE
var is_pressed := false

var _touch_index := -1
var _pop_tween: Tween


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var opacity := HELD_OPACITY if item_type != ItemSlot.NONE else EMPTY_OPACITY
	if is_pressed:
		opacity = PRESSED_OPACITY
	modulate.a = move_toward(modulate.a, opacity, delta / FADE_TIME)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and _is_in_zone(event.position):
				_touch_index = event.index
				is_pressed = true
				tapped.emit()
				get_viewport().set_input_as_handled()
		elif event.index == _touch_index:
			release_touch()
			get_viewport().set_input_as_handled()


## 放掉按著的手指（對戰結束收起來時也用）。
func release_touch() -> void:
	_touch_index = -1
	is_pressed = false


## 撿到道具時跳一下。
func pop() -> void:
	if _pop_tween != null:
		_pop_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE * POP_SCALE
	_pop_tween = create_tween()
	_pop_tween.tween_property(self, ^"scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _center() -> Vector2:
	return global_position + size * 0.5


func _is_in_zone(point: Vector2) -> bool:
	return point.distance_to(_center()) <= radius * activation_scale


func _draw() -> void:
	var center := size * 0.5
	var font := get_theme_default_font()
	var has_item := item_type != ItemSlot.NONE
	var press_shrink := 0.92 if is_pressed else 1.0
	var r := radius * press_shrink
	# 圖示都是「圓填滿整張圖」，所以直接畫在圓的外接正方形裡。
	var circle_rect := Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2.0)
	if not has_item:
		if Art.is_flat():
			draw_circle(center, r * EMPTY_FILL_RATIO, FLAT_EMPTY_FILL)
			draw_texture_rect(Art.tex(SLOT_TEXTURE_PATH), circle_rect, false, FLAT_EMPTY_SLOT_TINT)
			_draw_centered_text(font, center, EMPTY_TEXT, FONT_SIZE, FlatPalette.CREAM, NAME_OUTLINE_SIZE)
		else:
			draw_circle(center, r * EMPTY_FILL_RATIO, EMPTY_FILL)
			draw_texture_rect(Art.tex(SLOT_TEXTURE_PATH), circle_rect, false, EMPTY_SLOT_TINT)
			_draw_centered_text(font, center, EMPTY_TEXT, FONT_SIZE, EMPTY_TEXT_COLOR)
		return
	var type := item_type as PowerItem.Type
	var color := PowerItem.color(type)
	draw_texture_rect(PowerItem.icon(type), circle_rect, false)
	draw_arc(center, r + 5.0, 0.0, TAU, 48, Color(color, 0.6), 3.0, true)
	var name_center := center + Vector2(0.0, r * NAME_DROP_RATIO)
	var name_color := FlatPalette.CREAM if Art.is_flat() else NAME_COLOR
	_draw_centered_text(font, name_center, PowerItem.short_name(type), NAME_FONT_SIZE, name_color, NAME_OUTLINE_SIZE)


## outline_size > 0 時先描一圈深色邊再寫字。
func _draw_centered_text(
	font: Font, center: Vector2, text: String, font_size: int, color: Color, outline_size := 0
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center + Vector2(-text_size.x * 0.5, font_size * 0.36)
	if outline_size > 0:
		var outline_color := FlatPalette.INK if Art.is_flat() else NAME_OUTLINE_COLOR
		draw_string_outline(
			font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline_size, outline_color
		)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
