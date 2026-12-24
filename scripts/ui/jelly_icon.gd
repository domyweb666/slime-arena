class_name JellyIcon
extends Control
## 果凍小圖（程式畫的，跟地上那塊同一個樣子）：矮胖圓角方塊、深色描邊、左上一塊亮面。
## 當成 Control 放在 HUD 上，或在別人的 _draw 裡直接叫 JellyIcon.paint()。

const HEIGHT_RATIO := 0.82
const STEPS := 24
const DARK := Color("249fde")
const LIGHT := Color("a6fcdb")
## 新整體風格的圖（設計稿的果凍，40:38）比 width 寬一點點：圖的四邊留了空。
const PICTURE_SCALE := Vector2(1.1, 1.054)


static func make(side: float) -> JellyIcon:
	var icon := JellyIcon.new()
	icon.name = "JellyIcon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * side
	return icon


func _draw() -> void:
	paint(self, size * 0.5, minf(size.x, size.y), 3.0)


## width 是含描邊的寬，outline 是描邊幾像素。
static func paint(canvas: CanvasItem, center: Vector2, width: float, outline: float) -> void:
	var look := LookFx.current()
	if look != null:
		var side := PICTURE_SCALE * width
		canvas.draw_texture_rect(look.jelly_icon(), Rect2(center - side * 0.5, side), false)
		return
	var half := Vector2(width, width * HEIGHT_RATIO) * 0.5
	canvas.draw_colored_polygon(_shape(center, half), FlatPalette.INK)
	var inner := half - Vector2.ONE * outline
	canvas.draw_colored_polygon(_shape(center, inner), DARK)
	# 本色往左上縮一點，右邊與底下露出一彎暗面。
	canvas.draw_colored_polygon(_shape(center - inner * 0.1, inner * 0.9), FlatPalette.JELLY)
	canvas.draw_colored_polygon(_shape(center + inner * Vector2(-0.38, -0.42), inner * Vector2(0.34, 0.24)), LIGHT)


## 圓角方塊的輪廓，底比頂寬一點。
static func _shape(center: Vector2, half: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in STEPS:
		var angle := TAU * (float(i) + 0.5) / STEPS
		var x := signf(cos(angle)) * sqrt(absf(cos(angle)))
		var y := signf(sin(angle)) * sqrt(absf(sin(angle)))
		points.append(center + Vector2(x * half.x * (0.93 + 0.07 * y), y * half.y))
	return points
