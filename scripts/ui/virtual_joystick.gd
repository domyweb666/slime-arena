class_name TouchStick
extends Control
## （Godot 4.7 起引擎內建一個同名的 VirtualJoystick 節點，所以這個類別叫 TouchStick。）
## 浮動虛擬搖桿（2026-12-17 多米：操作要更絲滑）：平常停在固定位置，手指按在「自己那半邊螢幕」任何地方，
## 搖桿的中心就是手指按下去的那一點（2026-12-22 多米：操作很不靈敏。以前按在原位附近時中心不跟手指，
## 一按下去就先偏掉），放開回原位，不用低頭找搖桿。每支搖桿只認自己範圍內按下的那根手指，
## 所以左右兩支可以同時操作、互不干擾（多點觸控）。
## 電腦上因為專案開了「滑鼠模擬觸控」，用滑鼠左鍵拖也能測。

signal pressed
## 放開時送出放開前最後的搖桿值（長度 0～1，未套死區）。
signal released(final_value: Vector2)

## 底盤與搖桿頭都用程式畫，樣式從 UiStyle 拿（兩種畫風一樣，不用貼圖）：
## 底盤是半透明深色底加淺色邊；搖桿頭是石色實心、深色描邊、底下一彎厚度，跳斬搖桿的頭是琥珀色。
const KNOB_ALPHA_PRESSED := 0.95
## 虛化（2026-12-19 多米：比照荒野亂鬥）：平常半透明、手指按住或拖動時變實，不擋場上的東西。
## 平常的透明度在 LookSkin.knob_idle_alpha（2026-12-22 美術升級 B 版：按鈕是實心的，從 0.45 調到 0.8）；
## 底盤平常淡到原本的幾成在 LookSkin.stick_idle_scale（B 版從 0.5 調到 0.75）。
## 虛、實之間漸變幾秒。
const FADE_TIME := 0.1
## 手指推不到螢幕最邊邊，留這麼多；靠邊按時推到底至少也要推這麼遠。
const EDGE_GAP := 20.0
const MIN_REACH := 45.0

## 排除的按鈕範圍往外多留幾像素（要蓋得住道具鈕自己的觸控圓：半徑 × 1.2）。
const EXCLUDED_GROW := 14.0
## 跳斬存格的圓點（實驗規則）：半徑（不含描邊）、兩顆的間距、離搖桿頭上緣多高。
## 有格是琥珀、空格是石板的厚度色、正在回的那一格裡面一顆越長越大的奶油白點。
const CHARGE_DOT_RADIUS := 9.0
const CHARGE_GAP := 30.0
const CHARGE_RISE := 18.0
## 冷卻中蓋在搖桿頭上的扇形。
const COOLDOWN_SHADE_ALPHA := 0.62
## 放大的跳斬鈕（LookSkin.jump_big）：平常半徑是底盤的幾成；上面的箭頭與字照半徑縮放。
const JUMP_BIG_RATIO := 0.75
## 螢幕越窄按鈕離場地越近，16:9 的時候放大會把右下角的人整隻蓋住，所以縮回差不多原本的大小；兩個數字是寬高比。
const JUMP_NARROW_RATIO := 0.56
const JUMP_ASPECT_NARROW := 1.8
const JUMP_ASPECT_WIDE := 2.1
const JUMP_ARC: Array[Vector2] = [Vector2(-24, 20), Vector2(-22, -6), Vector2(-6, -22), Vector2(18, -18)]
const JUMP_HEAD: Array[Vector2] = [Vector2(6, -30), Vector2(22, -17), Vector2(8, -3)]

@export var base_radius := 95.0
@export var knob_radius := 42.0
## 推不到這個比例時 value 視為 0（避免手指微抖就移動）。
@export_range(0.0, 0.9) var deadzone := 0.18
## 手指離按下去那一點多遠算推到底（畫布像素）；0 = 底盤半徑。
## 移動搖桿給小一點：換方向時手指只要挪一點點就轉得過來。瞄準搖桿給大一點：跳多遠才抓得準。
@export var travel := 0.0
## 手指落在「底盤半徑 × 這個倍數」以內都算按到。
@export var activation_scale := 1.5
## 畫在搖桿頭上的字（瞄準搖桿用）。
@export var caption := ""
## 跳斬搖桿：搖桿頭是琥珀色（其他是石色）。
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
## 跳斬存格（實驗規則）：總共幾格（1 = 不畫格子）、手上有幾格、正在回的那一格回了幾成。
var charge_slots := 1
var charges := 1
var charge_progress := 1.0

