class_name KitSlider
extends Control
## 新介面的滑桿：一條有描邊的槽（跟血條同一種）加一顆圓鈕，手指按住左右拖。用 Kit.slider() 建。
## 跟 TouchButton 一樣直接認每一根手指（不靠模擬滑鼠），按在槽的任何地方圓鈕就跳過去。
## 拖的時候一直發 value_changed，手指放開發 released。value 是 0～1。

signal value_changed(value: float)
signal released(value: float)

## 圓鈕的半徑（含描邊）、底下的厚度、面下緣那一彎。
const KNOB_RADIUS := 27.0
const KNOB_DEPTH := 5.0
const KNOB_LIP := 8.0
const KNOB_PRESSED_DEPTH := 2.0
## 槽多高（含描邊與底下的厚度）。
const TRACK_HEIGHT := 28.0

## 0～1。從程式改不會發訊號。
var value := 0.0:
	set(new_value):
		value = clampf(new_value, 0.0, 1.0)
		queue_redraw()
## 槽裡填的顏色。
var fill := KitColors.OWN_BAR

var _touch_index := -1


static func make(width: float, start: float) -> KitSlider:
	var made := KitSlider.new()
	made.custom_minimum_size = Vector2(width, KNOB_RADIUS * 2.0 + KNOB_DEPTH)
	made.value = start
	return made


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


## 點得到的範圍：滑桿本身，上下補到跟按鈕一樣至少 TouchButton.MIN_TOUCH_SIZE。
func touch_rect() -> Rect2:
	var area := get_global_rect()
	var grow := maxf(TouchButton.MIN_TOUCH_SIZE - area.size.y, 0.0) * 0.5
	return area.grow_individual(0.0, grow, 0.0, grow)


## 手指正按在上面。
func is_held() -> bool:
	return _touch_index != -1


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and is_visible_in_tree() and touch_rect().has_point(event.position):
				_touch_index = event.index
				_move_to(event.position)
				get_viewport().set_input_as_handled()
		elif event.index == _touch_index:
			_touch_index = -1
			queue_redraw()
			get_viewport().set_input_as_handled()
			released.emit(value)
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_move_to(event.position)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# 收起來時手指可能還在上面：放掉，下次出現才不會卡在按住的樣子。
	if what == NOTIFICATION_PAUSED or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		if _touch_index != -1:
			_touch_index = -1
			queue_redraw()


## 圓鈕的圓心能走的那一段（自己的座標）：左右各留一個半徑，圓鈕才不會跑出去。
func _travel() -> Vector2:
	return Vector2(KNOB_RADIUS, maxf(size.x - KNOB_RADIUS, KNOB_RADIUS + 1.0))


func _move_to(global_point: Vector2) -> void:
	var travel := _travel()
	var local_x := (get_global_transform().affine_inverse() * global_point).x
	var new_value := clampf(inverse_lerp(travel.x, travel.y, local_x), 0.0, 1.0)
	if is_equal_approx(new_value, value):
		queue_redraw()
		return
	value = new_value
	value_changed.emit(value)


func _draw() -> void:
	var travel := _travel()
	var middle := (size.y - KNOB_DEPTH) * 0.5
	var track := Rect2(travel.x - TRACK_HEIGHT * 0.5, middle - TRACK_HEIGHT * 0.5, travel.y - travel.x + TRACK_HEIGHT, TRACK_HEIGHT)
	Kit.draw_bar(self, track, value, fill)
	var sink := KNOB_DEPTH - KNOB_PRESSED_DEPTH if is_held() else 0.0
	Kit.draw_ball(self, Vector2(lerpf(travel.x, travel.y, value), middle), KNOB_RADIUS, KitColors.Tone.WHITE, sink, KNOB_DEPTH, KNOB_LIP)
