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

## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：底盤是半透明的深色圓加一圈描邊，搖桿頭是一顆有厚度的實心圓鈕
## （移動是藍的、跳斬是黃的），手指壓著時整顆往下沉。
## 壓下去、放開之間漸變幾秒。
const FADE_TIME := 0.1
## 手指推不到螢幕最邊邊，留這麼多；靠邊按時推到底至少也要推這麼遠。
const EDGE_GAP := 20.0
const MIN_REACH := 45.0

## 排除的按鈕範圍往外多留幾像素（要蓋得住道具鈕自己的觸控圓：半徑 × 1.2）。
const EXCLUDED_GROW := 14.0
## 底盤的描邊多粗、移動搖桿裡面那圈白線多粗。
const BASE_EDGE := 4.3
const BASE_RING := 3.7
## 搖桿頭底下的厚度、面下緣那條深色：移動、跳斬各一組；壓到底還露出多少厚度。
const MOVE_DEPTH := 6.2
const MOVE_LIP := 8.6
const JUMP_DEPTH := 7.4
const JUMP_LIP := 12.3
const PRESSED_DEPTH := 2.0
## 搖桿頭上的字（跳斬）、冷卻秒數多大。
const CAPTION_FONT_SIZE := 50
const COOLDOWN_FONT_SIZE := 38
## 跳斬存格：搖桿頭正上方一條電池，一格一塊。整條多高、描邊、底下的厚度、圓角、格子離邊與彼此隔多少、
## 一格多寬（兩格以內、三格以上）、中心在搖桿頭上緣上面多高。
const CHARGE_HEIGHT := 32.0
const CHARGE_EDGE := 4.3
const CHARGE_DEPTH := 4.3
const CHARGE_RADIUS := 11.0
const CHARGE_PAD := 3.0
const CHARGE_GAP := 3.7
const CHARGE_CELL_WIDTH := 40.0
const CHARGE_CELL_WIDTH_MANY := 24.0
const CHARGE_RISE := 32.0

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
## 跳斬搖桿：搖桿頭是黃色、上面寫字（移動搖桿是藍色）。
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
		# 電腦的滑鼠左鍵會模擬成觸控：左鍵由 PlayerController 瞄準，搖桿不收。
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
	var center := size * 0.5 + _drawn_center() - _home_center()
	# 底盤：半透明深色底加一圈描邊；移動搖桿裡面多一圈白線。
	draw_circle(center, base_radius - BASE_EDGE, KitColors.AIM_FILL if jump_knob else KitColors.STICK_FILL, true, -1.0, true)
	draw_arc(center, base_radius - BASE_EDGE * 0.5, 0.0, TAU, 64, KitColors.AIM_EDGE if jump_knob else KitColors.STICK_EDGE, BASE_EDGE, true)
	if not jump_knob:
		draw_arc(center, base_radius - BASE_EDGE - BASE_RING * 0.5, 0.0, TAU, 64, KitColors.STICK_RING, BASE_RING, true)
	var knob := center + raw_value * (base_radius - knob_radius * 0.4)
	var depth := JUMP_DEPTH if jump_knob else MOVE_DEPTH
	var lip := JUMP_LIP if jump_knob else MOVE_LIP
	var sink := (depth - PRESSED_DEPTH) * _presence
	var tone := KitColors.Tone.YELLOW if jump_knob else KitColors.Tone.BLUE
	var face := Kit.draw_ball(self, knob, knob_radius, tone, sink, depth, lip)

	var font := get_theme_default_font()
	if cooldown_ratio > 0.0:
		_draw_cooldown(knob + Vector2(0.0, sink), knob_radius - Kit.BORDER, font)
	elif caption != "":
		Kit.draw_text(self, font, face, caption, CAPTION_FONT_SIZE)
	if charge_slots > 1:
		_draw_charges(knob, knob_radius)


## 往某一邊推到底要多遠：按下去的地方離螢幕邊太近、手指推不了那麼遠時，就用剩下的距離（最少留 MIN_REACH）。
func _reach_toward(offset: float, axis: int, reach: float) -> float:
	var room := _anchor[axis] if offset < 0.0 else get_viewport_rect().size[axis] - _anchor[axis]
	return clampf(room - EDGE_GAP, minf(MIN_REACH, reach), reach)


## 圓心 center、半徑 r 的圓的外接正方形（圓形圖填滿整張圖，直接畫進去）。
func _square(center: Vector2, r: float) -> Rect2:
	return Rect2(center - Vector2.ONE * r, Vector2.ONE * r * 2.0)


## 冷卻中：搖桿頭的面蓋上一塊深色扇形（越轉越小，不蓋到描邊），中間寫剩餘秒數。center、radius 是描邊以內那個圓。
func _draw_cooldown(center: Vector2, radius: float, font: Font) -> void:
	var points := PackedVector2Array([center])
	var steps := 32
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * minf(cooldown_ratio, 0.995) * float(i) / float(steps)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	# 扇形太細引擎畫不出來會報錯。
	if cooldown_ratio > 0.005:
		draw_colored_polygon(points, KitColors.COOLDOWN)
	Kit.draw_text(self, font, center, "%.1f" % cooldown_seconds, COOLDOWN_FONT_SIZE)


## 存格：搖桿頭正上方一條電池。有的那幾格亮黃，正在回的那一格從左邊慢慢長滿（暗一點），還沒輪到的是空的。
func _draw_charges(knob: Vector2, radius: float) -> void:
	var cell_width := CHARGE_CELL_WIDTH if charge_slots <= 2 else CHARGE_CELL_WIDTH_MANY
	var inside := Vector2(cell_width * charge_slots + CHARGE_GAP * (charge_slots - 1), CHARGE_HEIGHT - (CHARGE_EDGE + CHARGE_PAD) * 2.0)
	var box := Vector2(inside.x + (CHARGE_EDGE + CHARGE_PAD) * 2.0, CHARGE_HEIGHT)
	var top_left := knob + Vector2(-box.x * 0.5, -radius - CHARGE_RISE - box.y * 0.5)
	Kit.fill_round(self, Rect2(top_left, box + Vector2(0.0, CHARGE_DEPTH)), KitColors.OUTLINE, CHARGE_RADIUS)
	Kit.fill_round(self, Rect2(top_left, box).grow(-CHARGE_EDGE), KitColors.SLOT, CHARGE_RADIUS - CHARGE_EDGE)
	var corner := CHARGE_RADIUS - CHARGE_EDGE - CHARGE_PAD
	for i in charge_slots:
		var fill := 1.0 if i < charges else (charge_progress if i == charges else 0.0)
		if fill <= 0.0:
			continue
		var cell := Rect2(top_left + Vector2(CHARGE_EDGE + CHARGE_PAD + (cell_width + CHARGE_GAP) * i, CHARGE_EDGE + CHARGE_PAD), Vector2(cell_width, inside.y))
		if fill < 1.0:
			# 還在回：從左邊長出來，顏色暗一點，滿了才亮。
			cell.size.x = maxf(cell_width * fill, corner * 2.0)
			Kit.fill_round(self, cell, KitColors.PIP_SHADE.darkened(0.25), corner)
			continue
		Kit.fill_round(self, cell, KitColors.PIP_SHADE, corner)
		Kit.fill_round(self, Rect2(cell.position, cell.size - Vector2(0.0, CHARGE_DEPTH)), KitColors.PIP, corner)
