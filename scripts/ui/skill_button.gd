class_name SkillButton
extends Control
## 招式鈕：畫著身上那一招的圖案，點一下就放；冷卻中蓋一塊深色扇形加秒數。沒有招式就不出現。
## 樣子是新介面的圓鈕（Kit.draw_ball，青綠色），按下去面往下沉。
## 只告訴別人「有沒有點」（take_tap），放不放得出來由 PlayerSkill 決定。

const ACTIVATION_SCALE := 1.15
## 底下的厚度、面下緣那條深色、壓到底還露出多少厚度。
const DEPTH := 6.2
const LIP := 8.6
const PRESSED_DEPTH := 2.0
const IDLE_ALPHA := 0.9
const FADE_TIME := 0.1
const POP_SCALE := 1.25
const POP_TIME := 0.25
const SHADE_ALPHA := 0.62
const LINE := 0.13

var radius := 47.0
var is_pressed := false
## 由 HUD 每幀寫入。
var skill_id := ""
var cooldown_ratio := 0.0
var cooldown_seconds := 0.0

var _touch_index := -1
var _tapped := false
var _pop: Tween


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = IDLE_ALPHA


func _process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0 if is_pressed else IDLE_ALPHA, delta / FADE_TIME)
	queue_redraw()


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


## 上次問過之後點過一下。按著不放只算一下。
func take_tap() -> bool:
	var wanted := _tapped
	_tapped = false
	return wanted


## 冷卻好了跳一下。
func pop() -> void:
	if _pop != null:
		_pop.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE * POP_SCALE
	_pop = create_tween()
	_pop.tween_property(self, ^"scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var tone := KitColors.Tone.TEAL
	var sink := DEPTH - PRESSED_DEPTH if is_pressed else 0.0
	var center := size * 0.5 - Vector2(0.0, DEPTH * 0.5)
	var face := Kit.draw_ball(self, center, radius, tone, sink, DEPTH, LIP)
	draw_set_transform(face, 0.0, Vector2.ONE * (radius - Kit.BORDER))
	match skill_id:
		"whirl":
			_draw_whirl(KitColors.WHITE)
		"spear":
			_draw_spear(KitColors.WHITE)
		"shield":
			_draw_shield(KitColors.WHITE, KitColors.face(tone))
	draw_set_transform(Vector2.ZERO)
	# 扇形太細、或剛好繞滿一圈頭尾疊在一起，引擎都畫不出來會報錯：太細不畫，滿的留一條縫。
	if cooldown_ratio <= 0.005:
		return
	var middle := center + Vector2(0.0, sink)
	var points := PackedVector2Array([middle])
	for i in 33:
		points.append(middle + Vector2.from_angle(-PI * 0.5 + TAU * minf(cooldown_ratio, 0.995) * i / 32.0) * (radius - Kit.BORDER))
	draw_colored_polygon(points, KitColors.COOLDOWN)
	Kit.draw_text(self, get_theme_default_font(), middle, "%.1f" % cooldown_seconds, 26)


## 兩道追著轉的彎箭頭。
func _draw_whirl(ink: Color) -> void:
	for k in 2:
		var from := PI * k + 0.35
		var to := from + PI * 0.68
		draw_arc(Vector2.ZERO, 0.46, from, to, 20, ink, LINE, true)
		var at := Vector2.from_angle(to) * 0.46
		var ahead := Vector2.from_angle(to + PI * 0.5)
		var out := Vector2.from_angle(to)
		draw_colored_polygon(PackedVector2Array([at + ahead * 0.3, at + out * 0.2, at - out * 0.2]), ink)


## 朝右上的矛。
func _draw_spear(ink: Color) -> void:
	var ahead := Vector2(1.0, -1.0).normalized()
	var side := ahead.orthogonal()
	draw_line(ahead * -0.66, ahead * 0.3, ink, 0.1, true)
	draw_colored_polygon(PackedVector2Array([ahead * 0.72, ahead * 0.28 + side * 0.17, ahead * 0.2, ahead * 0.28 - side * 0.17]), ink)


func _draw_shield(ink: Color, inside: Color) -> void:
	var shape := PackedVector2Array([
		Vector2(0.0, -0.58), Vector2(0.44, -0.42), Vector2(0.42, 0.06), Vector2(0.26, 0.38), Vector2(0.0, 0.6),
		Vector2(-0.26, 0.38), Vector2(-0.42, 0.06), Vector2(-0.44, -0.42),
	])
	draw_colored_polygon(shape, ink)
	var inner := PackedVector2Array()
	for point in shape:
		inner.append(point * 0.74)
	draw_colored_polygon(inner, inside.darkened(0.25))
	draw_circle(Vector2(0.0, -0.05), 0.15, ink, true, -1.0, true)
