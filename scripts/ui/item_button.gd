class_name ItemButton
extends Control
## 道具鈕：跳斬搖桿左下方的圓形按鈕，點一下就用掉身上的道具（不用瞄準）。
## 樣式從 UiStyle 拿：紫色實心的圓、深色描邊、底下一彎厚度。
## 沒道具時面上寫「道具」；有道具時面換成那個道具的圓形圖示，下緣寫上道具短名。
## 跟搖桿一樣只認「在自己範圍內按下的那根手指」，所以可以一邊推搖桿一邊按（多點觸控）。
## 電腦上因為專案開了「滑鼠模擬觸控」，用滑鼠左鍵點也可以；鍵盤是 Q（在 PlayerController）。

## 按下去的那一刻送出（手指還沒放開就用掉道具，反應比較快）。
signal tapped

const EMPTY_TEXT := "道具"
const FONT_SIZE := 24
## 字一律奶油白加深色描邊：壓在紫色面或道具圖示上都看得清楚。
const NAME_FONT_SIZE := 18
const NAME_OUTLINE_SIZE := 6
## 短名的中心放在圓心往下「半徑 × 這個比例」的地方。
const NAME_DROP_RATIO := 0.62
const POP_SCALE := 1.35
const POP_TIME := 0.25
## 虛化（2026-12-19 多米：比照荒野亂鬥）：沒道具時很淡、有道具時亮起、按住時全實；漸變幾秒。
## 2026-12-22 美術升級 B 版：目標畫面的道具鈕是實心的紫色，沒道具時從 0.4 調到 0.65。
## 這兩個數在 LookSkin.item_empty_alpha、item_held_alpha（新的整體風格照設計稿更實）。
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
	var opacity := UiStyle.skin().item_held_alpha if item_type != ItemSlot.NONE else UiStyle.skin().item_empty_alpha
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
	var look := UiStyle.skin()
	if not has_item:
		UiStyle.draw_round_button(self, center, r, look.item, look.item_shade, look.item_edge, 1.0, look.round_depth, look.round_inset)
		UiStyle.draw_centered_text(self, font, center, EMPTY_TEXT, FONT_SIZE, look.item_text, NAME_OUTLINE_SIZE)
		return
	var type := item_type as PowerItem.Type
	# 圖示都是「圓填滿整張圖」而且自己有描邊，直接當按鈕的面，畫在圓的外接正方形裡；底下補同一彎厚度。
	UiStyle.draw_round_depth(self, center, r, look.item_shade)
	draw_texture_rect(PowerItem.icon(type), Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2.0), false)
	var name_center := center + Vector2(0.0, r * NAME_DROP_RATIO)
	UiStyle.draw_centered_text(
		self, font, name_center, PowerItem.short_name(type), NAME_FONT_SIZE, look.item_text, NAME_OUTLINE_SIZE
	)