var _touch_index := -1
## 這次按住的中心（螢幕座標）：一開始是手指按下去的那一點。
var _anchor := Vector2.ZERO
## 這次按住期間手指最遠推到幾成（0～1）：分得出「點一下」和「拉出去又拉回來取消」。
var peak := 0.0
## 虛化程度：0 = 平常（半透明），1 = 按住（實）。
var _presence := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2.ONE * base_radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_presence = move_toward(_presence, 1.0 if is_pressed else 0.0, delta / FADE_TIME)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		# 電腦的滑鼠左鍵會模擬成觸控：左鍵是普攻，搖桿不收。
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			if _touch_index == -1 and _is_in_zone(event.position):
				_touch_index = event.index
				is_pressed = true
				_anchor = event.position if _is_floating() else _home_center()
				peak = 0.0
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
	# 暫停時 _process 不跑，這裡自己重畫一次，搖桿頭才會回到中間。
	queue_redraw()


## 底盤畫在哪（螢幕座標）：按住時在手指按下去的那一點，太靠螢幕邊就往內挪，整個底盤都看得到；放開在原位。
func _drawn_center() -> Vector2:
	return _clamp_center(_anchor) if is_pressed else _home_center()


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


## 浮動的底盤整個留在螢幕裡，有瀏海、Home 橫條的話也不跑到底下。
func _clamp_center(point: Vector2) -> Vector2:
	return SafeArea.keep_circle_inside(point, base_radius)


func _update_value(point: Vector2) -> void:
	var reach := travel if travel > 0.0 else base_radius
	var offset := point - _anchor
	if follow_finger and _is_floating() and offset.length() > reach:
		# 手指推過頭：中心往手指那邊拉，手指剛好停在邊上，往回一點點就能換方向。
		_anchor = point - offset.normalized() * reach
		offset = point - _anchor
	raw_value = (offset / Vector2(_reach_toward(offset.x, 0, reach), _reach_toward(offset.y, 1, reach))).limit_length(1.0)
	peak = maxf(peak, raw_value.length())
	value = raw_value if raw_value.length() >= deadzone else Vector2.ZERO


func _draw() -> void:
	var look := UiStyle.skin()
	var center := size * 0.5 + _drawn_center() - _home_center()
	# 底盤：半透明深色底、淺色邊，平常再淡一點（stick_idle_scale）。放大的跳斬鈕平常不畫底盤，按住才浮出來。
	var big := jump_knob and look.jump_big
	var base_scale := _presence if big else lerpf(look.stick_idle_scale, 1.0, _presence)
	var edge := look.stick_edge_width
	draw_circle(center, base_radius - edge, _faded(look.stick_fill, base_scale), true, -1.0, true)
	draw_arc(center, base_radius - edge * 0.5, 0.0, TAU, 64, _faded(look.stick_edge, base_scale), edge, true)
	var knob := center + raw_value * (base_radius - knob_radius * 0.4)
	var knob_alpha := lerpf(1.0 if big else look.knob_idle_alpha, KNOB_ALPHA_PRESSED if look.is_classic() else 1.0, _presence)
	var radius := lerpf(base_radius * _jump_ratio(), knob_radius, _presence) if big else knob_radius
	if jump_knob:
		if look.round_glow.a > 0.0:
			UiStyle.draw_round_glow(self, knob, radius, look.round_glow)
		UiStyle.draw_round_button(self, knob, radius, look.primary, look.primary_shade, look.primary_edge, knob_alpha, look.round_depth, look.round_inset)
	else:
		UiStyle.draw_round_button(self, knob, radius, look.knob, look.knob_shade, look.knob_edge, knob_alpha, look.knob_depth)

	var font := get_theme_default_font()
	if big:
		_draw_jump_face(knob, radius, font, look)
	if cooldown_ratio > 0.0:
		_draw_cooldown(knob, radius, font)
	elif caption != "" and not big:
		UiStyle.draw_centered_text(self, font, knob, caption, 24, Color(look.primary_text if jump_knob else look.text, knob_alpha))
	if charge_slots > 1:
		_draw_charges(knob, radius)


