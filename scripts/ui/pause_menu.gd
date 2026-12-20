class_name PauseMenu
extends CanvasLayer
## 暫停選單（GameManager 建、開、關）：畫面壓暗，中間一塊面板，繼續／重新開始／回主畫面。
## 停不停住遊戲是 GameManager 的事，這裡只發訊號。

signal resume_requested
signal restart_requested
signal home_requested

## 蓋在 HUD（1）與決勝特寫（2）上面。
const LAYER := 3
const DIM_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const TITLE_TEXT := "暫停"
const TITLE_FONT_SIZE := 50
const BUTTON_SIZE := Vector2(340.0, 84.0)
const BUTTON_FONT_SIZE := 32
const BUTTON_GAP := 12.0
const TITLE_GAP := 20.0
## 標題、最後一顆按鈕離面板外緣多遠（外框加金邊約 24，再留空）。
const PANEL_PAD_TOP := 40.0
const PANEL_PAD_BOTTOM := 56.0

var resume_button: TouchButton
var restart_button: TouchButton
var home_button: TouchButton

var _safe: Control


func _ready() -> void:
	layer = LAYER
	# 整棵樹停住時，選單自己要能按。
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_safe = CenterContainer.new()
	add_child(_safe)

	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	var panel_style := GameResult.make_panel_style()
	panel_style.content_margin_top = PANEL_PAD_TOP
	panel_style.content_margin_bottom = PANEL_PAD_BOTTOM
	panel.add_theme_stylebox_override(&"panel", panel_style)
	_safe.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", int(TITLE_GAP))
	panel.add_child(column)

	var title := Label.new()
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override(&"font_color", FlatPalette.CREAM)
	column.add_child(title)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", int(BUTTON_GAP))
	column.add_child(buttons)
	resume_button = _add_button(buttons, "ResumeButton", "繼續", TouchButton.Look.PRIMARY, resume_requested)
	restart_button = _add_button(buttons, "RestartButton", "重新開始", TouchButton.Look.NORMAL, restart_requested)
	home_button = _add_button(buttons, "HomeButton", "回主畫面", TouchButton.Look.NORMAL, home_requested)

	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()
	hide()


func open() -> void:
	show()


func close() -> void:
	hide()


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2.ZERO)


func _add_button(
	parent: Control, node_name: String, label: String, look: TouchButton.Look, request: Signal
) -> TouchButton:
	var button := TouchButton.create(label, look, BUTTON_SIZE, BUTTON_FONT_SIZE)
	button.name = node_name
	button.pressed.connect(func() -> void: request.emit())
	parent.add_child(button)
	return button
