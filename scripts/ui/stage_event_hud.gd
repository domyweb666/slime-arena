class_name StageEventHud
extends Control
## 場地事件的畫面提示（GameManager 掛在 GameHUD 底下）：時間下面第二行小字，寫事件名稱與剩幾秒，不擋場上任何東西
## （2026-12-22 多米：不要出現干擾對戰的畫面提示。以前是畫面下方一塊會閃的大板子）。
## 要怎麼躲看場上：地板裂縫、草叢冒煙、風的線條。
## 強風（預告與進行中）在名稱左邊畫一個大箭頭，指向畫面上風吹的方向（用鏡頭把世界方向投影到畫面上）。
## 樣式跟時間下面那行小字同一套（UiStyle）：深色膠囊配淺色字，兩種畫風一樣。對戰結束就藏起來，不蓋到結算畫面。

## 小字在畫面頂端往下多少（時間、勝利條件那一行的下面）、字多大。
const TOP := 116.0
const FONT_SIZE := 20
## 膠囊底比那一行字每邊大多少（左右、上下）。
const PILL_GROW := Vector2(14.0, 2.0)
## 風向箭頭的大小（像素）。
const ARROW_SIZE := 26.0

var _events: StageEvents
var _camera: Camera3D
var _match: MatchManager
var _row: HBoxContainer
var _title: Label
var _arrow: Control


func setup(events: StageEvents, camera: Camera3D, match_manager: MatchManager) -> void:
	_events = events
	_camera = camera
	_match = match_manager


func _ready() -> void:
	assert(_events != null and _camera != null and _match != null, "StageEventHud 要先呼叫 setup() 再加進場景")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_row = HBoxContainer.new()
	_row.name = "StageEventRow"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override(&"separation", 8)
	_row.hide()
	_row.draw.connect(_draw_pill)
	add_child(_row)

	_arrow = Control.new()
	_arrow.name = "WindArrow"
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.custom_minimum_size = Vector2.ONE * ARROW_SIZE
	_arrow.draw.connect(_draw_arrow)
	_row.add_child(_arrow)

	_title = _make_label(FONT_SIZE, FlatPalette.AMBER_LIGHT)
	_title.name = "StageEventTitle"
	_row.add_child(_title)


func _process(_delta: float) -> void:
	_row.visible = _match.is_running() and (_events.is_announcing() or _events.is_active())
	if not _row.visible:
		return
	var announcing := _events.is_announcing()
	var kind := _events.announcing_kind() if announcing else _events.active_kind()
	if announcing:
		_title.text = "%s　%d 秒後" % [_events.title_of(kind), ceili(_events.announce_time_left())]
	else:
		_title.text = "%s　剩 %d 秒" % [_events.title_of(kind), ceili(_events.active_time_left())]
	_arrow.visible = kind == StageEvents.Kind.WIND
	_arrow.queue_redraw()
	# 大小直接用最小尺寸算，不等下一幀排版。
	var row_size := _row.get_combined_minimum_size()
	_row.size = row_size
	_row.position = Vector2((size.x - row_size.x) * 0.5, SafeArea.top + TOP)


## 那一行字後面的深色膠囊（畫在 _row 自己身上，字與箭頭疊在上面）。
func _draw_pill() -> void:
	var box := Rect2(Vector2.ZERO, _row.size).grow_individual(PILL_GROW.x, PILL_GROW.y, PILL_GROW.x, PILL_GROW.y)
	_row.draw_style_box(UiStyle.capsule(), box)


## 風向箭頭：把世界的風向投影到畫面上，畫一支奶油白、描邊色外框的粗箭頭。
func _draw_arrow() -> void:
	var direction := _screen_wind_direction()
	var center := _arrow.size * 0.5
	var half := ARROW_SIZE * 0.5
	var side := Vector2(-direction.y, direction.x)
	var tip := center + direction * half
	var neck := center + direction * (half * 0.05)
	var tail := center - direction * half
	var points := PackedVector2Array([
		tip,
		neck + side * half * 0.62,
		neck + side * half * 0.24,
		tail + side * half * 0.24,
		tail - side * half * 0.24,
		neck - side * half * 0.24,
		neck - side * half * 0.62,
	])
	_arrow.draw_colored_polygon(points, FlatPalette.CREAM)
	var outline := points.duplicate()
	outline.append(points[0])
	_arrow.draw_polyline(outline, FlatPalette.INK, 3.0, true)


## 世界的風向在畫面上朝哪（畫面座標，長度 1）。
func _screen_wind_direction() -> Vector2:
	var origin := _camera.global_position + (-_camera.global_basis.z) * 10.0
	origin.y = 0.0
	var from := _camera.unproject_position(origin)
	var to := _camera.unproject_position(origin + _events.wind_direction)
	var direction := to - from
	if direction.length() < 0.001:
		return Vector2.RIGHT
	return direction.normalized()


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	UiStyle.plain_text(label, color)
	return label