## 放大的跳斬鈕的面：上面一支跳躍箭頭、下面寫字（冷卻中不畫，讓給倒數的秒數）。
func _draw_jump_face(at: Vector2, radius: float, font: Font, look: LookSkin) -> void:
	var unit := radius / 71.0
	if cooldown_ratio <= 0.0:
		var arrow_at := at + Vector2(0.0, -13.0 * unit)
		var arc := PackedVector2Array()
		for i in 13:
			var t := float(i) / 12.0
			arc.append(arrow_at + JUMP_ARC[0].bezier_interpolate(JUMP_ARC[1], JUMP_ARC[2], JUMP_ARC[3], t) * unit)
		var head := PackedVector2Array()
		for point in JUMP_HEAD:
			head.append(arrow_at + point * unit)
		for line: PackedVector2Array in [arc, head]:
			draw_polyline(line, look.primary_text, 9.0 * unit, true)
			for tip: Vector2 in [line[0], line[-1]]:
				draw_circle(tip, 4.5 * unit, look.primary_text, true, -1.0, true)
		draw_circle(head[1], 4.5 * unit, look.primary_text, true, -1.0, true)
		UiStyle.draw_centered_text(self, font, at + Vector2(0.0, 30.0 * unit), caption, int(27.0 * unit), look.primary_text)


## 放大的跳斬鈕平常是底盤的幾成：手機的寬螢幕最大，越窄越小。
func _jump_ratio() -> float:
	var screen := get_viewport_rect().size
	var wide := clampf(inverse_lerp(JUMP_ASPECT_NARROW, JUMP_ASPECT_WIDE, screen.x / screen.y), 0.0, 1.0)
	return lerpf(JUMP_NARROW_RATIO, JUMP_BIG_RATIO, wide)


func _faded(color: Color, amount: float) -> Color:
	return Color(color, color.a * amount)


## 往某一邊推到底要多遠：按下去的地方離螢幕邊太近、手指推不了那麼遠時，就用剩下的距離（最少留 MIN_REACH）。
func _reach_toward(offset: float, axis: int, reach: float) -> float:
	var room := _anchor[axis] if offset < 0.0 else get_viewport_rect().size[axis] - _anchor[axis]
	return clampf(room - EDGE_GAP, minf(MIN_REACH, reach), reach)


## 圓心 center、半徑 r 的圓的外接正方形（圓形圖填滿整張圖，直接畫進去）。
func _square(center: Vector2, r: float) -> Rect2:
	return Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2.0)


## 冷卻中：搖桿頭的面蓋上一塊深色扇形（越轉越小，不蓋到描邊），中間寫剩餘秒數。
func _draw_cooldown(knob: Vector2, radius: float, font: Font) -> void:
	var points := PackedVector2Array([knob])
	var steps := 32
	var face_radius := radius - UiStyle.skin().round_border
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * cooldown_ratio * float(i) / float(steps)
		points.append(knob + Vector2(cos(angle), sin(angle)) * face_radius)
	if points.size() >= 3:
		draw_colored_polygon(points, Color(UiStyle.skin().chip_fill, COOLDOWN_SHADE_ALPHA))
	UiStyle.draw_centered_text(self, font, knob, "%.1f" % cooldown_seconds, 28, UiStyle.TEXT_LIGHT if UiStyle.skin().is_classic() else Color.WHITE, 8)


## 存格：搖桿頭上方一排圓點（深色描邊），有的那幾格琥珀，正在回的那一格裡面一顆越長越大的白點，還沒輪到的是空格。
func _draw_charges(knob: Vector2, radius: float) -> void:
	var look := UiStyle.skin()
	var start := knob + Vector2(-CHARGE_GAP * float(charge_slots - 1) * 0.5, -radius - CHARGE_RISE)
	for i in charge_slots:
		var at := start + Vector2(CHARGE_GAP * float(i), 0.0)
		var fill := 1.0 if i < charges else (charge_progress if i == charges else 0.0)
		draw_circle(at, CHARGE_DOT_RADIUS + UiStyle.BORDER, look.chip_fill if not look.is_classic() else UiStyle.INK, true, -1.0, true)
		draw_circle(at, CHARGE_DOT_RADIUS, look.primary if fill >= 1.0 else look.primary_shade.darkened(0.35) if not look.is_classic() else UiStyle.SLAB_SHADE, true, -1.0, true)
		if fill > 0.0 and fill < 1.0:
			draw_circle(at, CHARGE_DOT_RADIUS * sqrt(fill), UiStyle.TEXT_LIGHT, true, -1.0, true)
