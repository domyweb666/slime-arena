class_name KitBackdrop
extends Control
## 新介面的頁面底色：鋪滿整個畫面的深紫，中間亮一點、四個角暗。用 Kit.backdrop() 建，放在這一頁的最底下。
## solid 是 false 時是半透明的，蓋在場地上當壓暗的那一層（暫停、選牌）。

var solid := true:
	set(value):
		solid = value
		queue_redraw()

static var _glow: GradientTexture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.set_color(0, KitColors.PAGE_CENTER)
		gradient.set_color(1, KitColors.PAGE_CORNER)
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		# 中心在畫面中間偏上，橢圓剛好碰到最遠的角。
		_glow.fill_from = Vector2(0.5, 0.45)
		_glow.fill_to = Vector2(0.5 + Vector2(0.5, 0.55).length(), 0.45)
		_glow.width = 128
		_glow.height = 128
	var area := Rect2(Vector2.ZERO, size)
	if solid:
		draw_rect(area, KitColors.PAGE_BASE)
	draw_texture_rect(_glow, area, false)
