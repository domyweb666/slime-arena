class_name AttackButton
extends Control
## 普攻鈕：畫一把劍的圓形按鈕，比跳斬鈕小一號，按住就一直揮。
## 只告訴別人「有沒有按著」（is_pressed、just_tapped），揮不揮得出來由 MeleeAttack 決定。

const ACTIVATION_SCALE := 1.15
const PRESS_SHRINK := 0.92
const IDLE_ALPHA := 0.9
const FADE_TIME := 0.1
## 劍的形狀：朝右上 45 度，單位是按鈕半徑。刀身、護手、握把、柄頭。
const BLADE: Array[Vector2] = [Vector2(-0.12, 0.09), Vector2(0.44, 0.09), Vector2(0.62, 0.0), Vector2(0.44, -0.09), Vector2(-0.12, -0.09)]
const GUARD := Rect2(-0.22, -0.24, 0.1, 0.48)
const GRIP := Rect2(-0.5, -0.055, 0.28, 0.11)
const POMMEL := Vector2(-0.55, 0.0)
const POMMEL_RADIUS := 0.09

var radius := 47.0
var is_pressed := false

var _touch_index := -1
var _tapped := false


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = IDLE_ALPHA


func _process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0 if is_pressed else IDLE_ALPHA, delta / FADE_TIME)


## 按著，或上次問過之後點過一下（點得比一幀還快也算數）。
func take_press() -> bool:
	var wanted := is_pressed or _tapped
	_tapped = false
	return wanted


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventScreenTouch:
		return
	if event.pressed:
		if _touch_index == -1 and event.position.distance_to(global_position + size * 0.5) <= radius * ACTIVATION_SCALE:
			_touch_index = event.index
			is_pressed = true
			_tapped = true
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event.index == _touch_index:
		_touch_index = -1
		is_pressed = false
		queue_redraw()
		get_viewport().set_input_as_handled()


## 放掉按著的手指（暫停、對戰結束收起來時用）。
func release_touch() -> void:
	_touch_index = -1
	is_pressed = false
	_tapped = false
	queue_redraw()


func _draw() -> void:
	var look := UiStyle.skin()
	var center := size * 0.5
	var r := radius * (PRESS_SHRINK if is_pressed else 1.0)
	UiStyle.draw_round_button(self, center, r, look.secondary, look.secondary_shade, look.secondary_edge, 1.0, look.round_depth, look.round_inset)
	draw_set_transform(center + Vector2(-0.02, 0.02) * r, -PI / 4.0, Vector2.ONE * r)
	var ink := look.secondary_text
	draw_colored_polygon(PackedVector2Array(BLADE), ink)
	draw_rect(GUARD, ink)
	draw_rect(GRIP, ink)
	draw_circle(POMMEL, POMMEL_RADIUS, ink)
	draw_set_transform(Vector2.ZERO)
