class_name ItemButton
extends Control
## 道具鈕：跳斬搖桿旁邊的圓形按鈕，點一下就用掉身上的道具（不用瞄準）。
## 沒道具時灰掉；有道具時塗成道具的顏色、寫上道具名稱。
## 跟搖桿一樣只認「在自己範圍內按下的那根手指」，所以可以一邊推搖桿一邊按（多點觸控）。
## 電腦上因為專案開了「滑鼠模擬觸控」，用滑鼠左鍵點也可以；鍵盤是 Q（在 PlayerController）。

## 按下去的那一刻送出（手指還沒放開就用掉道具，反應比較快）。
signal tapped

const EMPTY_FILL := Color(0.25, 0.27, 0.32, 0.55)
const EMPTY_TEXT_COLOR := Color(0.7, 0.72, 0.78, 0.8)
const EMPTY_TEXT := "道具"
const TEXT_COLOR := Color(0.1, 0.1, 0.15)
const FONT_SIZE := 24
const POP_SCALE := 1.35
const POP_TIME := 0.25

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
	if not has_item:
		draw_circle(center, r, EMPTY_FILL)
		draw_arc(center, r, 0.0, TAU, 48, Color(EMPTY_TEXT_COLOR, 0.5), 3.0, true)
		_draw_centered_text(font, center, EMPTY_TEXT, FONT_SIZE, EMPTY_TEXT_COLOR)
		return
	var type := item_type as PowerItem.Type
	var color := PowerItem.color(type)
	draw_circle(center, r, Color(color, 0.92))
	draw_arc(center, r, 0.0, TAU, 48, Color(0.0, 0.0, 0.0, 0.55), 4.0, true)
	draw_arc(center, r + 5.0, 0.0, TAU, 48, Color(color, 0.6), 3.0, true)
	_draw_centered_text(font, center, PowerItem.short_name(type), FONT_SIZE, TEXT_COLOR)


func _draw_centered_text(font: Font, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center + Vector2(-text_size.x * 0.5, font_size * 0.36)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
