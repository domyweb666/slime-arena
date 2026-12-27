class_name KitBar
extends Control
## 新介面的血條：深色的槽加粗描邊，裡面一段亮色。用 Kit.bar() 建，改 ratio（0～1）與 fill（顏色）。
## 大小含描邊與底下的厚度。跟著角色走、要自己在 _draw 裡畫的用 Kit.draw_bar()。

var ratio := 1.0:
	set(value):
		ratio = value
		queue_redraw()
var fill := KitColors.FOE_BAR:
	set(value):
		fill = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	Kit.draw_bar(self, Rect2(Vector2.ZERO, size), ratio, fill)
