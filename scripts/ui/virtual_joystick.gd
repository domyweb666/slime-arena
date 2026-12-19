class_name TouchStick
extends Control
## （Godot 4.7 起引擎內建一個同名的 VirtualJoystick 節點，所以這個類別叫 TouchStick。）
## 浮動虛擬搖桿（2026-12-17 多米：操作要更絲滑）：平常停在固定位置，手指按在「自己那半邊螢幕」任何地方，
## 搖桿就搬到手指底下當中心，放開回原位，不用低頭找搖桿。每支搖桿只認自己範圍內按下的那根手指，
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
## 虛化（2026-12-19 多米：比照荒野亂鬥）：平常半透明、手指按住或拖動時變實，不擋場上的東西。
const KNOB_ALPHA_IDLE := 0.45
## 底盤平常淡到原本的幾成（按住時回到原本的透明度）。
const BASE_IDLE_SCALE := 0.5
## 虛、實之間漸變幾秒。
const FADE_TIME := 0.1

## 排除的按鈕範圍往外多留幾像素（要蓋得住道具鈕自己的觸控圓：半徑 × 1.2）。
const EXCLUDED_GROW := 14.0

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
## 浮動範圍：螢幕寬的哪一段（0～1，左緣到右緣）。左搖桿 0～0.5、右搖桿 0.5～1。兩個都 0 = 不浮動。
@export var float_from := 0.0
@export var float_to := 0.0
## 浮動範圍上方留多少螢幕高度不算（上面是血量、排名等 HUD）。
@export_range(0.0, 0.9) var float_top_ratio := 0.3
## 手指拖超過底盤，底盤跟著手指走（移動搖桿用：一直往同方向推不會卡在邊上）。瞄準搖桿不跟，拉多遠＝跳多遠。
@export var follow_finger := false
## 這些按鈕的範圍裡按下去不算搖桿（例如道具鈕在右搖桿的浮動範圍裡）。
var excluded: Array[Control] = []

## 套過死區的值，移動用。
var value := Vector2.ZERO
## 沒套死區的原始值，瞄準用。
var raw_value := Vector2.ZERO
var is_pressed := false
## 冷卻顯示：0 = 可用，1 = 剛進冷卻。
var cooldown_ratio := 0.0
var cooldown_seconds := 0.0

var _touch_index := -1
## 浮動時底盤中心離原位多遠（螢幕像素）；放開歸零。
var _float_offset := Vector2.ZERO
## 虛化程度：0 = 平常（半透明），1 = 按住（實）。
var _presence := 0.0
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


func _process(delta: float) -> void:
	_presence = move_toward(_presence, 1.0 if is_pressed else 0.0, delta / FADE_TIME)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and _is_in_zone(event.position):
				_touch_index = event.index
				is_pressed = true
				if _is_floating() and not _is_near_home(event.position):
					_float_offset = _clamp_center(event.position) - _home_center()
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
	_float_offset = Vector2.ZERO


## 現在的底盤中心（螢幕座標）：原位加浮動位移。
func _center() -> Vector2:
	return _home_center() + _float_offset


func _home_center() -> Vector2:
	return global_position + size * 0.5


func _is_floating() -> bool:
	return float_to > float_from


func _is_near_home(point: Vector2) -> bool:
	return point.distance_to(_home_center()) <= base_radius * activation_scale


func _is_in_zone(point: Vector2) -> bool:
	for control in excluded:
		if control != null and control.is_visible_in_tree() and control.get_global_rect().grow(EXCLUDED_GROW).has_point(point):
			return false
	if _is_near_home(point):
		return true
	if not _is_floating():
		return false
	var screen := get_viewport_rect().size
	return (
		point.x >= screen.x * float_from and point.x <= screen.x * float_to
		and point.y >= screen.y * float_top_ratio
	)


## 浮動的底盤整個留在螢幕裡。
func _clamp_center(point: Vector2) -> Vector2:
	var screen := get_viewport_rect().size
	return Vector2(
		clampf(point.x, base_radius, screen.x - base_radius),
		clampf(point.y, base_radius, screen.y - base_radius),
	)


func _update_value(point: Vector2) -> void:
	var offset := point - _center()
	if follow_finger and _is_floating() and offset.length() > base_radius:
		# 手指拖出底盤：底盤往手指那邊拉，手指剛好停在邊上。
		var new_center := _clamp_center(point - offset.normalized() * base_radius)
		_float_offset = new_center - _home_center()
		offset = point - _center()
	raw_value = (offset / base_radius).limit_length(1.0)
	value = raw_value if raw_value.length() >= deadzone else Vector2.ZERO


func _draw() -> void:
	var center := size * 0.5 + _float_offset
	var flat := Art.is_flat()
	# 平塗的圖自己帶顏色，照原色畫（白色 = 不染色）；卡通的圖是灰色，用 accent 染。
	var tint := Color.WHITE if flat else accent
	if not flat:
		# 底下先鋪一層淡淡的黑，環中間的洞在亮的地板上也看得出搖桿範圍。
		draw_circle(center, base_radius, Color(0.0, 0.0, 0.0, 0.22 * lerpf(BASE_IDLE_SCALE, 1.0, _presence)))
	var base_alpha := (FLAT_BASE_ALPHA if flat else BASE_ALPHA) * lerpf(BASE_IDLE_SCALE, 1.0, _presence)
	draw_texture_rect(Art.tex(BASE_TEXTURE_PATH), _square(center, base_radius), false, Color(tint, base_alpha))
	var knob := center + raw_value * (base_radius - knob_radius * 0.4)
	var knob_alpha := lerpf(KNOB_ALPHA_IDLE, KNOB_ALPHA_PRESSED, _presence)
	var knob_texture := _flat_jump_knob if _flat_jump_knob != null else Art.tex(KNOB_TEXTURE_PATH)
	draw_texture_rect(knob_texture, _square(knob, knob_radius), false, Color(tint, knob_alpha))

	var font := get_theme_default_font()
	if cooldown_ratio > 0.0:
		_draw_cooldown(knob, font)
	elif caption != "":
		_draw_centered_text(font, knob, caption, 24, Color(0.1, 0.1, 0.15, knob_alpha))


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
