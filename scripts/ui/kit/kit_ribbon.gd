class_name KitRibbon
extends Control
## 新介面的標題緞帶：一塊斜一點的大色塊加大字，一個畫面最多一條。用 Kit.ribbon() 建，改字用 text。
## 斜的角度在 tilt（度），不要斜就設 0。可以放進容器（斜的是裡面那一塊，容器不會把它轉回來）。

const PAD := Vector2(40.0, 2.0)

var text := "":
	set(value):
		text = value
		if _label != null:
			_label.text = value
			update_minimum_size()
var tilt := -2.0:
	set(value):
		tilt = value
		_fit()

var _panel: PanelContainer
var _label: Label


static func make(title: String, tone: KitColors.Tone, font_size: int) -> KitRibbon:
	var made := KitRibbon.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made._panel = PanelContainer.new()
	made._panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made._panel.add_theme_stylebox_override(&"panel", Kit.box(tone, 17.0, 6.8, 8.6, Kit.BIG_BORDER, PAD))
	made.add_child(made._panel)
	made._label = Kit.label(title, font_size, KitColors.ink(tone), 0 if KitColors.is_light(tone) else -1)
	made._label.add_theme_font_override(&"font", Kit.spaced_font(4))
	made._panel.add_child(made._label)
	made.text = title
	made.resized.connect(made._fit)
	made._panel.minimum_size_changed.connect(made.update_minimum_size)
	return made


## 換顏色（結算：贏是紅的、沒贏是深藍的）。
func set_tone(tone: KitColors.Tone) -> void:
	_panel.add_theme_stylebox_override(&"panel", Kit.box(tone, 17.0, 6.8, 8.6, Kit.BIG_BORDER, PAD))
	Kit.style_text(_label, _label.get_theme_font_size(&"font_size"), KitColors.ink(tone), 0 if KitColors.is_light(tone) else -1)


## 進了場景樹才量得到字多大。
func _ready() -> void:
	update_minimum_size()
	_fit()


func _get_minimum_size() -> Vector2:
	return _panel.get_combined_minimum_size() if _panel != null else Vector2.ZERO


## 裡面那一塊鋪滿自己，繞著中心斜 tilt 度。
func _fit() -> void:
	if _panel == null:
		return
	_panel.position = Vector2.ZERO
	_panel.size = size
	_panel.pivot_offset = size * 0.5
	_panel.rotation_degrees = tilt
