class_name StageEventHud
extends Control
## 場地事件的畫面提示（GameManager 掛在 GameHUD 底下）：畫面下方正中間（兩支搖桿中間、圈外警告上面）一塊深色圓角板，
## 不擋畫面中間的角色、也不跟上方的緞帶橫幅疊在一起。
## 預告時：事件名稱（琥珀、跟著倒數秒數）＋一句說明，外框在琥珀與紅之間閃。
## 進行中：縮成小一點的板子，事件名稱＋剩幾秒＋進行中的說明。
## 強風（預告與進行中）在名稱左邊畫一個大箭頭，指向畫面上風吹的方向（用鏡頭把世界方向投影到畫面上）。
## 顏色用 FlatPalette（兩種畫風一樣）。對戰結束就藏起來，不蓋到結算畫面。

## 板子下緣離畫面底部多高（圈外警告在底部往上 150～194，放在它上面）。
const PANEL_BOTTOM := 204.0
const TITLE_FONT_SIZE := 40
const ACTIVE_TITLE_FONT_SIZE := 30
const HINT_FONT_SIZE := 22
const PANEL_BG := Color(FlatPalette.INK, 0.9)
const BORDER_WIDTH := 4
const CORNER_RADIUS := 18
const PADDING := Vector2(26.0, 12.0)
## 預告時外框閃爍：每秒幾下。
const FLASH_RATE := 3.0
## 風向箭頭的大小（像素）。
const ARROW_SIZE := 56.0

var _events: StageEvents
var _camera: Camera3D
var _match: MatchManager
var _panel: PanelContainer
var _style: StyleBoxFlat
var _title: Label
var _hint: Label
var _arrow: Control
var _clock := 0.0


func setup(events: StageEvents, camera: Camera3D, match_manager: MatchManager) -> void:
	_events = events
	_camera = camera
	_match = match_manager


func _ready() -> void:
	assert(_events != null and _camera != null and _match != null, "StageEventHud 要先呼叫 setup() 再加進場景")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_style = StyleBoxFlat.new()
	_style.bg_color = PANEL_BG
	_style.set_border_width_all(BORDER_WIDTH)
	_style.border_color = FlatPalette.AMBER
	_style.set_corner_radius_all(CORNER_RADIUS)
	_style.content_margin_left = PADDING.x
	_style.content_margin_right = PADDING.x
	_style.content_margin_top = PADDING.y
	_style.content_margin_bottom = PADDING.y

	_panel = PanelContainer.new()
	_panel.name = "StageEventPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override(&"panel", _style)
	_panel.hide()
	add_child(_panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 2)
	_panel.add_child(column)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 14)
	column.add_child(row)

	_arrow = Control.new()
	_arrow.name = "WindArrow"
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.custom_minimum_size = Vector2.ONE * ARROW_SIZE
	_arrow.draw.connect(_draw_arrow)
	row.add_child(_arrow)

	_title = _make_label(TITLE_FONT_SIZE, FlatPalette.AMBER)
	_title.name = "StageEventTitle"
	row.add_child(_title)

	_hint = _make_label(HINT_FONT_SIZE, FlatPalette.CREAM)
	_hint.name = "StageEventHint"
	column.add_child(_hint)


func _process(delta: float) -> void:
	_clock += delta
	if not _match.is_running() or (not _events.is_announcing() and not _events.is_active()):
		_panel.hide()
		return
	var announcing := _events.is_announcing()
	var kind := _events.announcing_kind() if announcing else _events.active_kind()
	if announcing:
		_title.text = "%s！%d 秒後" % [_events.title_of(kind), ceili(_events.announce_time_left())]
		_title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
		_hint.text = _events.hint_of(kind)
		_style.border_color = FlatPalette.AMBER.lerp(FlatPalette.CRIMSON, 0.5 + 0.5 * sin(_clock * FLASH_RATE * TAU))
	else:
		_title.text = "%s　剩 %d 秒" % [_events.title_of(kind), ceili(_events.active_time_left())]
		_title.add_theme_font_size_override(&"font_size", ACTIVE_TITLE_FONT_SIZE)
		_hint.text = _events.active_hint_of(kind)
		_style.border_color = FlatPalette.AMBER
	_arrow.visible = kind == StageEvents.Kind.WIND
	_arrow.queue_redraw()
	_panel.show()
	_place_panel()


## 板子水平置中、下緣固定在離底部 PANEL_BOTTOM。大小直接用最小尺寸算，不等下一幀排版。
func _place_panel() -> void:
	var panel_size := _panel.get_combined_minimum_size()
	_panel.size = panel_size
	_panel.position = Vector2((size.x - panel_size.x) * 0.5, size.y - PANEL_BOTTOM - panel_size.y)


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
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 8)
	label.add_theme_color_override(&"font_outline_color", FlatPalette.INK)
	return label
